import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

class _GatedStore extends FakeStore {
  _GatedStore(super.agents, this.gate);
  final Completer<void>? gate;
  @override
  Future<List<PairedAgent>> load() async {
    await gate?.future;
    return super.load();
  }
}

void main() {
  late FakePrefsStore prefsStore;

  Future<ProviderContainer> start({
    AppPrefs prefs = const AppPrefs(),
    List<PairedAgent>? agents,
    Completer<void>? gate,
  }) async {
    prefsStore = FakePrefsStore();
    final c = ProviderContainer(
      overrides: [
        initialAppPrefsProvider.overrideWithValue(prefs),
        appPrefsStoreProvider.overrideWithValue(prefsStore),
        agentDiscoveryProvider.overrideWithValue(FakeDiscovery()),
        pairedAgentStoreProvider.overrideWithValue(
          _GatedStore(agents ?? [agent('a'), agent('b')], gate),
        ),
      ],
    );
    addTearDown(c.dispose);
    c.listen(navProvider, (_, _) {});
    if (gate == null) {
      await c.read(pairedAgentsProvider.future);
      await pumpEventQueue();
    }
    return c;
  }

  test('geri: menü, bölüm, cihaz, sonra uygulama', () async {
    final c = await start();
    final nav = c.read(navProvider.notifier);
    nav.openDevice('a');
    nav.openSection(DeviceSection.files);
    nav.setMenu(true);
    expect(nav.back(), isTrue);
    expect(c.read(navProvider).menuOpen, isFalse);
    expect(c.read(navProvider).section, DeviceSection.files);
    expect(nav.back(), isTrue);
    expect(c.read(navProvider).section, DeviceSection.overview);
    expect(c.read(navProvider).deviceId, 'a');
    expect(nav.back(), isTrue);
    expect(c.read(navProvider).deviceId, isNull);
    expect(c.read(navProvider).canGoBack, isFalse);
    expect(nav.back(), isFalse);
  });

  test('geri: Ayarlar basamakları ve Aktarımlar, cihaz seçili kalır', () async {
    final c = await start();
    final nav = c.read(navProvider.notifier);
    nav.openDevice('a', section: DeviceSection.audio);
    nav.openSettings(SettingsSection.devices, deviceId: 'b', addresses: true);
    expect(nav.back(), isTrue);
    expect(c.read(navProvider).settingsAddresses, isFalse);
    expect(c.read(navProvider).settingsDeviceId, 'b');
    expect(nav.back(), isTrue);
    expect(c.read(navProvider).settingsDeviceId, isNull);
    expect(c.read(navProvider).settings, SettingsSection.devices);
    expect(nav.back(), isTrue);
    expect(c.read(navProvider).settings, isNull);
    expect(c.read(navProvider).page, RcPage.settings);
    expect(nav.back(), isTrue);
    expect(c.read(navProvider).page, RcPage.devices);
    nav.openPage(RcPage.transfers);
    expect(c.read(navProvider).deviceId, 'a');
    expect(nav.back(), isTrue);
    expect(c.read(navProvider).page, RcPage.devices);
    expect(c.read(navProvider).deviceId, 'a');
    expect(c.read(navProvider).section, DeviceSection.audio);
  });

  test('geri: bölümün kendi adımı önce gelir', () async {
    final c = await start();
    final nav = c.read(navProvider.notifier);
    var depth = 1;
    bool up() => depth-- > 0;
    nav.addBackHandler(up);
    nav.openDevice('a', section: DeviceSection.files);
    nav.back();
    expect(c.read(navProvider).section, DeviceSection.files);
    nav.back();
    expect(c.read(navProvider).section, DeviceSection.overview);
  });

  test(
    'openDevice bölümü sıfırlar, menüyü kapatır, son cihazı yazar',
    () async {
      final c = await start();
      final nav = c.read(navProvider.notifier);
      nav.openDevice('a');
      nav.openSection(DeviceSection.power);
      nav.setMenu(true);
      nav.openDevice('b');
      expect(c.read(navProvider), const NavState(deviceId: 'b'));
      await pumpEventQueue();
      expect(prefsStore.last.lastDeviceId, 'b');
    },
  );

  test('sekmeler: bölümden sekme, cihaz seçili kalır', () async {
    final c = await start();
    final nav = c.read(navProvider.notifier);
    NavState now() => c.read(navProvider);
    nav.openDevice('a', section: DeviceSection.screen);
    expect(now().tab, RcTab.devices);
    nav.openTab(RcTab.settings);
    nav.openTab(RcTab.devices);
    expect(now().section, DeviceSection.screen); // kaldığı bölüm
    nav.openTab(RcTab.files);
    expect((now().tab, now().deviceId), (RcTab.files, 'a'));
    nav.openPage(RcPage.transfers);
    expect(now().tab, RcTab.files);
    nav.openTab(RcTab.balance);
    expect(now().section, DeviceSection.balance);
    nav.openTab(RcTab.devices);
    expect(now(), const NavState(deviceId: 'a'));
    nav.openTab(RcTab.devices);
    expect(now(), const NavState());
    // Cihaz seçilmeden açılan sekmeden geri, Cihazlar'a döner.
    nav.openTab(RcTab.files);
    expect(now().canGoBack, isTrue);
    expect(nav.back(), isTrue);
    expect(now(), const NavState());
  });

  test('açık cihaz silinince Cihazlar listesi', () async {
    final c = await start();
    c.read(navProvider.notifier).openDevice('a', section: DeviceSection.files);
    await c.read(pairedAgentsProvider.notifier).remove('b');
    expect(c.read(navProvider).deviceId, 'a');
    await c.read(pairedAgentsProvider.notifier).remove('a');
    expect(c.read(navProvider), const NavState());
  });

  test('açılış: son cihaz; kayıtlı değilse Cihazlar', () async {
    const p = AppPrefs(startPage: StartPage.lastDevice, lastDeviceId: 'b');
    expect((await start(prefs: p)).read(navProvider).deviceId, 'b');
    final gone = await start(prefs: p, agents: [agent('a')]);
    expect(gone.read(navProvider), const NavState());
    // Varsayılan açılış sayfası Cihazlar: son cihaz bilinse de açılmaz.
    final list = await start(prefs: const AppPrefs(lastDeviceId: 'b'));
    expect(list.read(navProvider).deviceId, isNull);
  });

  test(
    'kullanıcı bir yere gittiyse geç gelen açılış cihazı onu götürmez',
    () async {
      final gate = Completer<void>();
      final c = await start(
        prefs: const AppPrefs(
          startPage: StartPage.lastDevice,
          lastDeviceId: 'b',
        ),
        gate: gate,
      );
      c.read(navProvider.notifier).openPage(RcPage.settings);
      gate.complete();
      await c.read(pairedAgentsProvider.future);
      await pumpEventQueue();
      expect(c.read(navProvider), const NavState(page: RcPage.settings));
    },
  );

  test(
    'bölüm listeden düşerse Genel bakış; bağlantı kopunca değişmez',
    () async {
      final c = await start();
      final nav = c.read(navProvider.notifier);
      nav.openDevice('a', section: DeviceSection.files);
      nav.capabilitiesChanged(null, 'windows');
      expect(c.read(navProvider).section, DeviceSection.files);
      nav.capabilitiesChanged(caps(), 'windows');
      expect(c.read(navProvider).section, DeviceSection.files);
      // Sekmesi olan bölüm yerinde kalır, nedenini yazar.
      nav.capabilitiesChanged(caps(except: {Cap.fsRead}), 'windows');
      expect(c.read(navProvider).section, DeviceSection.files);
      nav.openSection(DeviceSection.audio);
      nav.capabilitiesChanged(
        caps(except: {Cap.audioVolume, Cap.audioMedia}),
        'windows',
      );
      expect(c.read(navProvider).section, DeviceSection.overview);
    },
  );
}
