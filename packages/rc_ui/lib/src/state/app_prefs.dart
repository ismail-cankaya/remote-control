import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../bluetooth_input/key_layouts.dart';
import '../gamepad/pad_layout.dart';
import '../l10n/rc_localizations.dart';
import '../screen/input/touch_to_pc.dart';
import '../theme/rc_palettes.dart';
import 'quick_keys.dart';
import 'shortcuts.dart';

/// Arayüzün dili (ADR-0093). Adlar dil kodudur; telefonun ya da Windows'un dilinden bağımsızdır.
enum AppLanguage {
  tr('Türkçe'),
  en('English');

  const AppLanguage(this.label);

  /// Kendi dilindeki adı: yanlış dilde kalan da seçimi bulur.
  final String label;
  Locale get locale => Locale(name);
}

/// Uygulama açılınca gösterilen sayfa.
enum StartPage { devices, lastDevice }

/// Bilgisayarın parolası yerine telefonun onayı (ADR-0114).
enum ApproveBy {
  off,

  /// Parmak izi ya da telefon şifresi.
  any,
  fingerprint,
}

/// Planlanan sunum süresi seçenekleri (dakika); 0: sınır yok.
const kPresentationMinutes = [0, 5, 10, 15, 20, 30, 45, 60, 90];

/// Bilgisayarın sesinde bekletme: azı gecikmeyi, çoğu kesilmeyi azaltır (ADR-0047 §8).
enum PcAudioDelay {
  low(50),
  balanced(120),
  smooth(400);

  const PcAudioDelay(this.bufferMs);
  final int bufferMs;
}

/// Dosya listesinin sıralaması.
enum FileSort { name, size, date }

/// Gönderilmeyi bekleyen mesaj.
@immutable
class OutgoingMessage {
  const OutgoingMessage(this.key, this.text);
  final String key;
  final String text;

  static OutgoingMessage? tryParse(Object? json) => switch (json) {
    {'key': final String key, 'text': final String text} => OutgoingMessage(
      key,
      text,
    ),
    _ => null,
  };
  Map<String, Object?> toJson() => {'key': key, 'text': text};
}

/// Kumanda tercihleri (ADR-0036 §6): tek kayıt, değişmez. Bu cihaza erişim ayarları burada
/// değildir; onlar ajanda durur.
@immutable
class AppPrefs {
  const AppPrefs({
    this.language = AppLanguage.tr,
    this.mode = ThemeMode.system,
    this.theme = RcThemeId.classic,
    this.startPage = StartPage.devices,
    this.lastDeviceId,
    this.fileSort = FileSort.name,
    this.downloadDir,
    this.autoReconnect = true,
    this.discovery = true,
    this.askOnMobileData = true,
    this.quality = ScreenQuality.medium,
    this.deviceQuality = const {},
    this.pinnedApps = const {},
    this.shortcuts = const {},
    this.mirrorDevices = const {},
    this.callDevices = const {},
    this.callsOff = const {},
    this.clipboardImages = const {},
    this.clipboardOff = const {},
    this.hideNotificationContent = false,
    this.startFullscreen = false,
    this.screenLastFrame = true,
    this.showStats = true,
    this.showKeysBar = true,
    this.touchMode = TouchMode.direct,
    this.zoomFollowPad = true,
    this.zoomFollowDirect = false,
    this.sideMenuOpen = true,
    this.padLayouts = const [],
    this.padLayoutId,
    this.padVibration = true,
    this.btKeyLayout = BtKeyLayout.turkishQ,
    this.btHost,
    this.btBackground = false,
    this.updateCheck = true,
    this.pcAudioDelay = PcAudioDelay.balanced,
    this.pcAudioLow = false,
    this.presentationMinutes = 0,
    this.backupFolders = const {},
    this.backupVideos = false,
    this.cameraEverywhere = false,
    this.callCamera,
    this.auditMarks = const {},
    this.outbox = const {},
    this.quickKeys = const QuickKeys(),
    this.approveBy = ApproveBy.off,
    this.guideSeen = true,
  });

  final AppLanguage language;
  final ThemeMode mode;
  final RcThemeId theme;
  final StartPage startPage;
  final String? lastDeviceId;
  final FileSort fileSort;

  /// Yalnız PC: indirme klasörü; null ise İndirilenler.
  final String? downloadDir;
  final bool autoReconnect;
  final bool discovery;
  final bool askOnMobileData;
  final ScreenQuality quality;

  /// Cihaza özel kalite (deviceId → kalite); yoksa [quality].
  final Map<String, ScreenQuality> deviceQuality;

  /// Cihazda sabitlenmiş uygulamalar (deviceId → uygulama kimlikleri, sabitleme sırasıyla).
  final Map<String, List<String>> pinnedApps;

  /// Kısayol paneli (deviceId → sayfalar, ADR-0046); yoksa [defaultShortcuts].
  final Map<String, List<ShortcutPage>> shortcuts;

  /// Bildirimleri bu PC'de gösterilen telefonlar (deviceId; ADR-0039).
  final Set<String> mirrorDevices;

  /// Gelen aramalarını paylaşan telefonlar (deviceId; ADR-0060). Telefondan öğrenilir: bağlantı
  /// arka planda da bunlar için açık tutulur.
  final Set<String> callDevices;

  /// Aramaları bu PC'de gösterilmeyen telefonlar (deviceId). Varsayılan: telefon paylaşıyorsa gösterilir.
  final Set<String> callsOff;

  /// Pano görselleri de eşitlenen cihazlar (ADR-0053); başta kapalı.
  final Set<String> clipboardImages;

  /// Panosu kendiliğinden eşitlenmeyen cihazlar (deviceId; ADR-0043). Varsayılan: hepsi eşitlenir.
  final Set<String> clipboardOff;

  /// Windows uyarısında yalnız uygulama adı görünür.
  final bool hideNotificationContent;
  final bool startFullscreen;

  /// Ekran kutusunda kapanan yayının silik son karesi (yalnız bellekte).
  final bool screenLastFrame;
  final bool showStats;

  /// Telefonda PC ekranının altındaki Ctrl, Esc, F1 gibi tuşların çubuğu.
  final bool showKeysBar;
  final TouchMode touchMode;

  /// Büyütülmüş canlı ekran imleci izler mi; her dokunma kipinin seçimi ayrıdır.
  final bool zoomFollowPad;
  final bool zoomFollowDirect;
  bool zoomFollow(TouchMode m) =>
      m == TouchMode.touchpad ? zoomFollowPad : zoomFollowDirect;
  final bool sideMenuOpen;

  /// Kullanıcının oyun kolu düzenleri (ADR-0040 §3) ve seçili düzenin kimliği.
  final List<PadLayout> padLayouts;
  final String? padLayoutId;
  final bool padVibration;

  /// Bluetooth klavyenin bağlandığı bilgisayardaki düzen (ADR-0041 §4).
  final BtKeyLayout btKeyLayout;

  /// Bluetooth ile son bağlanılan bilgisayarın adresi.
  final String? btHost;

  /// Bluetooth klavye bağlıyken uygulama arkada da bağlı kalır (ADR-0092).
  final bool btBackground;

  /// Yeni sürüm günde bir kez kendiliğinden sorulur (ADR-0094).
  final bool updateCheck;

  /// Bilgisayarın sesini dinleme (ADR-0047): bekletme ve düşük kalite (az veri).
  final PcAudioDelay pcAudioDelay;
  final bool pcAudioLow;

  /// Planlanan sunum süresi (dakika); 0: sınır yok.
  final int presentationMinutes;

  /// Fotoğraf yedeğinin bilgisayardaki klasörü (deviceId → yol, ADR-0049).
  final Map<String, String> backupFolders;

  /// Yedeğe videolar da girsin.
  final bool backupVideos;

  /// Telefonun kamerası bütün uygulamalarda görünür (ADR-0061; yalnız Windows 11).
  final bool cameraEverywhere;

  /// Yalnız PC: görüşmede son seçilen kamera (WebRTC cihaz kimliği).
  final String? callCamera;

  /// Denetim günlüğünün en son görülen özeti (deviceId, bu bilgisayar için `local`;
  /// ADR-0063): günlük baştan yazılırsa uyuşmaz.
  final Map<String, AuditMark> auditMarks;

  /// Karşıya henüz ulaşmamış mesajlar (konuşma → sırayla, ADR-0066): uygulama kapansa da kaybolmaz.
  final Map<String, List<OutgoingMessage>> outbox;

  /// Telefonun ana sayfasındaki tuşlar (7.3.0); bütün cihazlarda aynıdır.
  final QuickKeys quickKeys;

  /// Yalnız telefon: parola yerine parmak izi.
  final ApproveBy approveBy;

  /// İlk açılış rehberi gösterildi (ADR-0118). Yalnız hiç kaydı olmayan kurulumda false'tur;
  /// güncellenen uygulamanın kaydında bu alan yoktur ve görülmüş sayılır.
  final bool guideSeen;

  AppPrefs copyWith({
    AppLanguage? language,
    ThemeMode? mode,
    RcThemeId? theme,
    StartPage? startPage,
    String? Function()? lastDeviceId,
    FileSort? fileSort,
    String? Function()? downloadDir,
    bool? autoReconnect,
    bool? discovery,
    bool? askOnMobileData,
    ScreenQuality? quality,
    Map<String, ScreenQuality>? deviceQuality,
    Map<String, List<String>>? pinnedApps,
    Map<String, List<ShortcutPage>>? shortcuts,
    Set<String>? mirrorDevices,
    Set<String>? callDevices,
    Set<String>? callsOff,
    Set<String>? clipboardImages,
    Set<String>? clipboardOff,
    bool? hideNotificationContent,
    bool? startFullscreen,
    bool? screenLastFrame,
    bool? showStats,
    bool? showKeysBar,
    TouchMode? touchMode,
    bool? zoomFollowPad,
    bool? zoomFollowDirect,
    bool? sideMenuOpen,
    List<PadLayout>? padLayouts,
    String? padLayoutId,
    bool? padVibration,
    BtKeyLayout? btKeyLayout,
    String? btHost,
    bool? btBackground,
    bool? updateCheck,
    PcAudioDelay? pcAudioDelay,
    bool? pcAudioLow,
    int? presentationMinutes,
    Map<String, String>? backupFolders,
    bool? backupVideos,
    bool? cameraEverywhere,
    String? callCamera,
    Map<String, AuditMark>? auditMarks,
    Map<String, List<OutgoingMessage>>? outbox,
    QuickKeys? quickKeys,
    ApproveBy? approveBy,
    bool? guideSeen,
  }) => AppPrefs(
    language: language ?? this.language,
    mode: mode ?? this.mode,
    theme: theme ?? this.theme,
    startPage: startPage ?? this.startPage,
    lastDeviceId: lastDeviceId == null ? this.lastDeviceId : lastDeviceId(),
    fileSort: fileSort ?? this.fileSort,
    downloadDir: downloadDir == null ? this.downloadDir : downloadDir(),
    autoReconnect: autoReconnect ?? this.autoReconnect,
    discovery: discovery ?? this.discovery,
    askOnMobileData: askOnMobileData ?? this.askOnMobileData,
    quality: quality ?? this.quality,
    deviceQuality: deviceQuality ?? this.deviceQuality,
    pinnedApps: pinnedApps ?? this.pinnedApps,
    shortcuts: shortcuts ?? this.shortcuts,
    mirrorDevices: mirrorDevices ?? this.mirrorDevices,
    callDevices: callDevices ?? this.callDevices,
    callsOff: callsOff ?? this.callsOff,
    clipboardImages: clipboardImages ?? this.clipboardImages,
    clipboardOff: clipboardOff ?? this.clipboardOff,
    hideNotificationContent:
        hideNotificationContent ?? this.hideNotificationContent,
    startFullscreen: startFullscreen ?? this.startFullscreen,
    screenLastFrame: screenLastFrame ?? this.screenLastFrame,
    showStats: showStats ?? this.showStats,
    showKeysBar: showKeysBar ?? this.showKeysBar,
    touchMode: touchMode ?? this.touchMode,
    zoomFollowPad: zoomFollowPad ?? this.zoomFollowPad,
    zoomFollowDirect: zoomFollowDirect ?? this.zoomFollowDirect,
    sideMenuOpen: sideMenuOpen ?? this.sideMenuOpen,
    padLayouts: padLayouts ?? this.padLayouts,
    padLayoutId: padLayoutId ?? this.padLayoutId,
    padVibration: padVibration ?? this.padVibration,
    btKeyLayout: btKeyLayout ?? this.btKeyLayout,
    btHost: btHost ?? this.btHost,
    btBackground: btBackground ?? this.btBackground,
    updateCheck: updateCheck ?? this.updateCheck,
    pcAudioDelay: pcAudioDelay ?? this.pcAudioDelay,
    pcAudioLow: pcAudioLow ?? this.pcAudioLow,
    presentationMinutes: presentationMinutes ?? this.presentationMinutes,
    backupFolders: backupFolders ?? this.backupFolders,
    backupVideos: backupVideos ?? this.backupVideos,
    cameraEverywhere: cameraEverywhere ?? this.cameraEverywhere,
    callCamera: callCamera ?? this.callCamera,
    auditMarks: auditMarks ?? this.auditMarks,
    outbox: outbox ?? this.outbox,
    quickKeys: quickKeys ?? this.quickKeys,
    approveBy: approveBy ?? this.approveBy,
    guideSeen: guideSeen ?? this.guideSeen,
  );

  Map<String, Object?> toJson() => {
    'quickKeys': quickKeys.toJson(),
    'approveBy': approveBy.name,
    'guideSeen': guideSeen,
    'language': language.name,
    'mode': mode.name,
    'theme': theme.name,
    'startPage': startPage.name,
    'lastDeviceId': ?lastDeviceId,
    'fileSort': fileSort.name,
    'downloadDir': ?downloadDir,
    'autoReconnect': autoReconnect,
    'discovery': discovery,
    'askOnMobileData': askOnMobileData,
    'quality': quality.name,
    'deviceQuality': {
      for (final e in deviceQuality.entries) e.key: e.value.name,
    },
    'pinnedApps': pinnedApps,
    'shortcuts': {
      for (final e in shortcuts.entries)
        e.key: [for (final p in e.value) p.toJson()],
    },
    'mirrorDevices': mirrorDevices.toList(),
    'callDevices': callDevices.toList(),
    'callsOff': callsOff.toList(),
    'clipboardImages': clipboardImages.toList(),
    'clipboardOff': clipboardOff.toList(),
    'hideNotificationContent': hideNotificationContent,
    'startFullscreen': startFullscreen,
    'screenLastFrame': screenLastFrame,
    'showStats': showStats,
    'showKeysBar': showKeysBar,
    'touchMode': touchMode.name,
    'zoomFollowPad': zoomFollowPad,
    'zoomFollowDirect': zoomFollowDirect,
    'sideMenuOpen': sideMenuOpen,
    'padLayouts': [for (final l in padLayouts) l.toJson()],
    'padLayoutId': ?padLayoutId,
    'padVibration': padVibration,
    'btKeyLayout': btKeyLayout.name,
    'btHost': ?btHost,
    'btBackground': btBackground,
    'updateCheck': updateCheck,
    'pcAudioDelay': pcAudioDelay.name,
    'pcAudioLow': pcAudioLow,
    'presentationMinutes': presentationMinutes,
    'backupFolders': backupFolders,
    'backupVideos': backupVideos,
    'cameraEverywhere': cameraEverywhere,
    'callCamera': ?callCamera,
    'auditMarks': {for (final e in auditMarks.entries) e.key: e.value.toJson()},
    'outbox': {
      for (final e in outbox.entries)
        e.key: [for (final m in e.value) m.toJson()],
    },
  };

  /// Bozuk ya da eksik alan yalnız kendi varsayılanına döner; bilinmeyen anahtar yok sayılır.
  factory AppPrefs.fromJson(Object? json) {
    const d = AppPrefs();
    if (json is! Map) return d;
    T pick<T extends Enum>(String key, List<T> values, T fallback) =>
        values.where((v) => v.name == json[key]).firstOrNull ?? fallback;
    bool flag(String key, bool fallback) => switch (json[key]) {
      final bool v => v,
      _ => fallback,
    };
    String? text(String key) => switch (json[key]) {
      final String v when v.isNotEmpty => v,
      _ => null,
    };
    return AppPrefs(
      quickKeys: QuickKeys.fromJson(json['quickKeys']),
      approveBy: pick('approveBy', ApproveBy.values, d.approveBy),
      guideSeen: flag('guideSeen', d.guideSeen),
      language: pick('language', AppLanguage.values, d.language),
      mode: pick('mode', ThemeMode.values, d.mode),
      theme: pick('theme', RcThemeId.values, d.theme),
      startPage: pick('startPage', StartPage.values, d.startPage),
      lastDeviceId: text('lastDeviceId'),
      fileSort: pick('fileSort', FileSort.values, d.fileSort),
      downloadDir: text('downloadDir'),
      autoReconnect: flag('autoReconnect', d.autoReconnect),
      discovery: flag('discovery', d.discovery),
      askOnMobileData: flag('askOnMobileData', d.askOnMobileData),
      quality: pick('quality', ScreenQuality.values, d.quality),
      deviceQuality: {
        if (json['deviceQuality'] case final Map<Object?, Object?> m)
          for (final MapEntry(:key, :value) in m.entries)
            if (key is String)
              for (final q in ScreenQuality.values)
                if (q.name == value) key: q,
      },
      pinnedApps: {
        if (json['pinnedApps'] case final Map<Object?, Object?> m)
          for (final MapEntry(:key, :value) in m.entries)
            if (key is String && value is List)
              key: value.whereType<String>().toList(),
      },
      shortcuts: {
        if (json['shortcuts'] case final Map<Object?, Object?> m)
          for (final MapEntry(:key, :value) in m.entries)
            if (key is String && value is List)
              key: [for (final p in value) ?ShortcutPage.tryParse(p)],
      },
      clipboardImages: {
        if (json['clipboardImages'] case final List<Object?> l)
          for (final x in l)
            if (x is String) x,
      },
      mirrorDevices: {
        if (json['mirrorDevices'] case final List<Object?> l)
          ...l.whereType<String>(),
      },
      callDevices: {
        if (json['callDevices'] case final List<Object?> l)
          ...l.whereType<String>(),
      },
      callsOff: {
        if (json['callsOff'] case final List<Object?> l)
          ...l.whereType<String>(),
      },
      clipboardOff: {
        if (json['clipboardOff'] case final List<Object?> l)
          ...l.whereType<String>(),
      },
      hideNotificationContent: flag(
        'hideNotificationContent',
        d.hideNotificationContent,
      ),
      startFullscreen: flag('startFullscreen', d.startFullscreen),
      screenLastFrame: flag('screenLastFrame', d.screenLastFrame),
      showStats: flag('showStats', d.showStats),
      showKeysBar: flag('showKeysBar', d.showKeysBar),
      touchMode: pick('touchMode', TouchMode.values, d.touchMode),
      zoomFollowPad: flag('zoomFollowPad', d.zoomFollowPad),
      zoomFollowDirect: flag('zoomFollowDirect', d.zoomFollowDirect),
      sideMenuOpen: flag('sideMenuOpen', d.sideMenuOpen),
      padLayouts: [
        if (json['padLayouts'] case final List<Object?> l)
          for (final e in l) ?PadLayout.tryParse(e),
      ],
      padLayoutId: text('padLayoutId'),
      padVibration: flag('padVibration', d.padVibration),
      btKeyLayout: pick('btKeyLayout', BtKeyLayout.values, d.btKeyLayout),
      btHost: text('btHost'),
      btBackground: flag('btBackground', d.btBackground),
      updateCheck: flag('updateCheck', d.updateCheck),
      pcAudioDelay: pick('pcAudioDelay', PcAudioDelay.values, d.pcAudioDelay),
      pcAudioLow: flag('pcAudioLow', d.pcAudioLow),
      presentationMinutes: switch (json['presentationMinutes']) {
        final int v when kPresentationMinutes.contains(v) => v,
        _ => d.presentationMinutes,
      },
      backupFolders: {
        if (json['backupFolders'] case final Map<Object?, Object?> m)
          for (final MapEntry(:key, :value) in m.entries)
            if (key is String && value is String) key: value,
      },
      backupVideos: json['backupVideos'] == true,
      cameraEverywhere: flag('cameraEverywhere', d.cameraEverywhere),
      callCamera: text('callCamera'),
      auditMarks: {
        if (json['auditMarks'] case final Map<Object?, Object?> m)
          for (final MapEntry(:key, :value) in m.entries)
            if (key is String) key: ?AuditMark.tryParse(value),
      },
      outbox: {
        if (json['outbox'] case final Map<Object?, Object?> m)
          for (final MapEntry(:key, :value) in m.entries)
            if (key is String && value is List)
              key: [for (final x in value) ?OutgoingMessage.tryParse(x)],
      },
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppPrefs && jsonEncode(toJson()) == jsonEncode(other.toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

/// Tercih kaydının deposu (testlerde sahtesi).
abstract class AppPrefsStore {
  Future<String?> read();
  Future<void> write(String json);
}

/// Eşleşme kayıtlarıyla aynı güvenli depo; yeni bağımlılık gerekmez (ADR-0036 §6).
class SecureAppPrefsStore implements AppPrefsStore {
  SecureAppPrefsStore([FlutterSecureStorage? storage])
    : _s = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _s;
  static const _key = 'rc.appPrefs.v1';

  @override
  Future<String?> read() => _s.read(key: _key);
  @override
  Future<void> write(String json) => _s.write(key: _key, value: json);
}

/// Açılışta tercihleri okur. Kayıt yok ya da bozuksa varsayılanlar döner. Depo hata verir ya da
/// [timeout] içinde yanıt vermezse null döner: uygulama varsayılanlarla açılır, ama sağlam
/// olabilecek kaydın üzerine okunmadan yazılmaz ([AppPrefsNotifier]).
Future<AppPrefs?> loadAppPrefs(
  AppPrefsStore store, {
  Duration timeout = const Duration(seconds: 2),
}) async {
  try {
    return _parse(await store.read().timeout(timeout));
  } catch (_) {
    return null;
  }
}

AppPrefs _parse(String? raw) {
  try {
    return raw == null
        ? const AppPrefs(guideSeen: false)
        : AppPrefs.fromJson(jsonDecode(raw));
  } on FormatException {
    return const AppPrefs();
  }
}

/// `main`'in `runApp`'tan önce okuduğu tercihler (ilk karede doğru tema için); okunamadıysa
/// null.
final initialAppPrefsProvider = Provider<AppPrefs?>((ref) => const AppPrefs());

final appPrefsStoreProvider = Provider<AppPrefsStore>(
  (ref) => SecureAppPrefsStore(),
);

/// Güncel tercihler. [change] durumu hemen değiştirir, kaydı sırayla yazar; yazılamazsa
/// yalnız o değişiklik geri alınır ve hata çağırana ulaşır.
class AppPrefsNotifier extends Notifier<AppPrefs> {
  late AppPrefs _saved;
  final _pending = <AppPrefs Function(AppPrefs)>[];
  Future<void> _tail = Future.value();

  /// Açılışta kayıt okunamadı: ilk yazmadan önce yeniden okunur.
  bool _unread = false;

  @override
  AppPrefs build() {
    final initial = ref.watch(initialAppPrefsProvider);
    _saved = initial ?? const AppPrefs();
    _unread = initial == null;
    if (_unread) {
      final store = ref.read(appPrefsStoreProvider);
      _tail = _tail.then((_) => _reread(store)).catchError((Object _) {});
    }
    return _saved;
  }

  /// Geç yanıt veren depodaki kaydı alır. Yanıt yine gelmezse hata fırlatır (yazılmaz); depo
  /// hata verirse kayıt okunamaz sayılır ve sonraki yazma onu yeniler.
  Future<void> _reread(AppPrefsStore store) async {
    if (!_unread) return;
    try {
      _saved = _parse(await store.read().timeout(const Duration(seconds: 10)));
    } on TimeoutException {
      rethrow;
    } catch (_) {
      // ör. anahtar deposu sıfırlanmış: eski kayıt artık açılamaz
    }
    _unread = false;
    if (ref.mounted) state = _pending.fold(_saved, (p, g) => g(p));
  }

  Future<void> change(AppPrefs Function(AppPrefs) f) {
    _pending.add(f);
    state = f(state);
    final store = ref.read(appPrefsStoreProvider);
    final run = _tail.then((_) async {
      try {
        await _reread(store);
        final next = f(_saved);
        await store.write(jsonEncode(next.toJson()));
        _saved = next;
      } finally {
        _pending.remove(f);
        if (ref.mounted) state = _pending.fold(_saved, (p, g) => g(p));
      }
    });
    _tail = run.catchError((Object _) {});
    return run;
  }

  /// Kaydedilemezse önemsenmeyen değişiklikler (son cihaz, menü durumu).
  void changeQuietly(AppPrefs Function(AppPrefs) f) =>
      unawaited(change(f).catchError((Object _) {}));
}

final appPrefsProvider = NotifierProvider<AppPrefsNotifier, AppPrefs>(
  AppPrefsNotifier.new,
);

/// Sayfa dışında (bildirim, tepsi) kullanılan metinler, seçili dilde.
final l10nProvider = Provider<RcLocalizations>(
  (ref) => lookupRcLocalizations(
    ref.watch(appPrefsProvider.select((p) => p.language)).locale,
  ),
);

/// Dili uygulama dışındaki yazılara (Android bildirimleri, Windows ajanının pencereleri)
/// iletir; açılışta ve dil değişince çalışır. Uygulamalar override eder.
final languageSyncProvider = Provider<void>((ref) {});

/// Ekranı açarken kullanılacak kalite: cihaza özel, yoksa varsayılan.
ScreenQuality qualityFor(AppPrefs p, String deviceId) =>
    p.deviceQuality[deviceId] ?? p.quality;
