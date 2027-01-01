import 'dart:typed_data';

import 'package:digital_balance_ui/digital_balance_ui.dart'
    show BalanceApi, PhoneLimitApi;
import 'package:rc_core/rc_core.dart';

import 'balance_link.dart';
import 'device_admin.dart';

/// Eşleşmiş bir ajanla açık bağlantı (cihaz paneli açıkken yaşar).
abstract class AgentSession {
  /// Bağlantı açılırken alınan `device.info`.
  DeviceInfo get info;

  /// Bağlantı kapanınca tamamlanır.
  Future<void> get done;

  Future<Capabilities> capabilities();
  Stream<Capabilities> get capabilityChanges;

  /// Yönetici Modu (§5.18); yalnız `admin.elevation` yeteneği olan cihazda.
  ElevationApi get elevation;

  /// Denetim günlüğü (§5.19); `admin.audit` yeteneği.
  AuditApi get audit;

  /// Uzaktan ayarlar (§5.20); `admin.remote` yeteneği.
  DeviceAdmin get admin;

  /// Mesajlar (§5.21); `message.chat` yeteneği.
  MessageApi get messages;

  /// Dijital denge (§5.23); `balance.limit` yeteneği.
  BalanceApi get balance;

  /// Telefonun günlük süresi (§5.26); `balance.phone` yeteneği.
  PhoneLimitApi get phoneTime;

  /// Ayar kilidi (§5.25); `lock.settings` yeteneği.
  RemoteLockApi get lockApi;

  /// Güvenlik ağı (§5.24); `netguard` yeteneği.
  NetguardApi get netguard;

  /// Görüşme (§5.22); yalnız `support.call` yeteneği olan cihazda.
  SupportAdminApi get support;
  Future<DateTime> shutdown({int delaySeconds = 0, bool force = false});
  Future<DateTime> restart({int delaySeconds = 0, bool force = false});
  Future<bool> cancelPower();
  Future<PowerPending?> powerState();
  Future<void> sleep();
  Future<void> hibernate();
  Future<void> logoff({bool force = false});
  Future<void> lock();
  Future<SystemInfo> systemInfo();
  Future<List<ProcessInfo>> processes();
  Future<void> killProcess(int pid, {String? name});
  Future<Set<int>> watchProcess({int? pid, String? name, bool on = true});
  Future<AudioState> audio();
  Future<AudioState> setVolume(int volume);
  Future<AudioState> setMuted(bool muted);
  Future<void> mediaKey(MediaKey key);
  Future<NowPlaying> nowPlaying();
  Future<void> controlMedia(MediaAction action, {Duration? position});
  Future<Uint8List> mediaArt(String id);
  Future<void> sendKeys(List<String> codes);
  Future<void> sendInput(List<Map<String, Object?>> events);
  Future<void> movePointer(double x, double y);
  Future<void> hidePointer();

  // Uygulamalar ve pencereler (§5.11, §5.12)
  Future<AppList> apps({bool refresh = false});
  Future<Map<String, Uint8List?>> appIcons(List<String> ids);
  Future<void> launchApp(String id);
  Future<List<WindowInfo>> windows();
  Future<void> activateWindow(String id);
  Future<void> closeWindow(String id);

  // Pano (§5.13)
  Future<ClipboardContent> clipboard({bool allowSensitive = false});
  Future<void> setClipboard(String text, {bool sensitive = false});

  /// Karşı cihazda kopyalananların haberini açar; [clipboardChanges] kimlik verir.
  Future<ClipboardMark?> watchClipboard();
  Stream<String> get clipboardChanges;

  /// Pano görselleri (ADR-0053).
  Stream<String> get clipboardImageChanges;
  Future<ClipboardImage> clipboardImage();
  Future<void> setClipboardImage(Uint8List image);

  // Telefon bildirimleri (§5.14)
  Stream<NotificationEvent> get notificationEvents;
  Future<void> subscribeNotifications(bool on);
  Future<List<PhoneNotification>> notifications();
  Future<void> dismissNotification(String key);
  Future<void> notificationAction(
    PhoneNotification n,
    NotificationAction a, {
    String? text,
  });
  Future<Map<String, Uint8List?>> notificationIcons(List<String> packages);

  // Gelen arama (§5.17)
  Stream<CallEvent> get callEvents;
  Future<List<PhoneCall>> subscribeCalls(bool on);
  Future<void> silenceCall(String id);
  Future<void> answerCall(String id);
  Future<void> declineCall(String id);

  // Android ajanı (§5.7, §5.9)
  Future<void> globalAction(GlobalAction a);

  /// "Telefonumu bul"; [on] null: yalnız durum.
  Future<bool> ring({bool? on});
  Future<List<StreamVolume>> audioStreams();
  Future<List<StreamVolume>> setStream(AudioStream s, int volume);
  Future<RingerMode> ringerMode();
  Future<RingerMode> setRingerMode(RingerMode m);

  // Dosyalar (protocol/README.md §5.8)
  Future<FsRoots> fsRoots();
  Future<FsListing> fsList(String path, {bool showHidden = false});

  /// Adıyla arama; [path] null ise bütün bilgisayarda.
  Future<FsSearchResult> fsSearch(
    String query, {
    String? path,
    bool showHidden = false,
  });
  Future<void> fsMkdir(String path);
  Future<String> fsRename(String path, String newName);

  /// Geri Dönüşüm Kutusu'na ([permanent] false) veya kalıcı siler; oturum
  /// yoksa geri dönüşüm [RcNoSessionException] verir.
  Future<List<DeleteResult>> fsDelete(
    List<String> paths, {
    bool permanent = false,
  });
  String fsJoin(String dir, String name);

  // Ekran yayını (protocol/README.md §5.10)
  Future<List<MonitorInfo>> screenMonitors();
  Future<ScreenOffer> screenStart({
    int monitor = 0,
    ScreenQuality quality = ScreenQuality.medium,
    bool hideIndicator = false,
  });
  Future<void> screenAnswer(String sdp);
  Future<ScreenConfig> screenConfigure({int? monitor, ScreenQuality? quality});
  Future<void> screenCursor(bool active);
  Future<void> screenElevate({String? password});

  /// Ctrl+Alt+Del (`screen.sendSas`); karşı PC'de izin gerekir.
  Future<void> screenSendSas();
  Future<void> screenRecord(bool active);
  Future<void> screenStop();
  Stream<ScreenEvent> get screenEvents;

  // Telefon kamerası (ADR-0061)
  Future<CameraOffer> cameraStart();
  Future<void> cameraAnswer(String sdp);
  Future<CameraSettings> cameraConfigure({
    CameraFacing? facing,
    CameraResolution? resolution,
    int? rotation,
  });
  Future<void> cameraStop();
  Stream<CameraEvent> get cameraEvents;

  // Oyun kolu (ADR-0040)
  Future<GamepadStatus> gamepadStatus();
  Future<GamepadOffer> gamepadStart();
  Future<void> gamepadAnswer(String id, String sdp);
  Future<void> gamepadStop(String id);
  Stream<GamepadStopped> get gamepadStopped;

  Future<void> close();
}

/// `rc_core` bağlantısı üzerinde gerçek uygulama.
class RcAgentSession implements AgentSession {
  RcAgentSession(this._c, this.info)
    : _pc = PcControl(_c),
      _fs = FsClient(_c),
      _screen = ScreenClient(_c),
      _camera = CameraClient(_c),
      _gamepad = GamepadClient(_c),
      elevation = ElevationClient(_c.requestWithTimeout, _c.events),
      audit = AuditClient(_c.requestWithTimeout),
      admin = RcDeviceAdmin(_c.requestWithTimeout, _c.events),
      messages = MessageClient(_c.requestWithTimeout, _c.events),
      balance = balanceApi(BalanceChannel(_c.requestWithTimeout, _c.events)),
      phoneTime = PhoneTimeClient(
        BalanceChannel(_c.requestWithTimeout, _c.events),
      ),
      lockApi = LockClient(_c.requestWithTimeout, _c.events),
      netguard = NetguardClient(_c.requestWithTimeout, _c.events),
      support = SupportClient(_c.requestWithTimeout, _c.events);

  final RcConnection _c;
  final PcControl _pc;
  final FsClient _fs;
  final ScreenClient _screen;
  final CameraClient _camera;
  final GamepadClient _gamepad;
  @override
  final ElevationApi elevation;
  @override
  final AuditApi audit;
  @override
  final DeviceAdmin admin;
  @override
  final MessageApi messages;
  @override
  final BalanceApi balance;
  @override
  final PhoneLimitApi phoneTime;
  @override
  final RemoteLockApi lockApi;
  @override
  final NetguardApi netguard;
  @override
  final SupportAdminApi support;
  @override
  final DeviceInfo info;

  @override
  Future<void> get done => _c.done;
  @override
  Future<Capabilities> capabilities() => _pc.capabilities();
  @override
  Stream<Capabilities> get capabilityChanges => _pc.capabilityChanges;
  @override
  Future<DateTime> shutdown({int delaySeconds = 0, bool force = false}) =>
      _pc.shutdown(delaySeconds: delaySeconds, force: force);
  @override
  Future<DateTime> restart({int delaySeconds = 0, bool force = false}) =>
      _pc.restart(delaySeconds: delaySeconds, force: force);
  @override
  Future<bool> cancelPower() => _pc.cancelPower();
  @override
  Future<PowerPending?> powerState() => _pc.powerState();
  @override
  Future<void> sleep() => _pc.sleep();
  @override
  Future<void> hibernate() => _pc.hibernate();
  @override
  Future<void> logoff({bool force = false}) => _pc.logoff(force: force);
  @override
  Future<void> lock() => _pc.lock();
  @override
  Future<SystemInfo> systemInfo() => _pc.systemInfo();
  @override
  Future<List<ProcessInfo>> processes() => _pc.processes();
  @override
  Future<void> killProcess(int pid, {String? name}) =>
      _pc.killProcess(pid, name: name);
  @override
  Future<Set<int>> watchProcess({int? pid, String? name, bool on = true}) =>
      _pc.watchProcess(pid: pid, name: name, on: on);
  @override
  Future<AudioState> audio() => _pc.audio();
  @override
  Future<AudioState> setVolume(int volume) => _pc.setVolume(volume);
  @override
  Future<AudioState> setMuted(bool muted) => _pc.setMuted(muted);
  @override
  Future<void> mediaKey(MediaKey key) => _pc.mediaKey(key);
  @override
  Future<NowPlaying> nowPlaying() => _pc.nowPlaying();
  @override
  Future<void> controlMedia(MediaAction action, {Duration? position}) =>
      _pc.controlMedia(action, position: position);
  @override
  Future<Uint8List> mediaArt(String id) => _pc.mediaArt(id);
  @override
  Future<void> sendKeys(List<String> codes) => _pc.sendKeys(codes);
  @override
  Future<void> sendInput(List<Map<String, Object?>> events) =>
      _pc.sendInput(events);
  @override
  Future<void> movePointer(double x, double y) => _pc.movePointer(x, y);
  @override
  Future<void> hidePointer() => _pc.hidePointer();
  @override
  Future<AppList> apps({bool refresh = false}) => _pc.apps(refresh: refresh);
  @override
  Future<Map<String, Uint8List?>> appIcons(List<String> ids) =>
      _pc.appIcons(ids);
  @override
  Future<void> launchApp(String id) => _pc.launchApp(id);
  @override
  Future<List<WindowInfo>> windows() => _pc.windows();
  @override
  Future<void> activateWindow(String id) => _pc.activateWindow(id);
  @override
  Future<void> closeWindow(String id) => _pc.closeWindow(id);
  @override
  Future<ClipboardContent> clipboard({bool allowSensitive = false}) =>
      _pc.clipboard(allowSensitive: allowSensitive);
  @override
  Future<void> setClipboard(String text, {bool sensitive = false}) =>
      _pc.setClipboard(text, sensitive: sensitive);
  @override
  Future<ClipboardMark?> watchClipboard() => _pc.watchClipboard();
  @override
  Stream<String> get clipboardChanges => _pc.clipboardChanges;
  @override
  Stream<String> get clipboardImageChanges => _pc.clipboardImageChanges;
  @override
  Future<ClipboardImage> clipboardImage() => _pc.clipboardImage();
  @override
  Future<void> setClipboardImage(Uint8List image) =>
      _pc.setClipboardImage(image);
  @override
  Stream<NotificationEvent> get notificationEvents => _pc.notificationEvents;
  @override
  Future<void> subscribeNotifications(bool on) =>
      _pc.subscribeNotifications(on);
  @override
  Future<List<PhoneNotification>> notifications() => _pc.notifications();
  @override
  Future<void> dismissNotification(String key) => _pc.dismissNotification(key);
  @override
  Future<void> notificationAction(
    PhoneNotification n,
    NotificationAction a, {
    String? text,
  }) => _pc.notificationAction(n, a, text: text);
  @override
  Future<Map<String, Uint8List?>> notificationIcons(List<String> packages) =>
      _pc.notificationIcons(packages);
  @override
  Stream<CallEvent> get callEvents => _pc.callEvents;
  @override
  Future<List<PhoneCall>> subscribeCalls(bool on) => _pc.subscribeCalls(on);
  @override
  Future<void> silenceCall(String id) => _pc.silenceCall(id);
  @override
  Future<void> answerCall(String id) => _pc.answerCall(id);
  @override
  Future<void> declineCall(String id) => _pc.declineCall(id);
  @override
  Future<void> globalAction(GlobalAction a) => _pc.globalAction(a);
  @override
  Future<bool> ring({bool? on}) => _pc.ring(on: on);
  @override
  Future<List<StreamVolume>> audioStreams() => _pc.audioStreams();
  @override
  Future<List<StreamVolume>> setStream(AudioStream s, int volume) =>
      _pc.setStream(s, volume);
  @override
  Future<RingerMode> ringerMode() => _pc.ringerMode();
  @override
  Future<RingerMode> setRingerMode(RingerMode m) => _pc.setRingerMode(m);
  @override
  Future<FsRoots> fsRoots() => _fs.roots();
  @override
  Future<FsListing> fsList(String path, {bool showHidden = false}) =>
      _fs.list(path, showHidden: showHidden);
  @override
  Future<FsSearchResult> fsSearch(
    String query, {
    String? path,
    bool showHidden = false,
  }) => _fs.search(query, path: path, showHidden: showHidden);
  @override
  Future<void> fsMkdir(String path) => _fs.mkdir(path);
  @override
  Future<String> fsRename(String path, String newName) =>
      _fs.rename(path, newName);
  @override
  Future<List<DeleteResult>> fsDelete(
    List<String> paths, {
    bool permanent = false,
  }) => _fs.delete(paths, permanent: permanent);
  @override
  String fsJoin(String dir, String name) => _fs.join(dir, name);
  @override
  Future<List<MonitorInfo>> screenMonitors() => _screen.monitors();
  @override
  Future<ScreenOffer> screenStart({
    int monitor = 0,
    ScreenQuality quality = ScreenQuality.medium,
    bool hideIndicator = false,
  }) => _screen.start(
    monitor: monitor,
    quality: quality,
    hideIndicator: hideIndicator,
  );
  @override
  Future<void> screenAnswer(String sdp) => _screen.answer(sdp);
  @override
  Future<ScreenConfig> screenConfigure({
    int? monitor,
    ScreenQuality? quality,
  }) => _screen.configure(monitor: monitor, quality: quality);
  @override
  Future<void> screenCursor(bool active) => _screen.cursor(active);
  @override
  Future<void> screenElevate({String? password}) =>
      _screen.elevate(password: password);
  @override
  Future<void> screenSendSas() => _screen.sendSas();
  @override
  Future<void> screenRecord(bool active) => _screen.record(active);
  @override
  Future<void> screenStop() => _screen.stop();
  @override
  Stream<ScreenEvent> get screenEvents => _screen.events;
  @override
  Future<CameraOffer> cameraStart() => _camera.start();
  @override
  Future<void> cameraAnswer(String sdp) => _camera.answer(sdp);
  @override
  Future<CameraSettings> cameraConfigure({
    CameraFacing? facing,
    CameraResolution? resolution,
    int? rotation,
  }) => _camera.configure(
    facing: facing,
    resolution: resolution,
    rotation: rotation,
  );
  @override
  Future<void> cameraStop() => _camera.stop();
  @override
  Stream<CameraEvent> get cameraEvents => _camera.events;
  @override
  Future<GamepadStatus> gamepadStatus() => _gamepad.status();
  @override
  Future<GamepadOffer> gamepadStart() => _gamepad.start();
  @override
  Future<void> gamepadAnswer(String id, String sdp) => _gamepad.answer(id, sdp);
  @override
  Future<void> gamepadStop(String id) => _gamepad.stop(id);
  @override
  Stream<GamepadStopped> get gamepadStopped => _gamepad.stopped;
  @override
  Future<void> close() => _c.close();
}
