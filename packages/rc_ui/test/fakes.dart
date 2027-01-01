import 'dart:async';
import 'dart:typed_data';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netguard_ui/netguard_ui.dart' show GuardStore;
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/screens/settings/remote_pc_settings.dart';

const fp = 'abababababababababababababababababababababababababababababababab';

PairedAgent agent(
  String id, {
  String name = 'Çalışma Masası PC',
  String host = '192.168.1.20',
}) => PairedAgent(
  deviceId: id,
  name: name,
  host: host,
  port: 47800,
  fingerprint: fp,
  token: 't-$id',
);

class FakeStore implements PairedAgentStore {
  FakeStore([List<PairedAgent>? initial]) : agents = [...?initial];
  List<PairedAgent> agents;
  @override
  Future<List<PairedAgent>> load() async => [...agents];
  @override
  Future<void> save(List<PairedAgent> a) async => agents = [...a];
  @override
  Future<String> clientId() async => 'client-1';

  String? name;
  @override
  Future<String?> clientName() async => name;
  @override
  Future<void> setClientName(String n) async => name = n;
}

/// Tercih deposu: yazılanları sırayla saklar.
class FakePrefsStore implements AppPrefsStore {
  FakePrefsStore([this.value]);
  String? value;
  final writes = <String>[];

  /// Verilirse `write` bu hatayı fırlatır.
  Object? writeError;

  /// Verilirse `write` bu tamamlanana kadar bekler.
  Completer<void>? gate;

  AppPrefs get last => AppPrefs.fromJson(jsonDecode(writes.last));

  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String json) async {
    await gate?.future;
    if (writeError case final e?) throw e;
    writes.add(json);
    value = json;
  }
}

class FakeDiscovery implements AgentDiscovery {
  FakeDiscovery([this.initial = const []]);
  final List<DiscoveredAgent> initial;
  @override
  Stream<List<DiscoveredAgent>> watch() => Stream.value(initial);
}

class FakeSasSession implements SasSession {
  FakeSasSession(this.sas, {this.result, this.delay = Duration.zero});
  @override
  final String sas;
  final PairedAgent? result;
  final Duration delay;
  var cancelled = false;
  @override
  Future<PairedAgent> confirm() async {
    await Future<void>.delayed(delay);
    return result!;
  }

  @override
  Future<void> cancel() async => cancelled = true;
}

const sampleInfo = DeviceInfo(
  deviceId: 'pc-1',
  deviceName: 'Çalışma Masası PC',
  platform: 'windows',
  osVersion: 'Windows 11 Pro (26200)',
  appVersion: '0.1.0',
);

const androidInfo = DeviceInfo(
  deviceId: 'pc-1',
  deviceName: 'Pixel 8',
  platform: 'android',
  osVersion: 'Android 15 (API 35)',
  appVersion: '0.4.0',
);

/// capabilities_android_result vektörü gibi: [accessibility] false ise eylemler no_permission.
Capabilities androidCaps({bool accessibility = true, bool allFiles = true}) {
  CapabilityState g(bool b) =>
      b ? CapabilityState.available : CapabilityState.noPermission;
  return Capabilities(
    states: {
      Cap.powerLock: g(accessibility),
      Cap.androidGlobalAction: g(accessibility),
      Cap.androidRing: CapabilityState.available,
      Cap.systemInfo: CapabilityState.available,
      Cap.audioVolume: CapabilityState.available,
      Cap.audioMedia: CapabilityState.available,
      Cap.audioStreams: CapabilityState.available,
      Cap.audioRinger: CapabilityState.available,
      Cap.fsRead: g(allFiles),
      Cap.fsWrite: g(allFiles),
      Cap.fsRecycle: CapabilityState.unsupported,
      Cap.powerShutdown: CapabilityState.unsupported,
      Cap.powerRestart: CapabilityState.unsupported,
      Cap.powerSleep: CapabilityState.unsupported,
      Cap.powerHibernate: CapabilityState.unsupported,
      Cap.powerLogoff: CapabilityState.unsupported,
      Cap.processList: CapabilityState.unsupported,
      Cap.processKill: CapabilityState.unsupported,
    },
    sessionActive: true,
    permissions: AgentPermissions(
      accessibility: accessibility,
      allFiles: allFiles,
      notificationPolicy: false,
      batteryOptimization: true,
      notifications: true,
    ),
  );
}

const allCaps = [
  Cap.powerShutdown,
  Cap.powerRestart,
  Cap.powerSleep,
  Cap.powerHibernate,
  Cap.powerLogoff,
  Cap.powerLock,
  Cap.systemInfo,
  Cap.processList,
  Cap.processKill,
  Cap.processWatch,
  Cap.audioVolume,
  Cap.audioMedia,
  Cap.fsRead,
  Cap.fsSearch,
  Cap.fsWrite,
  Cap.fsRecycle,
];

const sessionCaps = {
  Cap.powerLogoff,
  Cap.powerLock,
  Cap.audioVolume,
  Cap.audioMedia,
  Cap.fsRecycle,
};

/// Uygulamalar bölümü olan PC.
Capabilities withApps(Capabilities c, {bool session = true}) => Capabilities(
  states: {
    ...c.states,
    for (final k in [Cap.appLaunch, Cap.windowControl])
      k: session ? CapabilityState.available : CapabilityState.noSession,
  },
  sessionActive: c.sessionActive,
  user: c.user,
);

/// [session] false ise oturum gerektirenler no_session; [except] unsupported.
Capabilities caps({
  bool session = true,
  Set<String> except = const {},
  Set<String> extra = const {},
}) => Capabilities(
  states: {
    for (final c in {...allCaps, ...extra})
      c: except.contains(c)
          ? CapabilityState.unsupported
          : (!session && sessionCaps.contains(c))
          ? CapabilityState.noSession
          : CapabilityState.available,
  },
  sessionActive: session,
  user: session ? 'İsmail' : null,
);

SystemInfo sampleSys({
  BatteryInfo? battery,
  String? window,
  CpuInfo cpu = const CpuInfo('AMD Ryzen 7', 16, 12),
}) => SystemInfo(
  hostname: 'MASAUSTU',
  osVersion: 'Windows 11 Pro (26200)',
  uptime: const Duration(seconds: 5400),
  cpu: cpu,
  memory: const MemoryInfo(34359738368, 12884901888),
  disks: const [DiskInfo('C:', 'Sistem', 1000202039296, 402653184000)],
  network: const [
    NetInfo('Wi-Fi', ['192.168.1.20'], 1200, 800),
  ],
  battery: battery,
  activeWindow: window,
);

FsEntry fsFile(
  String name, {
  int size = 100,
  DateTime? modified,
  bool hidden = false,
}) => FsEntry(
  name: name,
  type: FsEntryType.file,
  size: size,
  modified: modified ?? DateTime.utc(2026, 1, 1),
  hidden: hidden,
  readOnly: false,
);

FsEntry fsDir(String name, {DateTime? modified}) => FsEntry(
  name: name,
  type: FsEntryType.dir,
  size: 0,
  modified: modified ?? DateTime.utc(2025, 6, 1),
  hidden: false,
  readOnly: false,
);

/// Sahte ajandaki klasör ağacı: yol → girdiler (`fsErrors`'taki yol hata verir).
Map<String, List<FsEntry>> sampleTree() => {
  r'C:\': [
    fsDir('Users'),
    fsDir('Zeta'),
    fsDir('Gizli'),
    fsFile('pagefile.sys', size: 1 << 30, hidden: true),
    fsFile('b.txt', size: 5000, modified: DateTime.utc(2026, 1, 2)),
    fsFile('a.txt', size: 200, modified: DateTime.utc(2026, 3, 1)),
  ],
  r'C:\Users': [fsDir('ali'), fsDir('Büyük')],
  r'C:\Users\ali': [],
  r'C:\Users\Büyük': [fsFile('1.bin')],
  r'C:\Zeta': [],
};

class FakeFilePrefs implements FilePrefsStore {
  final hidden = <String, bool>{};
  @override
  Future<bool> showHidden(String deviceId) async => hidden[deviceId] ?? false;
  @override
  Future<void> setShowHidden(String deviceId, bool value) async =>
      hidden[deviceId] = value;
}

/// Ajan ve yerel kanal gibi: hassas metin izinsiz gelmez.
ClipboardContent hideSensitive(ClipboardContent c, bool allow) =>
    c.sensitive && !allow ? const ClipboardContent(sensitive: true) : c;

class FakeLocalClipboard implements LocalClipboard {
  var content = const ClipboardContent();

  /// Android 13+: kopyalamayı sistem bildirir.
  var notifies = false;
  Object? error;
  final reads = <bool>[];
  final writes = <(String, bool)>[];

  @override
  Future<ClipboardContent> read({bool allowSensitive = false}) async {
    reads.add(allowSensitive);
    if (error case final e?) throw e;
    return hideSensitive(content, allowSensitive);
  }

  @override
  Future<bool> write(String text, {bool sensitive = false}) async {
    if (error case final e?) throw e;
    writes.add((text, sensitive));
    return notifies;
  }

  var image = const ClipboardImage();
  final images = <Uint8List>[];
  @override
  Future<ClipboardImage> readImage() async {
    if (error case final e?) throw e;
    return image;
  }

  @override
  Future<void> writeImage(Uint8List image) async {
    if (error case final e?) throw e;
    images.add(image);
  }

  /// Telefonda kopyalanan metin; null: panodaki metni biz yazdık.
  ClipboardMark? marked;
  final changes_ = StreamController<void>.broadcast();
  @override
  Stream<void> get changes => changes_.stream;
  @override
  Future<ClipboardMark?> mark() async => marked;
}

class FakeTray implements DesktopTray {
  final active = <bool>[];
  final shown = <(String title, String body, String tag)>[];
  final clicks_ = StreamController<String>.broadcast();
  var auto = false;
  @override
  Future<void> setActive(bool on) async => active.add(on);
  final status = <String?>[];
  @override
  Future<void> setStatus(
    String? text, {
    bool canAsk = false,
    bool? child,
    List<TrayPerson> people = const [],
  }) async {
    this.people = people;
    status.add(text);
    this.canAsk = canAsk;
    this.child = child;
  }

  List<TrayPerson> people = const [];
  final gives_ = StreamController<String>.broadcast();
  @override
  Stream<String> get giveRequests => gives_.stream;

  bool? child;
  final children_ = StreamController<void>.broadcast();
  @override
  Stream<void> get childRequests => children_.stream;

  final statuses_ = StreamController<void>.broadcast();
  @override
  Stream<void> get statusRequests => statuses_.stream;

  var canAsk = false;
  final asks_ = StreamController<void>.broadcast();
  @override
  Stream<void> get askRequests => asks_.stream;
  @override
  Future<void> notify({
    required String title,
    required String body,
    required String tag,
  }) async => shown.add((title, body, tag));
  final cleared = <String>[];
  @override
  Future<void> clear(String tag) async => cleared.add(tag);
  @override
  Stream<String> get clicks => clicks_.stream;
  final chats_ = StreamController<void>.broadcast();
  String? chat;
  @override
  Stream<void> get chatRequests => chats_.stream;
  @override
  Future<String?> takeChat() async {
    final c = chat;
    chat = null;
    return c;
  }

  final calls_ = StreamController<void>.broadcast();
  String? call;
  @override
  Stream<void> get callRequests => calls_.stream;
  @override
  Future<String?> takeCall() async {
    final c = call;
    call = null;
    return c;
  }

  final hidden_ = StreamController<void>.broadcast();
  @override
  Stream<void> get hidden => hidden_.stream;
  @override
  Future<bool> autoStart() async => auto;
  @override
  Future<void> setAutoStart(bool on) async => auto = on;
}

/// Bildirim paylaşan telefon.
Capabilities withNotifications(
  Capabilities c, [
  CapabilityState s = CapabilityState.available,
]) => Capabilities(
  states: {...c.states, Cap.notificationRead: s},
  sessionActive: c.sessionActive,
  user: c.user,
  permissions: c.permissions,
);

/// Gelen aramaları paylaşan telefon.
Capabilities withCalls(
  Capabilities c, [
  CapabilityState s = CapabilityState.available,
]) => Capabilities(
  states: {...c.states, Cap.callIncoming: s},
  sessionActive: c.sessionActive,
  user: c.user,
  permissions: c.permissions,
);

PhoneNotification note(
  String key, {
  String app = 'Sohbet',
  String title = 'Ayşe',
  String text = 'Akşam görüşelim mi?',
  DateTime? time,
  bool silent = false,
  bool clearable = true,
  List<NotificationAction> actions = const [],
}) => PhoneNotification(
  actions: actions,
  key: key,
  package: 'com.$app',
  app: app,
  title: title,
  text: text,
  time: time ?? DateTime.utc(2026, 12, 22, 10),
  silent: silent,
  clearable: clearable,
);

/// Pano paylaşan ajan; Android ajanı panosunu okutmaz.
Capabilities withClipboard(
  Capabilities c, {
  CapabilityState read = CapabilityState.available,
  CapabilityState write = CapabilityState.available,
  bool image = false,
}) => Capabilities(
  states: {
    ...c.states,
    Cap.clipboardRead: read,
    Cap.clipboardWrite: write,
    if (image) Cap.clipboardImageRead: read,
    if (image) Cap.clipboardImageWrite: write,
  },
  sessionActive: c.sessionActive,
  user: c.user,
  permissions: c.permissions,
);

/// Parolası [password] olan Yönetici Modu.
class FakeElevation implements ElevationKeyApi {
  FakeElevation({this.method = ElevationMethod.password});
  static const password = 'gizli';
  ElevationMethod method;
  final calls = <String>[];
  final ctl = StreamController<ElevationStatus>.broadcast();
  bool active = false;
  bool strict = false;

  /// Bilgisayarda süre sınırı var.
  bool accountRequired = false;
  LimitNotice? notice;

  /// Ayarları kilitleyen cihaz; [accountRequired] ve [parentPassword] ile birlikte verilir.
  String? lockedBy;
  bool permit = false;

  /// Konmuş ebeveyn parolası; hesap adı olmadan da açar.
  String? parentPassword;
  static const account = 'yonetici';

  /// Verilirse `begin` bu hatayı fırlatır.
  Object? beginError;

  /// null: 7.6.0 öncesi bilgisayar.
  bool? key;
  Object? signError;
  Object? keyError;
  @override
  Future<String> nonce() async => 'n1';
  @override
  Future<ElevationStatus> beginSigned(String signature, String task) async {
    calls.add('signed:$signature:$task');
    if (signError case final e?) throw e;
    set(true);
    return now;
  }

  @override
  Future<ElevationStatus> setKey(
    String key, {
    String? password,
    String? account,
  }) async {
    calls.add('key:$key:$account:$password');
    if (keyError case final e?) throw e;
    if (key.isNotEmpty && password != FakeElevation.password) {
      throw const RcRemoteException('permission_denied', 'Parola yanlış', {
        'reason': 'bad_password',
        'remainingAttempts': 4,
      });
    }
    this.key = key.isNotEmpty;
    ctl.add(now);
    return now;
  }

  ElevationStatus get now => ElevationStatus(
    active: active,
    method: method,
    strict: strict,
    accountRequired: accountRequired,
    parentPassword: accountRequired && parentPassword != null,
    notice: accountRequired && !active ? notice : null,
    lockedBy: lockedBy,
    permit: permit,
    key: key,
    idle: active ? const Duration(minutes: 10) : Duration.zero,
    remaining: active ? const Duration(minutes: 10) : Duration.zero,
  );

  void set(bool v) {
    active = v;
    ctl.add(now);
  }

  @override
  Future<ElevationStatus> status() async => now;
  @override
  Future<ElevationStatus> begin({String? password, String? account}) async {
    calls.add(account == null ? 'begin:$password' : 'begin:$account:$password');
    if (beginError case final e?) throw e;
    if (permit && password == null) {
      set(true);
      return now;
    }
    if (accountRequired && account == null && parentPassword != null) {
      if (password == parentPassword) {
        set(true);
        return now;
      }
    } else if (accountRequired && account != FakeElevation.account) {
      throw RcRemoteException('permission_denied', 'Hesap', {
        'reason': account == null ? 'account_required' : 'not_admin',
      });
    }
    if ((method == ElevationMethod.password || accountRequired) &&
        password != FakeElevation.password) {
      throw const RcRemoteException('permission_denied', 'Parola yanlış', {
        'reason': 'bad_password',
        'remainingAttempts': 4,
      });
    }
    set(true);
    return now;
  }

  @override
  Future<ElevationStatus> touch() async {
    calls.add('touch');
    return now;
  }

  @override
  Future<ElevationStatus> end() async {
    calls.add('end');
    set(false);
    return now;
  }

  @override
  Stream<ElevationStatus> get changes => ctl.stream;
}

/// Bilgisayardaki mesaj deposunun sahtesi; iki uç aynı konuşmayı görür.
class FakeChatStore {
  final byClient = <String, List<ChatMessage>>{};
  final events = StreamController<(String, ChatEvent)>.broadcast();
  var _id = 0;

  /// Sayfa boyu.
  int page = 50;

  List<ChatMessage> of(String client) => byClient[client] ??= [];

  ChatMessage add(
    String client,
    String text, {
    required bool fromPc,
    String? key,
    bool notify = true,
  }) {
    final list = of(client);
    final k = key ?? 'anahtar-${_id + 1}';
    final old = list.where((m) => m.key == k && m.fromPc == fromPc).firstOrNull;
    if (old != null) return old;
    final m = ChatMessage(
      id: ++_id,
      key: k,
      fromPc: fromPc,
      text: text,
      at: DateTime.utc(2026, 12, 24, 10, _id % 60),
    );
    list.add(m);
    if (notify) events.add((client, ChatReceived(m)));
    return m;
  }
}

/// Görüşmenin iki ucu için sahte servis. Olayları test yollar.
class FakeSupport implements SupportAdminApi, SupportPcApi {
  FakeSupport({this.elevation});

  /// Verilirse istek Yönetici Modu ister.
  final FakeElevation? elevation;
  final calls = <String>[];
  final events_ = StreamController<SupportEvent>.broadcast();
  Object? error;
  SupportJoined? joined;

  /// İstek hemen kabul edilmiş ve bağlanmış gibi davranılır.
  bool autoActive = false;

  @override
  Stream<SupportEvent> get events => events_.stream;

  Future<void> _log(String s) async => calls.add(s);
  @override
  Future<String> request(Set<SupportMedium> media) async {
    if (elevation?.active == false) throw adminRequired;
    if (error case final e?) throw e;
    calls.add('request ${media.map((m) => m.name).join(',')}');
    if (autoActive) {
      Timer.run(
        () =>
            events_.add(SupportStateChanged('g1', SupportState.active, media)),
      );
    }
    return 'g1';
  }

  /// Verilirse ekleme sorulmadan, bu kadar saniye sonra yapılır.
  int? addIn;
  @override
  Future<int?> add(String id, Set<SupportMedium> media) async {
    if (elevation?.active == false) throw adminRequired;
    if (error case final e?) throw e;
    calls.add('add ${media.map((m) => m.name).join(',')}');
    return addIn;
  }

  @override
  Future<SupportJoined> join(String ticket) async {
    calls.add('join $ticket');
    return joined ??
        (throw const RcRemoteException('unavailable', '', {
          'reason': 'no_call',
        }));
  }

  @override
  Future<void> answer(String id, String sdp) => _log('answer $sdp');
  @override
  Future<void> offer(String id, String sdp) => _log('offer $sdp');
  @override
  Future<void> connected(String id) => _log('connected');
  @override
  Future<void> close(String id, SupportMedium m, {bool failed = false}) =>
      _log('close ${m.name}${failed ? ' failed' : ''}');
  @override
  Future<void> end(String id, {SupportEnd? reason}) =>
      _log(reason == null ? 'end' : 'end ${reason.wire}');
  @override
  Future<void> left(String id) => _log('left');
}

/// Görüşme ucunun sahtesi; [open] bu ucun açık ortamlarıdır.
class FakeSupportPeer implements SupportPeer {
  FakeSupportPeer([this.log]);

  /// Kapanışın servis çağrılarına göre sırası için.
  final List<String>? log;
  final open = <SupportMedium>{};

  /// Şimdiye dek açılmış olanlar.
  final opened = <SupportMedium>{};
  var closed = false;

  /// Açılamayacak ortamlar.
  final broken = <SupportMedium>{};

  /// Verilirse ortamın açılması bunu bekler.
  Completer<void>? gate;
  String? accepted;
  final state_ = StreamController<PeerState>.broadcast();
  final failures_ = StreamController<SupportMedium>.broadcast();
  final videos_ = ValueNotifier(0);
  var allowed = <SupportMedium>{};
  var cams = <SupportCamera>[
    (id: 'c1', name: 'Dahili'),
    (id: 'c2', name: 'USB'),
  ];
  @override
  String? camera;
  var flips = 0;
  Object? cameraError;

  Future<void> _open(Set<SupportMedium> mine) async {
    for (final m in mine.intersection(allowed)) {
      await gate?.future;
      if (!allowed.contains(m)) continue;
      if (broken.contains(m)) {
        allowed.remove(m);
        failures_.add(m);
        continue;
      }
      open.add(m);
      opened.add(m);
    }
    videos_.value++;
  }

  @override
  Future<String?> offer(Set<SupportMedium> media, {String? camera}) async {
    allowed = {...media};
    this.camera = camera ?? cams.firstOrNull?.id;
    await _open({SupportMedium.pcMic, SupportMedium.pcCam});
    return allowed.isEmpty ? null : 'teklif';
  }

  @override
  Future<void> accept(String sdp) async => accepted = sdp;
  @override
  Future<String> answer(String sdp, Set<SupportMedium> media) async {
    allowed = {...media};
    await _open({SupportMedium.adminMic, SupportMedium.adminCam});
    return 'cevap';
  }

  @override
  Future<void> keepOnly(Set<SupportMedium> media) async {
    allowed = allowed.intersection(media);
    open.removeWhere((m) => !allowed.contains(m));
    videos_.value++;
  }

  @override
  Stream<PeerState> get state => state_.stream;
  @override
  Stream<SupportMedium> get failures => failures_.stream;
  @override
  Listenable get videos => videos_;
  @override
  Widget? video(SupportMedium m) => allowed.contains(m) && m.video
      ? ColoredBox(key: ValueKey('video-${m.name}'), color: Colors.teal)
      : null;
  @override
  Future<List<SupportCamera>> cameras() async => cams;
  @override
  Future<void> useCamera(String id) async {
    if (cameraError case final e?) throw e;
    camera = id;
  }

  @override
  Future<void> flipCamera() async => flips++;
  @override
  Future<void> close() async {
    await gate?.future;
    open.clear();
    closed = true;
    log?.add('peer closed');
  }
}

class FakeSupportHost implements SupportHost {
  /// Bildirim kalkarken bakılır; ortamların kapanmış olduğunu denetlemek için.
  void Function()? onStop;
  var result = SupportPermit.granted;
  final calls = <String>[];
  final ends = StreamController<void>.broadcast();
  @override
  Future<SupportPermit> permit({
    required bool mic,
    required bool camera,
  }) async => mic || camera ? result : SupportPermit.granted;
  @override
  Future<void> start({
    required String name,
    required bool mic,
    required bool camera,
    required bool video,
  }) async => calls.add(
    [
      'start $name',
      if (mic) 'mic',
      if (camera) 'cam',
      if (video) 'video',
    ].join(' '),
  );
  @override
  Future<void> stop() async {
    onStop?.call();
    calls.add('stop');
  }

  @override
  Stream<void> get endRequests => ends.stream;
}

class FakeMessages implements MessageApi {
  FakeMessages(this.store, this.client, {this.isPc = false});
  final FakeChatStore store;
  final String client;
  @override
  final bool isPc;
  final calls = <String>[];

  /// Verilirse `list` bu hatayı fırlatır.
  Object? listError;

  /// `send`'in sıradaki hataları; [lostReply] ise mesaj yine de kaydedilir.
  final sendErrors = <Object>[];
  bool lostReply = false;

  int get _unread =>
      store.of(client).where((m) => m.fromPc != isPc && !m.read).length;

  @override
  Stream<ChatEvent> get events =>
      store.events.stream.where((e) => e.$1 == client).map((e) => e.$2);

  @override
  Future<ChatMessage> send(String key, String text) async {
    calls.add('send:$text');
    if (sendErrors.isNotEmpty) {
      final e = sendErrors.removeAt(0);
      if (lostReply) store.add(client, text, fromPc: isPc, key: key);
      throw e;
    }
    return store.add(client, text, fromPc: isPc, key: key);
  }

  @override
  Future<ChatPage> list({int? before}) async {
    calls.add('list:${before ?? ''}');
    if (listError case final e?) throw e;
    final all = [
      for (final m in store.of(client))
        if (before == null || m.id < before) m,
    ];
    final from = all.length > store.page ? all.length - store.page : 0;
    return ChatPage(all.sublist(from), more: from > 0, unread: _unread);
  }

  @override
  Future<int> read(int upTo) async {
    calls.add('read:$upTo');
    final list = store.of(client);
    for (final (i, m) in list.indexed) {
      if (m.id <= upTo && m.fromPc != isPc) list[i] = m.asRead();
    }
    store.events.add((client, ChatRead(byPc: isPc, upTo: upTo)));
    return _unread;
  }
}

/// [elevation] kapalıyken `admin_required` dönen günlük.
/// Bilgisayarın ayar kilidi; aynı nesne iki kanalın yerini de tutar.
class FakeLock implements RemoteLockApi, LocalLockApi {
  DeviceLock now = const DeviceLock(
    functions: {},
    known: {
      LockFunction.screen,
      LockFunction.files,
      LockFunction.messages,
      LockFunction.camera,
      LockFunction.audio,
      LockFunction.power,
      LockFunction.app,
    },
    accounts: [
      LockAccount(sid: 's1', name: 'cocuk'),
      LockAccount(sid: 's2', name: 'misafir'),
    ],
  );
  String? parentPassword;
  Object? error;

  /// Ayarlarla birlikte kilitlenenler; null: eski sürüm.
  Set<LockFunction>? functions = {};
  Set<LockFunction> get _all => switch (functions) {
    null => const {},
    final f when f.contains(LockFunction.app) => LockFunction.values.toSet(),
    final f => f,
  };
  final calls = <String>[];
  final ctl = StreamController<void>.broadcast();

  /// Karşı tarafta değişti.
  void push(DeviceLock l) {
    now = l;
    ctl.add(null);
  }

  DeviceLock on(
    LockPhase s, {
    Set<String>? sids,
    bool mine = true,
    bool gone = false,
    String manager = 'Telefonum',
  }) => DeviceLock(
    state: s,
    functions: functions,
    known: LockFunction.values.toSet(),
    closed: s == LockPhase.on ? _all : const {},
    mine: mine,
    manager: s == LockPhase.off ? '' : manager,
    managerGone: gone,
    effective: s == LockPhase.on,
    parentPassword: parentPassword != null,
    accounts: [
      for (final a in now.accounts)
        LockAccount(
          sid: a.sid,
          name: a.name,
          own: a.own,
          admin: a.admin,
          locked: s != LockPhase.off && (sids ?? {'s1'}).contains(a.sid),
        ),
    ],
  );

  /// Kilitlenen telefonun durumu.
  DeviceLock phone(
    LockPhase s, {
    bool mine = true,
    bool recovery = false,
    Duration permit = Duration.zero,
  }) => DeviceLock(
    state: s,
    functions: functions,
    known: LockFunction.values.toSet(),
    closed: s == LockPhase.on && permit == Duration.zero ? _all : const {},
    phone: true,
    mine: mine,
    manager: s == LockPhase.off ? '' : 'Telefonum',
    effective: s == LockPhase.on,
    recovery: recovery,
    permit: permit,
    managers: [
      if (mine && s == LockPhase.on)
        const LockDevice(id: 'ben', name: 'Telefonum', self: true),
    ],
  );

  /// Kilitli durumu izin, kod ve yönetenlerle kurar.
  DeviceLock managed({
    bool asking = false,
    bool effective = true,
    Duration permit = Duration.zero,
    bool recovery = false,
    List<LockDevice>? managers,
  }) => DeviceLock(
    state: LockPhase.on,
    functions: functions,
    known: LockFunction.values.toSet(),
    closed: effective && permit == Duration.zero ? _all : const {},
    mine: true,
    manager: 'Telefonum',
    effective: effective,
    asking: asking,
    permit: permit,
    recovery: recovery,
    managers:
        managers ??
        const [LockDevice(id: 'ben', name: 'Telefonum', self: true)],
    devices: const [LockDevice(id: 'tablet', name: 'Tablet')],
    accounts: on(LockPhase.on).accounts,
  );

  @override
  Future<DeviceLock> permit(bool allow) => _do(
    'permit:$allow',
    () => managed(permit: allow ? const Duration(minutes: 10) : Duration.zero),
  );
  @override
  Future<(DeviceLock, String)> code() async =>
      (await _do('code', () => managed(recovery: true)), '482177301956');
  @override
  Future<DeviceLock> manager(String id, bool on) => _do(
    'manager:$id:$on',
    () => managed(
      managers: [
        const LockDevice(id: 'ben', name: 'Telefonum', self: true),
        if (on) LockDevice(id: id, name: 'Tablet'),
      ],
    ),
  );
  @override
  Future<DeviceLock> ask() => _do('ask', () => managed(asking: true));
  @override
  Future<DeviceLock> recover(String code) {
    if (code.replaceAll(' ', '') != '482177301956') {
      calls.add('recover:$code');
      throw const RcRemoteException('permission_denied', 'Kod yanlış', {
        'reason': 'bad_password',
        'remainingAttempts': 4,
      });
    }
    return _do('recover', () => on(LockPhase.off));
  }

  Future<DeviceLock> _do(String call, DeviceLock Function() next) async {
    calls.add(call);
    if (error case final e?) throw e;
    now = next();
    return now;
  }

  @override
  Future<DeviceLock> get() async => now;
  @override
  Stream<void> get changes => ctl.stream;
  @override
  Future<DeviceLock> set(
    Set<String> sids, {
    Set<LockFunction>? functions,
  }) => _do(
    'set:${(sids.toList()..sort()).join(',')}'
    '${[for (final f in functions ?? const <LockFunction>{}) '+${f.name}'].join()}',
    () {
      this.functions = functions ?? this.functions;
      return on(
        now.state == LockPhase.on ? LockPhase.on : LockPhase.pending,
        sids: sids,
      );
    },
  );
  @override
  Future<DeviceLock> cancel() => _do('cancel', () => on(LockPhase.off));
  @override
  Future<DeviceLock> remove() => _do('remove', () => on(LockPhase.off));
  @override
  Future<DeviceLock> answer(bool approve, {String? password}) {
    if (approve && password != parentPassword) {
      calls.add('answer:$password');
      throw const RcRemoteException('permission_denied', 'Parola yanlış', {
        'reason': 'bad_password',
        'remainingAttempts': 4,
      });
    }
    return _do(
      'answer:$approve',
      () => on(
        approve ? LockPhase.on : LockPhase.off,
        sids: now.lockedSids,
        mine: false,
      ),
    );
  }

  @override
  Future<void> setParentPassword(
    String password, {
    required String account,
    required String windowsPassword,
  }) async {
    calls.add('parent:$account:$windowsPassword');
    parentPassword = password;
  }
}

class FakeAudit implements AuditApi {
  FakeAudit(this.elevation);
  final FakeElevation elevation;
  List<AuditEntry> rows = [];
  AuditReport report = const AuditReport(ok: true, checked: 0);
  final calls = <String>[];
  final known = <AuditMark?>[];
  static const pageSize = 3;

  @override
  Future<AuditPage> list(AuditFilter f, {int? before}) async {
    if (!elevation.active) throw adminRequired;
    calls.add('list:${f.clientId}:${f.result?.name}:$before');
    final all = [
      for (final r in rows)
        if ((before == null || r.id < before) &&
            (f.result == null || r.result == f.result) &&
            (f.clientId == null || r.clientId == f.clientId))
          r,
    ];
    return AuditPage(
      all.take(pageSize).toList(),
      more: all.length > pageSize,
      clients: before != null
          ? const {}
          : {for (final r in rows) r.clientId: r.clientName},
    );
  }

  @override
  Future<AuditReport> verify({AuditMark? known}) async {
    if (!elevation.active) throw adminRequired;
    this.known.add(known);
    return report;
  }
}

/// [elevation] kapalıyken `admin_required` dönen uzaktan yönetim; değişiklikleri olay yollar.
class FakeDeviceAdmin implements DeviceAdmin {
  FakeDeviceAdmin(this.elevation);
  final FakeElevation elevation;
  final events_ = StreamController<RcEvent>.broadcast();
  final calls = <String>[];
  AgentSettings settings_ = const AgentSettings(
    elevationMethod: ElevationMethod.password,
    allowClipboard: true,
    allowBluetooth: true,
    elevationIdleMinutes: 10,
    strictMode: false,
  );
  List<PairedClient> clients = [];
  Automations automations_ = const Automations();

  void _need(String call) {
    if (!elevation.active) throw adminRequired;
    calls.add(call);
  }

  @override
  Stream<RcEvent> get events => events_.stream;
  @override
  Future<AgentSettings> settings() async => settings_;
  @override
  Future<AgentSettings> change({
    bool? allowClipboard,
    bool? allowBluetooth,
    int? elevationIdleMinutes,
  }) async {
    _need('change $allowClipboard $allowBluetooth $elevationIdleMinutes');
    return settings_ = AgentSettings(
      elevationMethod: settings_.elevationMethod,
      allowClipboard: allowClipboard ?? settings_.allowClipboard,
      allowBluetooth: allowBluetooth ?? settings_.allowBluetooth,
      elevationIdleMinutes:
          elevationIdleMinutes ?? settings_.elevationIdleMinutes,
      strictMode: settings_.strictMode,
    );
  }

  @override
  Future<List<PairedClient>> listDevices() async {
    _need('list');
    return clients;
  }

  @override
  Future<void> revoke(String clientId) async {
    _need('revoke $clientId');
    clients = [
      for (final c in clients)
        if (c.clientId != clientId) c,
    ];
  }

  @override
  Future<Automations> automations() async {
    _need('automations');
    return automations_;
  }

  @override
  Future<Automations> saveAutomation(AutomationRule rule) async {
    _need('save ${rule.id}');
    return automations_;
  }

  @override
  Future<Automations> removeAutomation(String id) async {
    _need('remove $id');
    return automations_ = Automations(
      rules: [
        for (final r in automations_.rules)
          if (r.id != id) r,
      ],
    );
  }

  @override
  Future<List<AutomationEntry>> automationHistory() async => const [];
  @override
  Future<void> cancelShutdown() async => _need('cancelShutdown');
}

const adminRequired = RcRemoteException(
  'permission_denied',
  'Yönetici Modu gerekli',
  {'reason': 'admin_required'},
);

/// Süre sayacının sahtesi: iki hesap, sınırı sahibinden başkası açar.
class FakeApprover implements QuickApprover {
  bool ready = true;
  final keys = <String>{};
  final signed = <String>[];

  /// null: vazgeçildi.
  String? signature = 'imza';
  @override
  Future<bool> available() async => ready;
  bool hasFinger = true;
  bool hasPin = true;
  final only = <String>{};
  final titles = <String>[];
  Completer<void>? gate;
  @override
  Future<bool> fingerprint() async => hasFinger;
  @override
  Future<bool> pin() async => hasPin;
  @override
  Future<bool> has(String deviceId) async => keys.contains(deviceId);
  @override
  Future<String> create(String deviceId, {bool onlyFingerprint = false}) async {
    keys.add(deviceId);
    onlyFingerprint ? only.add(deviceId) : only.remove(deviceId);
    return 'QUJD';
  }

  @override
  Future<void> delete(String deviceId) async => keys.remove(deviceId);
  @override
  Future<String?> sign(
    String deviceId,
    String text, {
    required String title,
    required String cancel,
    String? subtitle,
  }) async {
    signed.add(text);
    titles.add('$title/$subtitle/$cancel');
    await gate?.future;
    return signature;
  }
}

class FakeBalance with ApprovalHooks implements BalanceApi {
  FakeBalance({this.elevation});
  final FakeElevation? elevation;
  final calls = <String>[];
  final changes_ = StreamController<void>.broadcast();
  Object? error;
  List<BalanceAccount> accounts = const [
    BalanceAccount(
      sid: 's-cocuk',
      name: r'EV\cocuk',
      current: true,
      day: '2026-01-05',
      used: Duration(minutes: 80),
    ),
    BalanceAccount(
      sid: 's-yonetici',
      name: r'EV\yonetici',
      admin: true,
      day: '2026-01-05',
      used: Duration(minutes: 5),
    ),
  ];

  bool sites = false;

  /// Kapatma şifresi; null: 1.9 öncesi motor.
  bool? lock;
  @override
  Future<BalanceList> shutdownLock(
    bool on, {
    String? account,
    required String password,
  }) => _do('shutdownLock:$on:$account', () {
    if (password != FakeElevation.password) throw badPassword;
    lock = on;
  });

  /// null: 7.5.1 öncesi bilgisayar.
  List<SharedTime>? links;
  @override
  Future<BalancePc> linkInfo() async => const BalancePc({'id': 'x'});
  @override
  Future<BalanceList> link(
    String sid, {
    required String id,
    required String key,
    required BalancePc peer,
  }) => _do('link:$sid', () {
    links = [
      ...?links,
      SharedTime(id: id, sid: sid, peerName: '${peer.json['name']}'),
    ];
  });
  @override
  Future<BalanceList> unlink(String id) =>
      _do('unlink:$id', () => links?.removeWhere((x) => x.id == id));

  /// null: motor çalışıyor.
  BalanceEngine? engine;

  /// null: 5.6.1 öncesi bilgisayar.
  BalanceParent? parent;

  /// null: 5.6.3 öncesi bilgisayar.
  List<BalanceHoliday>? freeDays;
  List<BalanceDoor>? doors;

  /// 60: 1.1 öncesi motor.
  int giveMax = 60;

  /// null: motor 1.8'den eski.
  int? hoursMax;

  /// null: 5.6.7 öncesi bilgisayar.
  bool? key;
  @override
  Future<String> quickNonce() async => 'n1';
  @override
  Future<BalanceList> quickKey(String value) => hookedKey(
    value,
    () => _do('quickKey:$value', () => key = value.isNotEmpty),
  );
  Object? quickError;
  @override
  Future<BalanceList> quick(
    BalanceQuick q, {
    String? signature,
    String? account,
    String? password,
  }) async {
    calls.add(
      'quick:${q.op}:${q.sid}:${q.minutes}:$signature:$account:$password',
    );
    if (quickError case final e? when signature != null) throw e;
    if (signature == null && password != FakeElevation.password) {
      throw badPassword;
    }
    if (q.op != 'give') set(q.sid, paused: q.op == 'pause');
    return hookedQuick(password, account, () async => _list);
  }

  @override
  Future<BalanceList> gate(String sid, BalanceGateMode mode) => _do(
    'gate:$sid:${mode.name}',
    () => set(
      sid,
      gate: BalanceGate(mode: mode, apps: _gated(sid), requests: const []),
    ),
  );
  @override
  Future<BalanceList> appAnswer(
    String sid,
    int request, {
    required bool allow,
  }) => _do(
    'appAnswer:$sid:$request:$allow',
    () => set(sid, gate: const BalanceGate(requests: [])),
  );
  List<({BalanceApp app, BalanceAppRule rule})> _gated(String sid) => [
    ...accounts.firstWhere((a) => a.sid == sid).gate!.apps,
  ];
  @override
  Future<BalanceList> gateApp(String sid, String app, BalanceAppRule? rule) =>
      _do(
        'gateApp:$sid:$app:${rule?.name}',
        () => set(
          sid,
          gate: BalanceGate(
            mode: accounts.firstWhere((a) => a.sid == sid).gate!.mode,
            requests: const [],
            apps: [
              for (final x in _gated(sid))
                if (x.app.id != app) x,
              if (rule != null)
                (app: BalanceApp(id: app, name: 'Ad $app'), rule: rule),
            ],
          ),
        ),
      );

  /// Motor hesabı sınırlarıyla kişiye geçirebiliyor (1.3).
  bool canAdopt = true;
  BalanceList get _list => BalanceList(
    accounts,
    parent: parent,
    holidays: freeDays,
    doors: doors,
    quickKey: key,
    categorized: categorized,
    hasWeek: weeks != null,
    canAdopt: canAdopt,
    giveMax: giveMax,
    hoursMax: hoursMax,
    engine: engine,
    links: links,
    sites: sites,
    shutdownLock: lock,
  );
  @override
  Future<BalanceList> taskSave(String sid, BalanceTask task) => _do(
    'taskSave:$sid:${task.id}:${task.name}:${task.minutes}:${task.daily}:${task.app}',
    () => set(sid, tasks: [task]),
  );
  @override
  Future<BalanceList> taskRemove(String sid, int id) =>
      _do('taskRemove:$sid:$id', () => set(sid, tasks: []));
  @override
  Future<BalanceList> taskDone(int id) => _do('taskDone:$id', () {});
  @override
  Future<BalanceList> taskAnswer(String sid, int id, {required bool allow}) =>
      _do('taskAnswer:$sid:$id:$allow', () => set(sid, tasks: []));
  @override
  Future<BalanceList> breaks(String sid, BalanceBreaks value) => _do(
    'breaks:$sid:${value.toJson().values.join(',')}',
    () => set(sid, breaks: value),
  );
  List<BalanceWeek>? weeks;
  @override
  Future<BalanceWeek> week(String sid, int back) async {
    calls.add('week:$sid:$back');
    return weeks![back];
  }

  @override
  Future<BalanceList> homework(String sid, List<BalanceWindow> windows) => _do(
    'homework:$sid:${[for (final w in windows) '${w.days.join()} ${w.from}-${w.to}'].join(',')}',
    () => set(sid, homework: BalanceHomework(windows: windows)),
  );
  @override
  Future<BalanceList> homeworkSkip(String sid, bool on) =>
      _do('homeworkSkip:$sid:$on', () {});
  List<BalanceApp>? categorized;
  @override
  Future<BalanceList> category(
    String app,
    BalanceCategory? category, {
    bool auto = false,
  }) => _do(
    'category:$app:${category?.name}:$auto',
    () => categorized = [
      for (final x in categorized!)
        if (x.id != app) x,
      if (!auto) BalanceApp(id: app, name: 'Ad $app', category: category),
    ],
  );
  @override
  Future<BalanceList> holidays(List<BalanceHoliday> list) => _do(
    'holidays:${[for (final h in list) h.toJson().values.join('/')].join(',')}',
    () => freeDays = list,
  );

  void set(
    String sid, {
    bool? shared,
    List<BalanceRule>? rules,
    bool behind = false,
    Duration? used,
    List<BalanceApp>? apps,
    BalanceRule? Function()? hours,
    List<BalanceApp>? exempt,
    BalanceNow? now,
    BalanceChild? child,
    String? profile,
    BalanceGate? gate,
    BalanceHomework? homework,
    BalanceBreaks? breaks,
    List<BalanceTask>? tasks,
    bool? paused,
    bool? current,
  }) {
    accounts = [
      for (final a in accounts)
        a.sid != sid
            ? a
            : BalanceAccount(
                sid: a.sid,
                name: a.name,
                admin: a.admin,
                current: current ?? a.current,
                day: a.day,
                used: used ?? a.used,
                rules: rules ?? a.rules,
                clockBehind: behind,
                apps: apps ?? a.apps,
                hours: hours == null ? a.hours : hours(),
                exempt: exempt ?? a.exempt,
                now: now ?? a.now,
                shared: shared ?? a.shared,
                child: child ?? a.child,
                kid: a.kid,
                age: a.age,
                profile: profile ?? a.profile,
                private: a.private,
                paused: paused ?? a.paused,
                gate: gate ?? a.gate,
                homework: homework ?? a.homework,
                breaks: breaks ?? a.breaks,
                tasks: tasks ?? a.tasks,
                limited: a.private && a.limited,
              ),
    ];
    changes_.add(null);
  }

  Future<BalanceList> _do(String call, void Function() f) async {
    calls.add(call);
    if (error case final e?) throw e;
    if (elevation?.active == false) {
      throw const RcRemoteException('permission_denied', 'Yönetici Modu', {
        'reason': 'admin_required',
      });
    }
    f();
    return _list;
  }

  @override
  Future<BalanceList> get() async {
    if (error case final e?) throw e;
    return _list;
  }

  /// `balance.apps`: sırayla verilen yanıtlar, sonuncusu kalır.
  List<BalanceAppList> listed = const [BalanceAppList([], ready: true)];
  @override
  Future<BalanceAppList> apps() async {
    final now = listed.first;
    if (listed.length > 1) listed = listed.sublist(1);
    return now;
  }

  BalanceAccount _of(String sid) => accounts.firstWhere((a) => a.sid == sid);

  @override
  Future<BalanceList> save(
    String sid, {
    String? app,
    required int minutes,
    required BalanceAction action,
    List<int>? offDays,
    List<int>? dayMinutes,
  }) => _do(
    'save:$sid:${app == null ? '' : '$app:'}$minutes:${action.name}'
    '${offDays == null || offDays.isEmpty ? '' : ':${offDays.join()}'}'
    '${dayMinutes == null || dayMinutes.every((m) => m == 0) ? '' : ':${dayMinutes.join(',')}'}',
    () {
      final a = _of(sid);
      final used = app == null
          ? a.used
          : a.apps?.where((x) => x.id == app).firstOrNull?.used ??
                Duration.zero;
      final left = Duration(minutes: minutes) - used;
      final old = a.rules.where((r) => r.app?.id == app).firstOrNull;
      final rule = BalanceRule(
        id: old?.id ?? a.rules.length + 1,
        minutes: minutes,
        action: action,
        over: left <= Duration.zero,
        remaining: left.isNegative ? Duration.zero : left,
        offDays: offDays ?? const [],
        dayMinutes: dayMinutes ?? const [],
        app: app == null
            ? null
            : BalanceApp(
                id: app,
                name:
                    [
                      ...?a.apps,
                      for (final l in listed)
                        for (final x in l.apps)
                          BalanceApp(id: x.id, name: x.name),
                    ].where((x) => x.id == app).firstOrNull?.name ??
                    app,
              ),
      );
      set(
        sid,
        rules: [
          for (final r in a.rules)
            if (r.app?.id != app) r,
          rule,
        ],
      );
    },
  );
  @override
  Future<BalanceList> remove(String sid, int id) => _do(
    'remove:$sid:$id',
    () => set(
      sid,
      hours: () => _of(sid).hours?.id == id ? null : _of(sid).hours,
      rules: [
        for (final r in _of(sid).rules)
          if (r.id != id) r,
      ],
    ),
  );
  @override
  Future<BalanceList> hours(
    String sid,
    List<BalanceWindow> windows,
    BalanceAction action, {
    List<int>? closed,
  }) => _do(
    'hours:$sid:${[for (final w in windows) '${w.days.join()} ${w.from}-${w.to}'].join(',')}:${action.name}${closed == null ? '' : ':${closed.join()}'}',
    () => set(
      sid,
      hours: () => BalanceRule(
        id: 50,
        minutes: 0,
        action: action,
        windows: windows,
        closed: closed ?? const [],
        until: DateTime(2026, 1, 5, 21),
      ),
    ),
  );
  @override
  Future<BalanceList> exempt(String sid, String app, bool on) => _do(
    'exempt:$sid:$app:$on',
    () => set(
      sid,
      exempt: [
        for (final x in _of(sid).exempt)
          if (x.id != app) x,
        if (on) BalanceApp(id: app, name: app),
      ],
    ),
  );
  @override
  Future<BalanceList> skip(String sid, int id, bool on) =>
      _do('skip:$sid:$id:$on', () {
        set(
          sid,
          rules: [
            for (final r in _of(sid).rules)
              r.id != id
                  ? r
                  : BalanceRule(
                      id: r.id,
                      minutes: r.minutes,
                      action: r.action,
                      skipped: on,
                      over: r.over,
                      remaining: r.remaining,
                      app: r.app,
                    ),
          ],
        );
      });

  /// Ek süre isteği; [minutes] null: istenir, 0: reddedilir.
  void request(String sid, int id, int? minutes) => set(
    sid,
    rules: [
      for (final r in _of(sid).rules)
        r.id != id
            ? r
            : BalanceRule(
                id: r.id,
                minutes: r.minutes,
                action: r.action,
                over: r.over && (minutes ?? 0) == 0,
                remaining: r.remaining + Duration(minutes: minutes ?? 0),
                extra: Duration(minutes: minutes ?? 0),
                app: r.app,
                request: BalanceRequest(
                  id: 9,
                  state: switch (minutes) {
                    null => BalanceRequestState.pending,
                    0 => BalanceRequestState.denied,
                    _ => BalanceRequestState.granted,
                  },
                ),
              ),
    ],
  );

  /// Dolu ise [ask] bu hatayı verir.
  Object? askError;

  @override
  Future<BalanceList> ask(int id) async {
    // Yönetici Modu istemez.
    if (askError case final e?) throw e;
    calls.add('ask:$id');
    request(accounts.firstWhere((a) => a.current).sid, id, null);
    return _list;
  }

  @override
  Future<BalanceList> answer(
    String sid,
    int id, {
    required int request,
    required int minutes,
  }) => _do(
    'answer:$sid:$id:$request:$minutes',
    () => this.request(sid, id, minutes),
  );
  @override
  Future<BalanceList> align(String sid) => _do('align:$sid', () => set(sid));
  @override
  Future<BalanceList> share(
    String sid,
    bool on, {
    String? account,
    String? password,
  }) => _do('share:$sid:$on:$account:$password', () {
    if (on && password != FakeElevation.password) throw badPassword;
    set(sid, shared: on);
  });
  @override
  Future<BalanceList> childOnly(String sid, bool on) => _do(
    'childOnly:$sid:$on',
    () => set(sid, child: on ? BalanceChild.off : BalanceChild.always),
  );
  @override
  Future<BalanceList> kid(String? sid, String name, String age) => _do(
    'kid:$sid:$name:$age',
    () => accounts = [
      for (final a in accounts)
        if (a.sid != sid) a,
      BalanceAccount(
        sid: sid ?? 'child:${accounts.length}',
        name: name,
        kid: true,
        age: age,
        day: '2026-01-05',
        apps: const [],
        now: const BalanceNow(reason: BalanceReason.none),
      ),
    ],
  );
  @override
  Future<BalanceList> removeKid(String sid) => _do(
    'removeKid:$sid',
    () => accounts = [
      for (final a in accounts)
        if (a.sid != sid) a,
    ],
  );
  @override
  Future<BalanceList> profile(String sid, String kid) =>
      _do('profile:$sid:$kid', () => set(sid, profile: kid));
  @override
  Future<BalanceList> adopt(
    String sid, {
    String? kid,
    String name = '',
    String age = '',
  }) => _do('adopt:$sid:${kid ?? '$name:$age'}', () {
    final from = _of(sid);
    final to = kid ?? 'child:${accounts.length}';
    if (kid == null) {
      accounts = [
        ...accounts,
        BalanceAccount(
          sid: to,
          name: name,
          kid: true,
          age: age,
          day: from.day,
          apps: const [],
          now: from.now,
        ),
      ];
    }
    set(
      to,
      used: _of(to).used + from.used,
      rules: [
        for (final r in from.rules)
          BalanceRule(
            id: r.id,
            app: r.app,
            minutes: r.minutes,
            action: BalanceAction.dim,
          ),
        ..._of(to).rules,
      ],
      hours: () => from.hours,
    );
    set(sid, profile: to, rules: [], hours: () => null, used: Duration.zero);
  });
  @override
  Future<BalanceList> child(String sid, bool on, {String? kid}) async {
    if (!on) {
      return _do('child:$sid:false', () => set(sid, child: BalanceChild.off));
    }
    // Açmak Yönetici Modu istemez.
    calls.add('child:$sid:true${kid == null ? '' : ':$kid'}');
    if (error case final e?) throw e;
    set(sid, child: BalanceChild.on, profile: kid);
    return _list;
  }

  static const badPassword = RcRemoteException(
    'permission_denied',
    'Parola yanlış',
    {'reason': 'bad_password', 'remainingAttempts': 4},
  );

  /// Yönetici Modu istemez.
  @override
  Future<BalanceList> password({
    String? password,
    String? current,
    String? account,
    String? windowsPassword,
    bool? resetRemote,
  }) async {
    calls.add(
      'password:$password:$current:$account:$windowsPassword:$resetRemote',
    );
    if (error case final e?) throw e;
    if ((current ?? windowsPassword) != FakeElevation.password) {
      throw badPassword;
    }
    parent = BalanceParent(
      set: password == null ? parent!.set : password.isNotEmpty,
      account: account ?? parent!.account,
      resetRemote: resetRemote ?? parent!.resetRemote,
    );
    changes_.add(null);
    return _list;
  }

  @override
  Stream<void> get changes => changes_.stream;
}

/// Güvenlik ağı olan cihaz: durumu ve kural listesini söyler.
class FakeNetguard implements NetguardApi {
  final changes_ = StreamController<void>.broadcast();
  final calls = <(String, Map<String, Object?>)>[];
  String state = 'ready';
  bool unlocked = false, manager = true, key = false;
  List<String> features = ['sites', 'log'];
  List<Object?> log = [];
  Map<String, Object?> list = {'seq': 1, 'mode': 'list', 'sites': <Object?>[]};
  Object? fail;

  @override
  Stream<void> get changes => changes_.stream;

  Map<String, Object?> get _status => {
    'state': state,
    'unlocked': unlocked,
    'auth': {'parentPassword': true, 'key': key},
    if (state == 'ready')
      'status': {
        'engine': '0.3.0',
        'platform': 'windows',
        'features': features,
        'hasManager': true,
        'health': {'active': true},
        if (manager) 'role': 'manager',
      },
  };

  @override
  Future<Map<String, Object?>> call(
    String method, [
    Map<String, Object?> params = const {},
  ]) async {
    calls.add((method, params));
    if (fail case final e?) throw e;
    switch (method) {
      case 'netguard.nonce':
        return {'nonce': 'n1'};
      case 'netguard.unlock':
        unlocked = true;
      case 'netguard.rules.put':
        list = (params['list']! as Map).cast();
        return {
          'list': list,
          'health': {'active': true},
        };
      case 'netguard.rules.get':
        return {
          'list': list,
          'health': {'active': true},
        };
      case 'netguard.log.get':
        return {'entries': log};
      case 'netguard.managers.get':
        return {
          'managers': <Object?>[],
          'paired': [
            {'id': 'tel', 'name': 'Telefonum'},
          ],
        };
    }
    return _status;
  }
}

class FakePhoneTime implements PhoneLimitApi {
  PhoneLimit now = const PhoneLimit(
    allowed: true,
    days: [60, 60, 60, 60, 60, 120, 120],
    from: 8 * 60,
    to: 21 * 60,
    windows: [
      BalanceWindow(days: [1, 2, 3, 4, 5, 6, 7], from: '08:00', to: '21:00'),
    ],
    apps: {'okul'},
    today: 60,
    used: Duration(minutes: 35),
    left: Duration(minutes: 25),
  );
  final calls = <String>[];

  @override
  Future<PhoneLimit> get() async => now;
  @override
  Future<PhoneLimit> set(PhoneLimit rule) async {
    calls.add('set ${rule.toJson()}');
    return now;
  }

  @override
  Future<PhoneLimit> give(int minutes) async {
    calls.add('give $minutes');
    return now;
  }

  @override
  Future<PhoneLimit> free(bool on) async {
    calls.add('free $on');
    return now;
  }

  @override
  Future<List<ChildModeApp>> apps() async => const [
    (package: 'okul', label: 'Okul'),
  ];
}

class FakeAgentSession implements AgentSession {
  @override
  FakeLock lockApi = FakeLock();
  @override
  FakeNetguard netguard = FakeNetguard();
  @override
  late FakeBalance balance = FakeBalance(elevation: elevation);
  @override
  FakePhoneTime phoneTime = FakePhoneTime();
  @override
  final FakeElevation elevation = FakeElevation();
  @override
  late final FakeAudit audit = FakeAudit(elevation);
  @override
  late final FakeDeviceAdmin admin = FakeDeviceAdmin(elevation);
  @override
  FakeMessages messages = FakeMessages(FakeChatStore(), 'client-1');
  @override
  late FakeSupport support = FakeSupport(elevation: elevation);

  FakeAgentSession({
    Capabilities? capabilities,
    SystemInfo? sys,
    this.audioState = const AudioState(35, false),
    this.pending,
    this.procs = const [],
    this.info = sampleInfo,
  }) : currentCaps = capabilities ?? caps(),
       sys = sys ?? sampleSys();

  @override
  final DeviceInfo info;

  // Android
  var streams = const [
    StreamVolume(AudioStream.media, 60),
    StreamVolume(AudioStream.ring, 80),
    StreamVolume(AudioStream.notification, 80),
    StreamVolume(AudioStream.alarm, 100),
    StreamVolume(AudioStream.call, 40),
  ];
  var ringer = RingerMode.normal;

  /// Verilirse yalnız `setRingerMode` bu hatayı fırlatır.
  Object? ringerError;

  var ringing = false;
  @override
  Future<bool> ring({bool? on}) async {
    if (on != null) {
      await _act('ring:$on');
      ringing = on;
    }
    return ringing;
  }

  @override
  Future<void> globalAction(GlobalAction a) => _act('global:${a.name}');
  @override
  Future<List<StreamVolume>> audioStreams() async => streams;
  @override
  Future<List<StreamVolume>> setStream(AudioStream s, int volume) async {
    await _act('stream:${s.name}:$volume');
    streams = [
      for (final v in streams) v.stream == s ? StreamVolume(s, volume) : v,
    ];
    return streams;
  }

  @override
  Future<RingerMode> ringerMode() async => ringer;
  @override
  Future<RingerMode> setRingerMode(RingerMode m) async {
    calls.add('ringer:${m.name}');
    if (ringerError != null) throw ringerError!;
    return ringer = m;
  }

  // Bildirimler
  var phoneNotifications = <PhoneNotification>[];
  final notificationEvents_ = StreamController<NotificationEvent>.broadcast();
  Object? notificationsError;

  /// Verilirse `notifications` bu tamamlanana kadar bekler.
  Completer<void>? notificationsGate;
  Uint8List? notificationIcon;

  void post(PhoneNotification n) {
    phoneNotifications = [
      n,
      ...phoneNotifications.where((x) => x.key != n.key),
    ];
    notificationEvents_.add(NotificationPosted(n));
  }

  void unpost(String key) {
    phoneNotifications = [...phoneNotifications.where((x) => x.key != key)];
    notificationEvents_.add(NotificationRemoved(key));
  }

  // Gelen arama
  var phoneCalls = <PhoneCall>[];
  final callEvents_ = StreamController<CallEvent>.broadcast();
  Object? callError;

  /// Verilirse `subscribeCalls` yanıtı bu tamamlanana kadar bekler.
  Completer<void>? callsGate;
  @override
  Stream<CallEvent> get callEvents => callEvents_.stream;
  @override
  Future<List<PhoneCall>> subscribeCalls(bool on) async {
    calls.add('calls:$on');
    final now = phoneCalls;
    await callsGate?.future;
    return on ? now : const [];
  }

  @override
  Future<void> answerCall(String id) async {
    calls.add('answer:$id');
    if (callError case final e?) throw e;
  }

  @override
  Future<void> declineCall(String id) async {
    calls.add('decline:$id');
    if (callError case final e?) throw e;
  }

  @override
  Future<void> silenceCall(String id) async {
    calls.add('silence:$id');
    if (callError case final e?) throw e;
  }

  @override
  Stream<NotificationEvent> get notificationEvents =>
      notificationEvents_.stream;
  @override
  Future<void> subscribeNotifications(bool on) async {
    calls.add('subscribe:$on');
    if (notificationsError case final e? when on) throw e;
  }

  @override
  Future<List<PhoneNotification>> notifications() async {
    calls.add('notifications');
    final list = phoneNotifications;
    await notificationsGate?.future;
    return list;
  }

  @override
  Future<void> notificationAction(
    PhoneNotification n,
    NotificationAction a, {
    String? text,
  }) async {
    calls.add('action:${n.key}:${a.label}:$text');
    if (notificationsError case final e?) throw e;
  }

  @override
  Future<void> dismissNotification(String key) async {
    calls.add('dismiss:$key');
    if (notificationsError case final e?) throw e;
    unpost(key);
  }

  @override
  Future<Map<String, Uint8List?>> notificationIcons(List<String> p) async => {
    for (final x in p) x: notificationIcon,
  };

  // Uygulamalar
  var appList = const AppList([], ready: true);

  /// Verilirse her `apps` çağrısı sıradakini döner, bitince [appList].
  final appLists = <AppList>[];
  var openWindows = <WindowInfo>[];

  /// Verilirse bu kadar `apps` çağrısından sonrakiler hata verir.
  int? appsErrorAfter;
  var windowCalls = 0;
  final iconRequests = <List<String>>[];
  Map<String, Uint8List?> Function(List<String> ids) icons = (ids) => {
    for (final id in ids) id: null,
  };

  /// true: kapatılan pencere açık kalır ("kaydedilsin mi?").
  var closeAsks = false;

  @override
  Future<AppList> apps({bool refresh = false}) async {
    calls.add('apps:$refresh');
    final n = calls.where((c) => c.startsWith('apps:')).length;
    if (appsErrorAfter case final k? when n > k) {
      throw const RcRemoteException('unavailable', 'yanıt yok');
    }
    return appLists.isEmpty ? appList : appLists.removeAt(0);
  }

  @override
  Future<Map<String, Uint8List?>> appIcons(List<String> ids) async {
    iconRequests.add(ids);
    return icons(ids);
  }

  @override
  Future<void> launchApp(String id) => _act('launch:$id');
  @override
  Future<List<WindowInfo>> windows() async {
    windowCalls++;
    return [...openWindows];
  }

  @override
  Future<void> activateWindow(String id) => _act('activate:$id');
  @override
  Future<void> closeWindow(String id) async {
    await _act('close:$id');
    if (!closeAsks) openWindows.removeWhere((w) => w.id == id);
  }

  // Pano
  var remoteClipboard = const ClipboardContent();
  final sentClipboard = <(String, bool)>[];

  /// Verilirse pano çağrıları bu tamamlanana kadar bekler.
  Completer<void>? clipboardGate;

  @override
  Future<ClipboardContent> clipboard({bool allowSensitive = false}) async {
    await _act('clipboard:$allowSensitive');
    return hideSensitive(remoteClipboard, allowSensitive);
  }

  @override
  Future<void> setClipboard(String text, {bool sensitive = false}) async {
    await clipboardGate?.future;
    await _act('setClipboard');
    sentClipboard.add((text, sensitive));
  }

  /// `clipboard.watch` yanıtı; [watchError] verilirse fırlatılır.
  ClipboardMark? remoteMark;
  Object? watchError;
  final clipboardChanges_ = StreamController<String>.broadcast();
  @override
  Stream<String> get clipboardChanges => clipboardChanges_.stream;
  final clipboardImageChanges_ = StreamController<String>.broadcast();
  @override
  Stream<String> get clipboardImageChanges => clipboardImageChanges_.stream;
  var remoteImage = const ClipboardImage();
  final sentImages = <Uint8List>[];
  @override
  Future<ClipboardImage> clipboardImage() async {
    await _act('clipboardImage');
    return remoteImage;
  }

  @override
  Future<void> setClipboardImage(Uint8List image) async {
    await _act('setClipboardImage');
    sentImages.add(image);
  }

  @override
  Future<ClipboardMark?> watchClipboard() async {
    if (watchError case final e?) throw e;
    return remoteMark;
  }

  Capabilities currentCaps;
  SystemInfo sys;
  AudioState audioState;
  PowerPending? pending;
  List<ProcessInfo> procs;
  final calls = <String>[];
  var sysCalls = 0;
  var procCalls = 0;
  var closed = false;

  /// Verilirse eylemler (güç, ses, işlem) bu hatayı fırlatır.
  Object? actionError;

  /// Verilirse yalnız `cancelPower` bu hatayı fırlatır.
  Object? cancelError;
  final changes = StreamController<Capabilities>.broadcast();

  // Dosyalar
  Map<String, List<FsEntry>> tree = sampleTree();
  Map<String, Object> fsErrors = {
    r'C:\Gizli': const RcRemoteException(
      'permission_denied',
      'Bu konuma erişim yasak',
    ),
  };
  Set<String> truncated = {r'C:\Users\Büyük'};

  /// true ise Geri Dönüşüm Kutusu'na silme oturum yok hatası verir.
  var recycleNoSession = false;

  /// Bu yollar silinirken başarısız olur (yol → kod).
  Map<String, String> deleteFailures = {};
  var roots = const FsRoots(r'\', [
    FsRoot(
      path: r'C:\',
      label: 'Yerel Disk (C:)',
      kind: FsRootKind.drive,
      totalBytes: 512110190592,
      freeBytes: 120034123776,
    ),
    FsRoot(
      path: r'C:\Users\ali\Desktop',
      label: 'Masaüstü',
      kind: FsRootKind.desktop,
    ),
  ]);

  String _parent(String p) {
    final i = p.lastIndexOf(r'\');
    return i <= 2 ? p.substring(0, 3) : p.substring(0, i);
  }

  String _name(String p) => p.substring(p.lastIndexOf(r'\') + 1);

  @override
  Future<FsRoots> fsRoots() async => roots;

  @override
  Future<FsListing> fsList(String path, {bool showHidden = false}) async {
    calls.add('list:$path:$showHidden');
    final err = fsErrors[path];
    if (err != null) throw err;
    final entries = tree[path];
    if (entries == null) {
      throw const RcRemoteException('not_found', 'Bulunamadı');
    }
    return FsListing(path, [
      for (final e in entries)
        if (showHidden || !e.hidden) e,
    ], truncated: truncated.contains(path));
  }

  /// Sorguya göre arama yanıtı; [Completer] ile geciktirilebilir.
  Future<FsSearchResult> Function(String query)? onSearch;

  @override
  Future<FsSearchResult> fsSearch(
    String query, {
    String? path,
    bool showHidden = false,
  }) {
    calls.add('search:$query:$path:$showHidden');
    return onSearch?.call(query) ??
        Future.value(const FsSearchResult([], truncated: false));
  }

  @override
  Future<void> fsMkdir(String path) async {
    await _act('mkdir:$path');
    tree[_parent(path)]!.add(fsDir(_name(path)));
    tree[path] = [];
  }

  @override
  Future<String> fsRename(String path, String newName) async {
    await _act('rename:$path:$newName');
    final list = tree[_parent(path)]!;
    final i = list.indexWhere((e) => e.name == _name(path));
    final old = list[i];
    list[i] = FsEntry(
      name: newName,
      type: old.type,
      size: old.size,
      modified: old.modified,
      hidden: old.hidden,
      readOnly: old.readOnly,
    );
    return fsJoin(_parent(path), newName);
  }

  @override
  Future<List<DeleteResult>> fsDelete(
    List<String> paths, {
    bool permanent = false,
  }) async {
    await _act('delete:${paths.join('|')}:$permanent');
    if (!permanent && recycleNoSession) {
      throw const RcNoSessionException('Kullanıcı oturumu açık değil', {
        'reason': 'no_session',
      });
    }
    final out = <DeleteResult>[];
    for (final p in paths) {
      final code = deleteFailures[p];
      if (code == null) {
        tree[_parent(p)]!.removeWhere((e) => e.name == _name(p));
      }
      out.add(DeleteResult(p, ok: code == null, code: code));
    }
    return out;
  }

  @override
  String fsJoin(String dir, String name) =>
      dir.endsWith(r'\') ? '$dir$name' : '$dir\\$name';
  final _done = Completer<void>();

  void drop() {
    if (!_done.isCompleted) _done.complete();
  }

  Future<void> _act(String call) async {
    calls.add(call);
    if (actionError != null) throw actionError!;
  }

  @override
  Future<void> get done => _done.future;
  @override
  Future<Capabilities> capabilities() async => currentCaps;
  @override
  Stream<Capabilities> get capabilityChanges => changes.stream;
  @override
  Future<DateTime> shutdown({int delaySeconds = 0, bool force = false}) async {
    await _act('shutdown:$delaySeconds:$force');
    final at = DateTime.now().toUtc().add(Duration(seconds: delaySeconds));
    if (delaySeconds > 0) pending = PowerPending(PowerAction.shutdown, at);
    return at;
  }

  @override
  Future<DateTime> restart({int delaySeconds = 0, bool force = false}) async {
    await _act('restart:$delaySeconds:$force');
    final at = DateTime.now().toUtc().add(Duration(seconds: delaySeconds));
    if (delaySeconds > 0) pending = PowerPending(PowerAction.restart, at);
    return at;
  }

  @override
  Future<bool> cancelPower() async {
    await _act('cancelPower');
    if (cancelError != null) throw cancelError!;
    final had = pending != null;
    pending = null;
    return had;
  }

  @override
  Future<PowerPending?> powerState() async => pending;
  @override
  Future<void> sleep() => _act('sleep');
  @override
  Future<void> hibernate() => _act('hibernate');
  @override
  Future<void> logoff({bool force = false}) => _act('logoff:$force');
  @override
  Future<void> lock() => _act('lock');
  @override
  Future<SystemInfo> systemInfo() async {
    sysCalls++;
    return sys;
  }

  @override
  Future<List<ProcessInfo>> processes() async {
    procCalls++;
    return procs;
  }

  final watched = <int>{};
  @override
  Future<Set<int>> watchProcess({
    int? pid,
    String? name,
    bool on = true,
  }) async {
    if (pid != null) {
      await _act('watch:$pid:$name:$on');
      on ? watched.add(pid) : watched.remove(pid);
    }
    return {...watched};
  }

  @override
  Future<void> killProcess(int pid, {String? name}) async {
    await _act('kill:$pid:$name');
    procs = [
      for (final p in procs)
        if (p.pid != pid) p,
    ];
  }

  @override
  Future<AudioState> audio() async => audioState;
  @override
  Future<AudioState> setVolume(int volume) async {
    await _act('setVolume:$volume');
    return audioState = AudioState(volume, audioState.muted);
  }

  @override
  Future<AudioState> setMuted(bool muted) async {
    await _act('setMuted:$muted');
    return audioState = AudioState(audioState.volume, muted);
  }

  @override
  Future<void> mediaKey(MediaKey key) => _act('media:${key.name}');
  NowPlaying media = const NowPlaying(active: false);
  Object? mediaError;
  Uint8List? art;
  @override
  Future<NowPlaying> nowPlaying() async =>
      mediaError == null ? media : throw mediaError!;
  @override
  Future<void> controlMedia(MediaAction action, {Duration? position}) =>
      _act('control:${action.name}:${position?.inSeconds}');
  @override
  Future<Uint8List> mediaArt(String id) async {
    calls.add('art:$id');
    return art ?? (throw const RcRemoteException('not_found', 'yok'));
  }

  @override
  Future<void> sendKeys(List<String> codes) => _act('keys:${codes.join('+')}');
  final inputs = <Map<String, Object?>>[];
  Object? inputError;
  @override
  Future<void> sendInput(List<Map<String, Object?>> events) async {
    if (inputError case final e?) throw e;
    inputs.addAll(events);
  }

  @override
  Future<void> movePointer(double x, double y) =>
      _act('pointer:${x.toStringAsFixed(2)},${y.toStringAsFixed(2)}');
  @override
  Future<void> hidePointer() => _act('pointerHide');

  // Ekran yayını
  var monitors = const [
    MonitorInfo(
      index: 0,
      name: 'D1',
      x: 0,
      y: 0,
      width: 1920,
      height: 1080,
      primary: true,
    ),
    MonitorInfo(
      index: 1,
      name: 'D2',
      x: -1280,
      y: 0,
      width: 1280,
      height: 1024,
      primary: false,
    ),
  ];
  final screenCalls = <String>[];
  final screenEventsCtl = StreamController<ScreenEvent>.broadcast();

  /// Verilirse `screenStart` bu hatayı fırlatır.
  Object? screenStartError;

  /// `screenStart` teklifi.
  var screenOffer = const ScreenOffer(
    sdp: 'v=0 teklif',
    encoder: 'h264_nvenc',
    width: 1920,
    height: 1080,
    fps: 30,
  );

  /// Verilirse `screenStart` bu tamamlanana kadar bekler (sonra `started` kaydedilir).
  Completer<void>? startGate;

  /// Sırayla `screenElevate` hataları (boşsa başarı).
  final elevateErrors = <Object>[];

  /// Verilirse `screenElevate` bu tamamlanana kadar bekler.
  Completer<void>? elevateGate;

  @override
  Future<List<MonitorInfo>> screenMonitors() async => monitors;
  @override
  Future<ScreenOffer> screenStart({
    int monitor = 0,
    ScreenQuality quality = ScreenQuality.medium,
    bool hideIndicator = false,
  }) async {
    screenCalls.add(
      'start:$monitor:${quality.name}${hideIndicator ? ':hidden' : ''}',
    );
    if (startGate case final g?) {
      await g.future;
      screenCalls.add('started');
    }
    if (screenStartError != null) throw screenStartError!;
    return screenOffer;
  }

  @override
  Future<void> screenAnswer(String sdp) async => screenCalls.add('answer:$sdp');
  @override
  Future<ScreenConfig> screenConfigure({
    int? monitor,
    ScreenQuality? quality,
  }) async {
    screenCalls.add('configure:$monitor:${quality?.name}');
    return const ScreenConfig(encoder: 'h264_nvenc', width: 1920, height: 1080);
  }

  /// Verilirse `screenCursor` bu hatayı fırlatır (eski ajan).
  Object? cursorError;
  @override
  Future<void> screenCursor(bool active) async {
    screenCalls.add('cursor:$active');
    if (cursorError case final e?) throw e;
  }

  @override
  Future<void> screenElevate({String? password}) async {
    screenCalls.add('elevate:$password');
    await elevateGate?.future;
    if (elevateErrors.isNotEmpty) throw elevateErrors.removeAt(0);
  }

  /// Verilirse `screenSendSas` bu hatayı fırlatır.
  Object? sasError;
  @override
  Future<void> screenSendSas() async {
    screenCalls.add('sas');
    if (sasError case final e?) throw e;
  }

  /// Verilirse `screenRecord` bu hatayı fırlatır.
  Object? recordError;
  @override
  Future<void> screenRecord(bool active) async {
    screenCalls.add('record:$active');
    if (recordError case final e?) throw e;
  }

  @override
  Future<void> screenStop() async => screenCalls.add('stop');
  @override
  Stream<ScreenEvent> get screenEvents => screenEventsCtl.stream;

  // Telefon kamerası
  final cameraCalls = <String>[];
  final cameraEventsCtl = StreamController<CameraEvent>.broadcast();
  Object? cameraStartError;
  Object? cameraConfigureError;

  /// Verilirse `cameraStart` bu tamamlanana kadar bekler.
  Completer<void>? cameraGate;
  var cameraSettings = const CameraSettings(
    facing: CameraFacing.front,
    resolution: CameraResolution.hd,
    rotation: 0,
    width: 1280,
    height: 720,
    fps: 30,
  );

  @override
  Future<CameraOffer> cameraStart() async {
    cameraCalls.add('start');
    await cameraGate?.future;
    if (cameraStartError case final e?) throw e;
    return CameraOffer(
      sdp: 'v=0 kamera',
      encoder: 'h264_hw',
      settings: cameraSettings,
    );
  }

  @override
  Future<void> cameraAnswer(String sdp) async => cameraCalls.add('answer');
  @override
  Future<CameraSettings> cameraConfigure({
    CameraFacing? facing,
    CameraResolution? resolution,
    int? rotation,
  }) async {
    cameraCalls.add('configure:${facing?.name}:${resolution?.wire}:$rotation');
    if (cameraConfigureError case final e?) throw e;
    return cameraSettings = CameraSettings(
      facing: facing ?? cameraSettings.facing,
      resolution: resolution ?? cameraSettings.resolution,
      rotation: rotation ?? cameraSettings.rotation,
      width: 1280,
      height: 720,
      fps: 30,
    );
  }

  @override
  Future<void> cameraStop() async => cameraCalls.add('stop');
  @override
  Stream<CameraEvent> get cameraEvents => cameraEventsCtl.stream;

  // Oyun kolu
  final padCalls = <String>[];
  final padStoppedCtl = StreamController<GamepadStopped>.broadcast();
  var padStatus = const GamepadStatus(
    driver: PadDriver.ready,
    backend: 'viiper',
  );
  Object? padStartError;

  /// Verilirse `gamepadStart` bu tamamlanana kadar bekler.
  Completer<void>? padGate;
  var _padId = 0;

  @override
  Future<GamepadStatus> gamepadStatus() async {
    padCalls.add('status');
    return padStatus;
  }

  @override
  Future<GamepadOffer> gamepadStart() async {
    padCalls.add('start');
    await padGate?.future;
    if (padStartError case final e?) throw e;
    return GamepadOffer(id: '${++_padId}', sdp: 'v=0 teklif', player: 1);
  }

  @override
  Future<void> gamepadAnswer(String id, String sdp) async =>
      padCalls.add('answer:$id');
  @override
  Future<void> gamepadStop(String id) async => padCalls.add('stop:$id');
  @override
  Stream<GamepadStopped> get gamepadStopped => padStoppedCtl.stream;

  @override
  Future<void> close() async {
    closed = true;
    drop();
  }
}

/// Sahte WebRTC eşi: cevap verir, bağlandı der, gönderilen giriş olaylarını saklar.
class FakeScreenPeer implements ScreenPeer {
  final sent = <InputEvent>[];
  final statsCtl = StreamController<ScreenStats>.broadcast();
  final stateCtl = StreamController<PeerState>.broadcast();
  String? offer;
  var closed = false;

  List<Map<String, Object?>> get sentJson => [for (final e in sent) e.toJson()];

  @override
  Future<String> answer(String offerSdp) async {
    offer = offerSdp;
    scheduleMicrotask(() => stateCtl.add(PeerState.connected));
    return 'v=0 cevap';
  }

  /// Yayının karesi; `captureFrame` bunu döner.
  Uint8List? frame;
  var captures = 0;
  @override
  Future<Uint8List?> captureFrame() async {
    captures++;
    return frame;
  }

  @override
  Widget view() => const ColoredBox(key: Key('fakeVideo'), color: Colors.black);
  @override
  void send(InputEvent e) => sent.add(e);
  @override
  Stream<ScreenStats> get stats => statsCtl.stream;
  @override
  Stream<PeerState> get state => stateCtl.stream;
  final recordCtl = StreamController<Uint8List?>.broadcast();
  @override
  Stream<Uint8List?> get recording => recordCtl.stream;
  @override
  Future<void> close() async => closed = true;
}

/// Sahte kamera eşi.
class FakeCameraPeer extends FakeScreenPeer implements CameraPeer {
  @override
  String? videoTrackId = 'camera-iz';
}

/// Sahte sanal kamera: çağrıları kaydeder.
class FakeVirtualCamera implements VirtualCamera {
  FakeVirtualCamera({this.supported = true, this.installed = true});
  bool supported, installed;
  Object? startError;

  /// Doluysa kapanış bunu bekler.
  Completer<void>? stopGate;
  final calls = <String>[];

  @override
  Future<VirtualCameraSupport> support() async =>
      VirtualCameraSupport(supported: supported, installed: installed);
  @override
  Future<void> start(String trackId) async {
    calls.add('start:$trackId');
    if (startError case final e?) throw e;
  }

  @override
  Future<void> stop(String trackId) async {
    calls.add('stop:$trackId');
    await stopGate?.future;
  }
}

/// Sahte kol eşi: bağlandı der, gönderilen durumları saklar.
class FakeGamepadPeer implements GamepadPeer {
  final sent = <Uint8List>[];
  final rumbleCtl = StreamController<PadRumble>.broadcast();
  final stateCtl = StreamController<PeerState>.broadcast();
  var closed = false;

  @override
  Future<String> answer(String offerSdp) async {
    scheduleMicrotask(() => stateCtl.add(PeerState.connected));
    return 'v=0 cevap';
  }

  @override
  void send(Uint8List message) => sent.add(message);
  @override
  Stream<PadRumble> get rumble => rumbleCtl.stream;
  @override
  Stream<PeerState> get state => stateCtl.stream;
  @override
  Future<void> close() async => closed = true;
}

/// Sahte telefon: algılayıcı örnekleri testten verilir.
class FakePadDevice implements PadDevice {
  FakePadDevice({this.motionAvailable = true});
  bool motionAvailable;
  final motionCtl = StreamController<MotionSample>.broadcast();
  final vibrations = <PadRumble>[];
  final keepOn = <bool>[];

  @override
  Future<bool> hasMotion({required bool gyro}) async => motionAvailable;
  @override
  Stream<MotionSample> motion({required bool gyro}) => motionCtl.stream;
  @override
  Future<void> vibrate(PadRumble r) async => vibrations.add(r);
  @override
  Future<void> keepScreenOn(bool on) async => keepOn.add(on);
}

const btPc = BtHost('AA', 'SALON', computer: true);

/// Sahte Bluetooth klavye: durum testten verilir, çağrılar ve raporlar kaydedilir.
class FakeTunnel implements BluetoothTunnel {
  FakeTunnel({this.paired});

  /// Doluysa bilgisayardaki köprü: eşli telefonlar.
  final List<String>? paired;
  @override
  bool reaches(String? platform) => (platform == 'android') == (paired != null);
  @override
  Future<List<String>> phones() async => paired ?? const [];

  /// Yalnız bu adreslerde açılamaz.
  final dead = <String>{};
  final opened = <String>[];
  Object? error;
  @override
  Future<int> open(String address) async {
    opened.add(address);
    if (error case final e?) throw e;
    if (dead.contains(address)) {
      throw const RcUnreachableException('Bluetooth', 0, 'unreachable');
    }
    return 5000 + opened.length;
  }
}

class FakeBtInputDevice implements BtInputDevice {
  FakeBtInputDevice([this.current = const BtInputState()]);
  BtInputState current;
  final _ctl = StreamController<BtInputState>.broadcast();
  final calls = <String>[];
  final sent = <(int, List<int>)>[];
  bool ok = true;

  void emit(BtInputState s) => _ctl.add(current = s);

  @override
  Stream<BtInputState> get states async* {
    yield current;
    yield* _ctl.stream;
  }

  /// Null: izin yok ya da Bluetooth kapalı.
  List<BtHost>? paired = const [];
  @override
  Future<List<BtHost>?> computers() async => paired;

  @override
  Future<void> open({String? host}) async => calls.add('open $host');
  bool? background;
  @override
  Future<void> setBackground(bool on) async => background = on;
  @override
  Future<void> close() async => calls.add('close');
  @override
  Future<void> requestPermission() async => calls.add('permission');
  @override
  Future<void> openSettings() async => calls.add('settings');
  @override
  Future<void> enableBluetooth() async => calls.add('enable');
  @override
  Future<void> discoverable() async => calls.add('discoverable');
  @override
  Future<void> retry() async => calls.add('retry');
  @override
  Future<void> connect(String address) async => calls.add('connect $address');
  @override
  Future<void> disconnect() async => calls.add('disconnect');
  @override
  Future<void> answer(bool accept) async => calls.add('answer $accept');
  @override
  Future<bool> send(int id, Uint8List report) async {
    if (ok) sent.add((id, [...report]));
    return ok;
  }
}

/// Masaüstü penceresi: çağrıları sırayla kaydeder ([onStop], yakalamanın bittiği andır).
class FakeDesktopShell implements DesktopShell {
  final calls = <String>[];
  final keysCtl = StreamController<({int code, bool down})>.broadcast();
  final deactivatedCtl = StreamController<void>.broadcast();
  var startResult = true;
  List<int>? codes;
  void Function()? onStop;

  bool get capturing =>
      calls.lastWhere(
        (c) => c == 'start' || c == 'stop',
        orElse: () => 'stop',
      ) ==
      'start';

  @override
  Future<bool> startCapture(Iterable<int> codes) async {
    calls.add('start');
    this.codes = codes.toList();
    return startResult;
  }

  @override
  Future<void> stopCapture() async {
    calls.add('stop');
    onStop?.call();
  }

  @override
  Stream<({int code, bool down})> get keys => keysCtl.stream;
  @override
  Stream<void> get deactivated => deactivatedCtl.stream;
  @override
  Future<void> setFullscreen(bool on) async => calls.add('fullscreen:$on');

  var canExport = true;
  var exportResult = LogExportResult.done;
  final exported = <String>[];
  final shown = <String>[];
  @override
  Future<bool> canExportLogs() async => canExport;
  @override
  Future<LogExportResult> exportLogs(String path) async {
    exported.add(path);
    return exportResult;
  }

  @override
  Future<void> showInFolder(String path) async => shown.add(path);

  PadSetupStatus? padStatus;
  Completer<PadSetupResult>? padInstall;
  @override
  Future<PadSetupStatus?> padDriverStatus() async => padStatus;
  @override
  Future<PadSetupResult> installPadDriver() {
    calls.add('installPadDriver');
    return (padInstall = Completer()).future;
  }
}

class FakeGateway implements AgentGateway {
  FakeGateway({
    List<FakeAgentSession>? sessions,
    this.openError,
    this.openDelay = Duration.zero,
    this.sas,
  }) : sessions = sessions ?? [FakeAgentSession()];
  final List<FakeAgentSession> sessions;

  /// Değiştirilebilir: yeniden bağlanma testleri denemeler arasında hatayı değiştirir.
  Object? openError;
  final Duration openDelay;
  final SasSession? sas;
  var openCalls = 0;
  final sasCalls = <String>[];

  /// Adrese özgü hata (`host:port` → hata); [openError]'dan önce bakılır.
  final hostErrors = <String, Object>{};

  /// Açılmaya çalışılan adresler (`host:port`), sırayla.
  final openedHosts = <String>[];

  FakeAgentSession get session =>
      sessions[(openCalls - 1).clamp(0, sessions.length - 1)];

  /// Yoklamanın sonucu.
  bool up = true;
  @override
  Future<bool> reachable(PairedAgent a) async => up;

  @override
  Future<AgentSession> open(PairedAgent a) async {
    openCalls++;
    final key = '${a.host}:${a.port}';
    openedHosts.add(key);
    await Future<void>.delayed(openDelay);
    final hostError = hostErrors[key];
    if (hostError != null) throw hostError;
    if (openError != null) throw openError!;
    return session;
  }

  /// Bluetooth köprüsünden açılanların kapıları ve oturumu.
  final bluetoothPorts = <int>[];
  FakeAgentSession? bluetoothSession;
  Object? bluetoothError;
  @override
  Future<AgentSession> openBluetooth(PairedAgent a, int port) async {
    bluetoothPorts.add(port);
    if (bluetoothError case final e?) throw e;
    return bluetoothSession ??= FakeAgentSession();
  }

  @override
  Future<SasSession> beginSas({
    required String host,
    required int port,
    required String code,
  }) async {
    sasCalls.add('$host:$port/$code');
    return sas!;
  }

  @override
  Future<PairedAgent> pairWithQr(String uri) async => agent('qr');
}

class FakeHandle implements TransferHandle {
  FakeHandle(
    this.kind,
    this.remotePath,
    this.local, {
    this.etag,
    this.overwrite = false,
  });
  final String kind;
  final String remotePath;
  final File local;

  /// İstekte verilen ETag (devam için).
  final String? etag;
  final bool overwrite;
  @override
  String? currentEtag;
  var cancelled = false;
  final _progress = StreamController<TransferProgress>.broadcast();
  final _done = Completer<TransferResult>();

  void emit(int n, int? total) => _progress.add(TransferProgress(n, total));
  void finish(TransferResult r) {
    if (!_done.isCompleted) _done.complete(r);
  }

  void fail(Object e) {
    if (!_done.isCompleted) _done.completeError(e);
  }

  @override
  Stream<TransferProgress> get progress => _progress.stream;
  @override
  Future<TransferResult> get done => _done.future;

  /// true ise iptal `done`'u hemen tamamlamaz (gerçek istemci son parçayı
  /// yazıp dosyayı kapatana kadar sürer); test [finish] ile bitirir.
  var lingerOnCancel = false;

  @override
  void cancel() {
    cancelled = true;
    if (!lingerOnCancel) {
      finish(TransferResult(completed: false, etag: currentEtag));
    }
  }
}

class FakeTransferGateway implements TransferGateway {
  final handles = <FakeHandle>[];

  /// Her aktarımın gittiği adres (`host:port`), sırayla.
  final hosts = <String>[];

  /// Yeni tutamaçlara aktarılır (bkz. [FakeHandle.lingerOnCancel]).
  var lingerOnCancel = false;
  @override
  TransferHandle download(
    PairedAgent a,
    String remotePath,
    File partial, {
    String? etag,
  }) {
    hosts.add('${a.host}:${a.port}');
    final h = FakeHandle('download', remotePath, partial, etag: etag)
      ..lingerOnCancel = lingerOnCancel;
    handles.add(h);
    return h;
  }

  @override
  TransferHandle upload(
    PairedAgent a,
    File local,
    String remotePath, {
    bool overwrite = false,
  }) {
    hosts.add('${a.host}:${a.port}');
    final h = FakeHandle('upload', remotePath, local, overwrite: overwrite);
    handles.add(h);
    return h;
  }

  /// Fotoğrafın küçük hali; istenen yollar [previewed]'de.
  Future<RemotePreview?> Function()? onPreview;
  final previewed = <String>[];
  @override
  Future<RemotePreview?> preview(PairedAgent a, String remotePath) async {
    previewed.add(remotePath);
    return onPreview?.call();
  }

  /// null: aralıklı okuma her zaman reddedilir.
  Future<RemoteRange> Function(int start, int end)? onRange;
  @override
  Future<RemoteRange> range(
    PairedAgent a,
    String remotePath,
    int start,
    int end, {
    String? etag,
  }) async =>
      await onRange?.call(start, end) ??
      (throw const RcRemoteException('not_found', 'yok'));
}

class FakeDownloadSink implements DownloadSink {
  FakeDownloadSink(this.dir);
  final Directory dir;
  final finished = <(File, String)>[];
  @override
  Future<File> partialFile(
    String deviceId,
    String remotePath,
    int size,
    DateTime modified,
  ) async => File(
    '${dir.path}/${deviceId}_${remotePath.hashCode}_${size}_'
    '${modified.millisecondsSinceEpoch}.part',
  );

  @override
  Future<String> finish(File partial, String fileName) async {
    finished.add((partial, fileName));
    return 'İndirilenler/$fileName';
  }

  /// Klasöre kaydedilenler: `Klasör/alt/ad`.
  final inFolder = <String>[];
  Object? finishError;

  @override
  Future<String> createFolder(String name) async => 'İndirilenler/$name';

  @override
  Future<void> finishInFolder(
    File partial,
    String folder,
    List<String> subfolders,
    String fileName,
  ) async {
    if (finishError case final e?) throw e;
    inFolder.add([folder, ...subfolders, fileName].join('/'));
  }
}

class FakeUploadSource implements UploadSource {
  FakeUploadSource(this.files);
  final List<PickedFile> files;
  @override
  Future<List<PickedFile>> pick() async => files;
}

/// Paneldeki tüm bölümler ekrana sığsın (dokunma testleri için).
void tall(WidgetTester t) {
  t.view.physicalSize = const Size(1000, 4000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

class MemoryGuardStore implements GuardStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String? value) async =>
      value == null ? values.remove(key) : values[key] = value;
}

Widget app(
  Widget home, {
  PairedAgentStore? store,
  AgentDiscovery? discovery,
  AgentGateway? gateway,
  FilePrefsStore? filePrefs,
  TransferGateway? transfers,
  DownloadSink? downloadSink,
  UploadSource? uploadSource,
  ScreenPeer Function()? screenPeer,
  CameraPeer Function()? cameraPeer,
  VirtualCamera? virtualCamera,
  DesktopShell? desktopShell,
  AdminGateway? admin,
  AppPrefs prefs = const AppPrefs(),
  AppPrefsStore? prefsStore,
  Future<bool> Function()? metered,
  LocalClipboard? clipboard,
  DesktopTray? tray,
  GamepadPeer Function()? gamepadPeer,
  PadDevice? padDevice,
  BtInputDevice? btInput,
  BluetoothTunnel? tunnel,
  QuickApprover? approver,
  LocalFileOpener? fileOpener,
  SupportPeer Function()? supportPeer,
  SupportHost? supportHost,
  GuardStore? guardStore,
  PcAlerts? pcAlerts,
  GuardInstaller? guardInstaller,
  BalanceInstaller? balanceInstaller,
  SpeechInput? speech,
  bool android = false,
  RemoteControlSwitch? remoteControl,
}) => ProviderScope(
  overrides: [
    if (android)
      clientDescriptionProvider.overrideWithValue(
        const ClientDescription(
          name: 'Telefonum',
          platform: 'android',
          appVersion: rcAppVersion,
        ),
      ),
    if (remoteControl != null)
      remoteControlSwitchProvider.overrideWithValue(remoteControl),
    guardStoreProvider.overrideWithValue(guardStore ?? MemoryGuardStore()),
    if (guardInstaller != null)
      guardInstallerProvider.overrideWithValue(guardInstaller),
    if (balanceInstaller != null)
      balanceInstallerProvider.overrideWithValue(balanceInstaller),
    if (speech != null) speechInputProvider.overrideWithValue(speech),
    if (pcAlerts != null) pcAlertsProvider.overrideWithValue(pcAlerts),
    if (supportPeer != null)
      supportPeerFactoryProvider.overrideWithValue(supportPeer),
    if (supportHost != null) supportHostProvider.overrideWithValue(supportHost),
    if (fileOpener != null)
      localFileOpenerProvider.overrideWithValue(fileOpener),
    initialAppPrefsProvider.overrideWithValue(prefs),
    appPrefsStoreProvider.overrideWithValue(prefsStore ?? FakePrefsStore()),
    localClipboardProvider.overrideWithValue(clipboard ?? FakeLocalClipboard()),
    padDeviceProvider.overrideWithValue(padDevice ?? FakePadDevice()),
    if (btInput != null) btInputDeviceProvider.overrideWithValue(btInput),
    if (approver != null) quickApproverProvider.overrideWithValue(approver),
    if (tunnel != null) bluetoothTunnelProvider.overrideWithValue(tunnel),
    if (gamepadPeer != null)
      gamepadPeerFactoryProvider.overrideWithValue(gamepadPeer),
    if (admin != null) adminGatewayProvider.overrideWith((_) => admin),
    if (tray != null) desktopTrayProvider.overrideWithValue(tray),
    if (desktopShell != null)
      desktopShellProvider.overrideWithValue(desktopShell),
    if (virtualCamera != null)
      virtualCameraProvider.overrideWithValue(virtualCamera),
    if (cameraPeer != null)
      cameraPeerFactoryProvider.overrideWithValue(cameraPeer),
    if (screenPeer != null)
      screenPeerFactoryProvider.overrideWithValue(screenPeer),
    if (transfers != null) transferGatewayProvider.overrideWithValue(transfers),
    if (metered != null) meteredProvider.overrideWithValue(metered),
    if (downloadSink != null)
      downloadSinkProvider.overrideWithValue(downloadSink),
    if (uploadSource != null)
      uploadSourceProvider.overrideWithValue(uploadSource),
    // Yeniden bağlanma beklemesi sapmasız: 1, 2, 4, … sn (testler belirli).
    reconnectDelayProvider.overrideWithValue(
      (n) => reconnectDelay(n, jitter: 0.5),
    ),
    filePrefsStoreProvider.overrideWithValue(filePrefs ?? FakeFilePrefs()),
    pairedAgentStoreProvider.overrideWithValue(store ?? FakeStore()),
    agentDiscoveryProvider.overrideWithValue(discovery ?? FakeDiscovery()),
    agentGatewayProvider.overrideWithValue(gateway ?? FakeGateway()),
  ],
  child: RcApp(home: home),
);

Future<void> settle(WidgetTester t) async {
  await t.pump();
  await t.pumpAndSettle();
}

/// Cihaz sayfası, kabuk olmadan: [agent]'ı açar, [section]'dan başlar. Cihaz kapanınca
/// "Cihazlar listesi" yazar.
class DeviceHarness extends ConsumerStatefulWidget {
  const DeviceHarness(
    this.agent, {
    super.key,
    this.section = DeviceSection.overview,
  });
  final PairedAgent agent;
  final DeviceSection section;

  @override
  ConsumerState<DeviceHarness> createState() => _DeviceHarnessState();
}

class _DeviceHarnessState extends ConsumerState<DeviceHarness> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref
          .read(navProvider.notifier)
          .openDevice(widget.agent.deviceId, section: widget.section),
    );
  }

  @override
  Widget build(BuildContext context) {
    final id = ref.watch(navProvider.select((n) => n.deviceId));
    return Scaffold(
      body: id == null
          ? const Text('Cihazlar listesi')
          : DevicePage(
              key: ValueKey(id),
              deviceId: id,
              overview: (_, caps) => PhoneOverview(deviceId: id, caps: caps),
            ),
    );
  }
}

/// Eşleşmiş bilgisayarın Ayarlar → Cihazlar sayfasındaki kendi ayarları; bağlantı açık tutulur.
class PcSettingsHarness extends StatelessWidget {
  const PcSettingsHarness(this.agent, {super.key});
  final PairedAgent agent;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SingleChildScrollView(
      child: Consumer(
        builder: (_, ref, _) {
          ref.watch(agentSessionProvider(agent.deviceId));
          return RemotePcSettings(agent);
        },
      ),
    ),
  );
}

/// Genel bakış'ta kapalı duran sistem ve cihaz bilgisi.
Future<void> openDetails(WidgetTester t) async {
  final row = find.text('Sistem ve cihaz bilgisi');
  await t.ensureVisible(row);
  await t.tap(row);
  await settle(t);
  await t.pump(const Duration(milliseconds: 300));
}

/// Açık bölümü değiştirir (menüden seçmek gibi).
Future<void> openSection(WidgetTester t, DeviceSection s) async {
  ProviderScope.containerOf(t.element(find.byType(DevicePage)))
      .read(navProvider.notifier)
      .openSection(s);
  await settle(t);
}
