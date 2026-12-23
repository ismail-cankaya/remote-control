import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show immutable;
import 'package:rc_core/rc_core.dart';

import '../state/app_prefs.dart';
import '../state/providers.dart';
import 'device_sections.dart';

/// Genel sayfalar (telefonda alt menü).
enum RcPage { devices, transfers, thisDevice, settings }

/// Uygulamalar bölümünün iki görünümü.
enum AppsView { apps, processes }

/// Ayarlar'ın bölümleri (tasarım §5).
enum SettingsSection { look, app, connection, screen, devices, access, about }

/// Gezinmenin tek durumu (ADR-0036 §1): telefon ve PC kabukları aynı durumu çizer.
@immutable
class NavState {
  const NavState({
    this.page = RcPage.devices,
    this.deviceId,
    this.section = DeviceSection.overview,
    this.appsView = AppsView.apps,
    this.settings,
    this.settingsDeviceId,
    this.settingsAddresses = false,
    this.menuOpen = false,
  });

  final RcPage page;

  /// Seçili cihaz; oturumu seçili kaldığı sürece açıktır (ADR-0036 §4). Null: Cihazlar listesi.
  final String? deviceId;
  final DeviceSection section;

  /// Uygulamalar'da seçili görünüm; bölüm her açıldığında [AppsView.apps] ile başlar.
  final AppsView appsView;

  /// Açık Ayarlar bölümü; null: bölüm listesi (geniş yerleşimde Görünüm).
  final SettingsSection? settings;

  /// Ayarlar → Cihazlar'da seçili cihaz.
  final String? settingsDeviceId;

  /// Ayarlar'daki cihazın adres sayfası açık.
  final bool settingsAddresses;

  /// Telefonun tam ekran menüsü ya da dar PC penceresinin üste açılan menüsü.
  final bool menuOpen;

  /// Geri tuşunun gidecek yeri var mı.
  bool get canGoBack => menuOpen || page != RcPage.devices || deviceId != null;

  NavState copyWith({
    RcPage? page,
    String? Function()? deviceId,
    DeviceSection? section,
    AppsView? appsView,
    SettingsSection? Function()? settings,
    String? Function()? settingsDeviceId,
    bool? settingsAddresses,
    bool? menuOpen,
  }) => NavState(
    page: page ?? this.page,
    deviceId: deviceId == null ? this.deviceId : deviceId(),
    section: section ?? this.section,
    appsView: appsView ?? this.appsView,
    settings: settings == null ? this.settings : settings(),
    settingsDeviceId: settingsDeviceId == null
        ? this.settingsDeviceId
        : settingsDeviceId(),
    settingsAddresses: settingsAddresses ?? this.settingsAddresses,
    menuOpen: menuOpen ?? this.menuOpen,
  );

  @override
  bool operator ==(Object other) =>
      other is NavState &&
      other.page == page &&
      other.deviceId == deviceId &&
      other.section == section &&
      other.appsView == appsView &&
      other.settings == settings &&
      other.settingsDeviceId == settingsDeviceId &&
      other.settingsAddresses == settingsAddresses &&
      other.menuOpen == menuOpen;

  @override
  int get hashCode => Object.hash(
    page,
    deviceId,
    section,
    appsView,
    settings,
    settingsDeviceId,
    settingsAddresses,
    menuOpen,
  );
}

class NavNotifier extends Notifier<NavState> {
  /// Açılış cihazı henüz seçilmedi (eşleşme kayıtları yüklenince bir kez denenir).
  var _startPending = false;
  final _backHandlers = <bool Function()>[];

  @override
  NavState build() {
    final prefs = ref.read(appPrefsProvider);
    _startPending =
        prefs.startPage == StartPage.lastDevice && prefs.lastDeviceId != null;
    ref.listen(pairedAgentsProvider, (_, next) {
      if (next.value case final agents?) _onAgents(agents);
    });
    final agents = ref.read(pairedAgentsProvider).value;
    if (_startPending && agents != null) {
      _startPending = false;
      return NavState(deviceId: _startDevice(agents));
    }
    return const NavState();
  }

  /// Son cihaz artık kayıtlı değilse null: Cihazlar listesi açılır.
  String? _startDevice(List<PairedAgent> agents) {
    final id = ref.read(appPrefsProvider).lastDeviceId;
    return agents.any((a) => a.deviceId == id) ? id : null;
  }

  void _onAgents(List<PairedAgent> agents) {
    if (_startPending) {
      _startPending = false;
      state = state.copyWith(deviceId: () => _startDevice(agents));
      return;
    }
    bool gone(String? id) =>
        id != null && agents.every((a) => a.deviceId != id);
    if (gone(state.deviceId)) {
      state = state.copyWith(
        deviceId: () => null,
        section: DeviceSection.overview,
        menuOpen: false,
      );
    }
    if (gone(state.settingsDeviceId)) {
      state = state.copyWith(
        settingsDeviceId: () => null,
        settingsAddresses: false,
      );
    }
  }

  void _go(NavState s) {
    _startPending =
        false; // kullanıcı bir yere gitti; açılış seçimi onu götürmesin
    state = s;
  }

  /// Genel sayfa; seçili cihaz ve oturumu korunur.
  void openPage(RcPage page) => _go(
    state.copyWith(
      page: page,
      menuOpen: false,
      settings: page == RcPage.settings ? () => null : null,
      settingsDeviceId: page == RcPage.settings ? () => null : null,
      settingsAddresses: page == RcPage.settings ? false : null,
    ),
  );

  void openDevice(String id, {DeviceSection section = DeviceSection.overview}) {
    _go(
      state.copyWith(
        page: RcPage.devices,
        deviceId: () => id,
        section: section,
        appsView: AppsView.apps,
        menuOpen: false,
      ),
    );
    if (ref.read(appPrefsProvider).lastDeviceId != id) {
      ref
          .read(appPrefsProvider.notifier)
          .changeQuietly((p) => p.copyWith(lastDeviceId: () => id));
    }
  }

  void openSection(DeviceSection s, {AppsView appsView = AppsView.apps}) => _go(
    state.copyWith(
      page: RcPage.devices,
      section: s,
      appsView: appsView,
      menuOpen: false,
    ),
  );

  void setAppsView(AppsView v) => _go(state.copyWith(appsView: v));

  /// Cihazlar listesine döner; cihazın oturumu kapanır.
  void closeDevice() => _go(
    state.copyWith(
      page: RcPage.devices,
      deviceId: () => null,
      section: DeviceSection.overview,
      menuOpen: false,
    ),
  );

  /// [addresses]: [deviceId]'nin adres sayfası.
  void openSettings(
    SettingsSection? s, {
    String? deviceId,
    bool addresses = false,
  }) => _go(
    state.copyWith(
      page: RcPage.settings,
      settings: () => s,
      settingsDeviceId: () => deviceId,
      settingsAddresses: addresses && deviceId != null,
      menuOpen: false,
    ),
  );

  void setMenu(bool open) => _go(state.copyWith(menuOpen: open));

  /// Yetenekler değişti: açık bölüm artık listede yoksa Genel bakış'a döner. Bağlantı
  /// koptuğunda ([caps] null) bölüm değişmez.
  void capabilitiesChanged(Capabilities? caps, String? platform) {
    if (caps == null) return;
    if (visibleSections(
      caps,
      platform,
      pc: null,
    ).every((s) => s.def.id != state.section)) {
      state = state.copyWith(section: DeviceSection.overview);
    }
  }

  /// Bölümün kendi geri adımı (ör. Dosyalar'da üst klasör); true dönerse geri orada biter.
  void addBackHandler(bool Function() h) => _backHandlers.add(h);
  void removeBackHandler(bool Function() h) => _backHandlers.remove(h);

  /// Bir adım geri gider; gidecek yer yoksa false (uygulama kapanabilir).
  bool back() {
    final s = state;
    if (s.menuOpen) {
      setMenu(false);
    } else if (s.page == RcPage.settings && s.settingsAddresses) {
      _go(s.copyWith(settingsAddresses: false));
    } else if (s.page == RcPage.settings && s.settingsDeviceId != null) {
      _go(s.copyWith(settingsDeviceId: () => null));
    } else if (s.page == RcPage.settings && s.settings != null) {
      _go(s.copyWith(settings: () => null));
    } else if (s.page != RcPage.devices) {
      openPage(RcPage.devices);
    } else if (s.deviceId == null) {
      return false;
    } else if (_backHandlers.reversed.any((h) => h())) {
      return true;
    } else if (s.section != DeviceSection.overview) {
      openSection(DeviceSection.overview);
    } else {
      closeDevice();
    }
    return true;
  }
}

final navProvider = NotifierProvider<NavNotifier, NavState>(NavNotifier.new);
