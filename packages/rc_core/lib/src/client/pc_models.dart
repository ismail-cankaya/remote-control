import 'errors.dart';

/// Yanıt ayrıştırma yardımcıları: eksik/yanlış tip [RcProtocolMismatchException].
Map<String, Object?> asObject(Object? v, String what) {
  if (v is Map<String, Object?>) return v;
  if (v is Map) return v.cast<String, Object?>();
  throw RcProtocolMismatchException('$what nesne değil');
}

T _req<T>(Map<String, Object?> m, String key) {
  final v = m[key];
  if (v is T) return v;
  throw RcProtocolMismatchException('$key alanı ${T.toString()} değil');
}

T? _opt<T extends Object>(Map<String, Object?> m, String key) {
  final v = m[key];
  if (v == null) return null;
  if (v is T) return v;
  throw RcProtocolMismatchException('$key alanı ${T.toString()} değil');
}

int _int(Map<String, Object?> m, String key) => _req<int>(m, key);
double _num(Map<String, Object?> m, String key) => _req<num>(m, key).toDouble();
String _str(Map<String, Object?> m, String key) => _req<String>(m, key);
bool _bool(Map<String, Object?> m, String key) => _req<bool>(m, key);

List<T> _list<T>(Map<String, Object?> m, String key, T Function(Object? e) f) {
  final v = m[key];
  if (v is! List) throw RcProtocolMismatchException('$key alanı liste değil');
  return [for (final e in v) f(e)];
}

DateTime parseTime(Object? v, String key) {
  final t = v is String ? DateTime.tryParse(v) : null;
  if (t == null) throw RcProtocolMismatchException('$key zaman değil');
  return t.toUtc();
}

/// Yetenek adları (protocol/README.md §5.2).
abstract final class Cap {
  static const adminElevation = 'admin.elevation'; // Yönetici Modu (3.0)
  static const adminRemote = 'admin.remote'; // uzaktan ayarlar (3.2)
  static const adminAudit = 'admin.audit'; // denetim günlüğü (3.1)
  static const lockSettings = 'lock.settings'; // ayar kilidi (7.4)
  static const messageChat = 'message.chat'; // mesajlaşma (3.5)
  static const supportCall = 'support.call'; // görüşme (4.0)
  static const supportVideo = 'support.video'; // görüşmede kamera (4.1)
  static const supportAdd =
      'support.add'; // görüşme sırasında ortam ekleme (4.2)
  static const netguard = 'netguard'; // Güvenlik ağı (5.7)
  static const balanceLimit = 'balance.limit'; // dijital denge (5.0)
  static const balancePhone = 'balance.phone'; // telefonda günlük süre (7.5)
  static const balanceApp = 'balance.app'; // uygulama sınırı (5.1)
  static const balanceExtra = 'balance.extra'; // ek süre isteği (5.3)
  static const balanceHours = 'balance.hours'; // saatler, istisnalar (5.4)
  static const balanceDim = 'balance.dim'; // karartma ve uyku eylemi (5.2)
  static const powerShutdown = 'power.shutdown';
  static const powerRestart = 'power.restart';
  static const powerSleep = 'power.sleep';
  static const powerHibernate = 'power.hibernate';
  static const powerLogoff = 'power.logoff';
  static const powerLock = 'power.lock';
  static const systemInfo = 'system.info';
  static const processList = 'process.list';
  static const processKill = 'process.kill';
  static const audioVolume = 'audio.volume';
  static const audioMedia = 'audio.media';
  static const audioStream = 'audio.stream'; // bilgisayarın sesi (1.6)
  static const mediaNowPlaying = 'media.nowPlaying'; // çalan medya (2.2)
  static const fsRead = 'fs.read';
  static const fsSearch = 'fs.search'; // adıyla arama (2.0)
  static const fsWrite = 'fs.write';
  static const fsRecycle = 'fs.recycle';
  // Android ajanı (ADR-0025).
  static const androidGlobalAction = 'android.globalAction';
  static const androidRing = 'android.ring';
  static const audioStreams = 'audio.streams';
  static const audioRinger = 'audio.ringer';
  // Ekran yayını (Faz 5, protocol/README.md §5.10).
  static const screenView = 'screen.view';
  static const screenControl = 'screen.control';

  /// İzleyen yayını kaydedebilir (ADR-0096).
  static const screenRecord = 'screen.record';
  // Uygulamalar (Faz 10, §5.11–5.12).
  static const inputKeys = 'input.keys'; // kısayol paneli (1.5)
  static const inputSend = 'input.send'; // fare ve klavye (1.15)
  static const processWatch = 'process.watch'; // biten iş (1.9.1)
  static const alertsWatch = 'alerts.watch'; // uyarılar (1.9)
  static const backupPhotos = 'backup.photos'; // fotoğraf yedeği (1.8)
  static const syncFolder = 'sync.folder'; // klasör eşitleme (6.1)
  static const pointerShow = 'pointer.show'; // sunum işaretçisi (1.7.1)
  static const appLaunch = 'app.launch';
  static const windowControl = 'window.control';
  // Pano (Faz 11, §5.13).
  static const clipboardRead = 'clipboard.read';
  static const clipboardWrite = 'clipboard.write';
  static const clipboardImageRead = 'clipboard.imageRead';
  static const clipboardImageWrite = 'clipboard.imageWrite';
  // Bildirim yansıtma (Faz 12, §5.14; yalnız Android).
  static const notificationRead = 'notification.read';
  static const gamepadControl = 'gamepad.control';
  static const callIncoming =
      'call.incoming'; // gelen arama (2.3, yalnız Android)
  // Telefon kamerası (2.4, §5.16; yalnız Android).
  static const cameraStream = 'camera.stream';
}

enum CapabilityState {
  available,
  noSession,

  /// Android: gereken izin verilmemiş (telefonda verilebilir).
  noPermission,

  /// Bluetooth bağlantısında kullanılamaz; Wi-Fi gerekir (ADR-0042).
  needsNetwork,

  /// Bu cihazda kilitli (ADR-0109). Karşı taraf değil, uygulama koyar.
  locked,
  unsupported;

  /// Tanınmayan değer [unsupported] sayılır.
  static CapabilityState parse(Object? v) => switch (v) {
    'available' => available,
    'no_session' => noSession,
    'no_permission' => noPermission,
    'transport_unsupported' => needsNetwork,
    _ => unsupported,
  };
}

class Capabilities {
  const Capabilities({
    required this.states,
    required this.sessionActive,
    this.user,
    this.permissions,
    this.bluetooth = false,
    this.guest = false,
  });

  factory Capabilities.fromJson(Object? json) {
    final m = asObject(json, 'yetenekler');
    final caps = asObject(m['capabilities'], 'capabilities');
    final session = asObject(m['session'], 'session');
    final perms = m['permissions'];
    return Capabilities(
      states: {
        for (final e in caps.entries) e.key: CapabilityState.parse(e.value),
      },
      sessionActive: _bool(session, 'active'),
      user: _opt<String>(session, 'user'),
      permissions: perms == null ? null : AgentPermissions.fromJson(perms),
      bluetooth: m['transport'] == 'bluetooth',
      guest: m['guest'] == true,
    );
  }

  final Map<String, CapabilityState> states;
  final bool sessionActive;
  final String? user;

  /// Bu bağlantı Bluetooth'tan mı yürüyor (ADR-0042).
  final bool bluetooth;

  /// Bu bağlantı misafirindir: yalnız ekran izlenir (ADR-0097).
  final bool guest;

  /// Android ajanının izinleri; Windows ajanında null.
  final AgentPermissions? permissions;

  /// [caps]'in desteklenenleri kilitli.
  Capabilities withLocked(Set<String> caps) => caps.isEmpty
      ? this
      : Capabilities(
          states: {
            for (final e in states.entries)
              e.key:
                  caps.contains(e.key) && e.value != CapabilityState.unsupported
                  ? CapabilityState.locked
                  : e.value,
          },
          sessionActive: sessionActive,
          user: user,
          permissions: permissions,
          bluetooth: bluetooth,
          guest: guest,
        );

  CapabilityState of(String name) =>
      states[name] ?? CapabilityState.unsupported;
}

/// Android ajanının izinleri (§5.2 `permissions`); bilinmeyen değer verilmemiş sayılır.
class AgentPermissions {
  const AgentPermissions({
    required this.accessibility,
    required this.allFiles,
    required this.notificationPolicy,
    required this.batteryOptimization,
    required this.notifications,
  });

  factory AgentPermissions.fromJson(Object? json) {
    final m = asObject(json, 'permissions');
    bool g(String k) => m[k] == 'granted';
    return AgentPermissions(
      accessibility: g('accessibility'),
      allFiles: g('allFiles'),
      notificationPolicy: g('notificationPolicy'),
      batteryOptimization: g('batteryOptimization'),
      notifications: g('notifications'),
    );
  }

  final bool accessibility;
  final bool allFiles;
  final bool notificationPolicy;
  final bool batteryOptimization;
  final bool notifications;
}

class CpuInfo {
  const CpuInfo(this.model, this.cores, this.percent);
  final String model;
  final int cores;

  /// Android'de null (toplam CPU kullanımı alınamaz); kumanda "—" gösterir.
  final double? percent;
}

class MemoryInfo {
  const MemoryInfo(this.totalBytes, this.usedBytes);
  final int totalBytes;
  final int usedBytes;
}

class DiskInfo {
  const DiskInfo(this.mount, this.label, this.totalBytes, this.freeBytes);
  final String mount;
  final String label;
  final int totalBytes;
  final int freeBytes;
}

class NetInfo {
  const NetInfo(this.name, this.ipv4, this.rxBytesPerSec, this.txBytesPerSec);
  final String name;
  final List<String> ipv4;
  final int rxBytesPerSec;
  final int txBytesPerSec;
}

class BatteryInfo {
  const BatteryInfo(
    this.percent,
    this.charging, {
    this.temperatureC,
    this.health,
  });
  final int percent;
  final bool charging;

  /// Yalnız Android.
  final double? temperatureC;

  /// Yalnız Android: `good|overheat|dead|over_voltage|cold|unknown`.
  final String? health;
}

class SystemInfo {
  const SystemInfo({
    required this.hostname,
    required this.osVersion,
    required this.uptime,
    required this.cpu,
    required this.memory,
    required this.disks,
    required this.network,
    this.battery,
    this.activeWindow,
    this.model,
  });

  factory SystemInfo.fromJson(Object? json) {
    final m = asObject(json, 'system.info');
    final cpu = asObject(m['cpu'], 'cpu');
    final mem = asObject(m['memory'], 'memory');
    final bat = m['battery'] == null ? null : asObject(m['battery'], 'battery');
    return SystemInfo(
      hostname: _str(m, 'hostname'),
      osVersion: _str(m, 'osVersion'),
      uptime: Duration(seconds: _int(m, 'uptimeSeconds')),
      cpu: CpuInfo(
        _str(cpu, 'model'),
        _int(cpu, 'cores'),
        _opt<num>(cpu, 'percent')?.toDouble(),
      ),
      memory: MemoryInfo(_int(mem, 'totalBytes'), _int(mem, 'usedBytes')),
      disks: _list(m, 'disks', (e) {
        final d = asObject(e, 'disk');
        return DiskInfo(
          _str(d, 'mount'),
          _str(d, 'label'),
          _int(d, 'totalBytes'),
          _int(d, 'freeBytes'),
        );
      }),
      network: _list(m, 'network', (e) {
        final n = asObject(e, 'network');
        return NetInfo(
          _str(n, 'name'),
          _list(n, 'ipv4', (ip) {
            if (ip is String) return ip;
            throw const RcProtocolMismatchException('ipv4 metin değil');
          }),
          _int(n, 'rxBytesPerSec'),
          _int(n, 'txBytesPerSec'),
        );
      }),
      battery: bat == null
          ? null
          : BatteryInfo(
              _int(bat, 'percent'),
              _bool(bat, 'charging'),
              temperatureC: _opt<num>(bat, 'temperatureC')?.toDouble(),
              health: _opt<String>(bat, 'health'),
            ),
      activeWindow: _opt<String>(m, 'activeWindow'),
      model: _opt<String>(m, 'model'),
    );
  }

  final String hostname;
  final String osVersion;
  final Duration uptime;
  final CpuInfo cpu;
  final MemoryInfo memory;
  final List<DiskInfo> disks;
  final List<NetInfo> network;
  final BatteryInfo? battery;
  final String? activeWindow;

  /// Cihaz modeli (Android `"<üretici> <model>"`); Windows'ta null.
  final String? model;
}

class ProcessInfo {
  const ProcessInfo({
    required this.pid,
    required this.name,
    required this.cpuPercent,
    required this.memoryBytes,
    required this.sessionId,
  });

  factory ProcessInfo.fromJson(Object? json) {
    final m = asObject(json, 'process');
    return ProcessInfo(
      pid: _int(m, 'pid'),
      name: _str(m, 'name'),
      cpuPercent: _num(m, 'cpuPercent'),
      memoryBytes: _int(m, 'memoryBytes'),
      sessionId: _int(m, 'sessionId'),
    );
  }

  final int pid;
  final String name;
  final double cpuPercent;
  final int memoryBytes;
  final int sessionId;
}

class AudioState {
  const AudioState(this.volume, this.muted);

  factory AudioState.fromJson(Object? json) {
    final m = asObject(json, 'audio');
    return AudioState(_int(m, 'volume'), _bool(m, 'muted'));
  }

  final int volume;
  final bool muted;
}

/// Oynatma durumu; tanınmayan değer [stopped] sayılır.
enum MediaStatus {
  playing,
  paused,
  stopped;

  static MediaStatus parse(Object? v) => switch (v) {
    'playing' => playing,
    'paused' => paused,
    _ => stopped,
  };
}

/// `media.control` işlemleri; [name] protokoldeki `action` değeridir.
enum MediaAction { play, pause, next, previous, seek }

/// Oynatıcının o an kabul ettiği işlemler.
class PlayerControls {
  const PlayerControls({
    this.play = false,
    this.pause = false,
    this.next = false,
    this.previous = false,
    this.seek = false,
  });

  factory PlayerControls.fromJson(Object? json) {
    final m = asObject(json, 'controls');
    return PlayerControls(
      play: m['play'] == true,
      pause: m['pause'] == true,
      next: m['next'] == true,
      previous: m['previous'] == true,
      seek: m['seek'] == true,
    );
  }

  final bool play;
  final bool pause;
  final bool next;
  final bool previous;
  final bool seek;
}

/// Bilgisayarda çalan medya (`media.get`). [active] false ise öteki alanlar boştur.
class NowPlaying {
  const NowPlaying({
    this.active = true,
    this.title = '',
    this.artist = '',
    this.album = '',
    this.status = MediaStatus.stopped,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.controls = const PlayerControls(),
    this.art,
  });

  factory NowPlaying.fromJson(Object? json) {
    final m = asObject(json, 'media.get');
    if (!_bool(m, 'active')) return const NowPlaying(active: false);
    String text(String k) => m[k] is String ? m[k]! as String : '';
    final art = text('art');
    return NowPlaying(
      title: text('title'),
      artist: text('artist'),
      album: text('album'),
      status: MediaStatus.parse(m['status']),
      position: Duration(milliseconds: _int(m, 'positionMs')),
      duration: Duration(milliseconds: _int(m, 'durationMs')),
      controls: PlayerControls.fromJson(m['controls']),
      art: art.isEmpty ? null : art,
    );
  }

  final bool active;
  final String title;
  final String artist;
  final String album;
  final MediaStatus status;
  final Duration position;

  /// Sıfırsa bilinmiyor (ör. canlı yayın).
  final Duration duration;
  final PlayerControls controls;

  /// Kapağın kimliği (`media.art`); kapak yoksa null.
  final String? art;

  bool sameTrack(NowPlaying o) =>
      title == o.title && artist == o.artist && album == o.album;
}

enum PowerAction { shutdown, restart }

class PowerPending {
  const PowerPending(this.action, this.at);
  final PowerAction action;
  final DateTime at;
}

/// Medya tuşları; [name] protokoldeki `key` değeridir.
enum MediaKey { playPause, next, previous, stop }

/// `android.globalAction` eylemleri; [name] protokoldeki `action` değeridir.
enum GlobalAction {
  back,
  home,
  recents,
  notifications,
  quickSettings,
  powerDialog,
  lockScreen,
}

/// Android ses akışları; [name] protokoldeki `stream` değeridir.
enum AudioStream { media, ring, notification, alarm, call }

class StreamVolume {
  const StreamVolume(this.stream, this.volume);
  final AudioStream stream;
  final int volume;

  /// `{stream, volume}`; tanınmayan akış null.
  static StreamVolume? tryFromJson(Object? json) {
    final m = asObject(json, 'stream');
    final s = AudioStream.values
        .where((a) => a.name == m['stream'])
        .firstOrNull;
    return s == null ? null : StreamVolume(s, _int(m, 'volume'));
  }

  /// `audio.streams` sonucu; kumandanın tanımadığı akışlar atlanır.
  static List<StreamVolume> listFromJson(Object? json) => [
    for (final e in _list(asObject(json, 'audio.streams'), 'streams', (e) => e))
      ?tryFromJson(e),
  ];
}

/// Zil kipi; [name] protokoldeki `mode` değeridir.
enum RingerMode {
  normal,
  vibrate,
  silent;

  /// `{mode}`; bilinmeyen kip [RcProtocolMismatchException].
  static RingerMode fromJson(Object? json) {
    final v = asObject(json, 'ringer')['mode'];
    return RingerMode.values.firstWhere(
      (m) => m.name == v,
      orElse: () => throw RcProtocolMismatchException('mode: $v'),
    );
  }
}
