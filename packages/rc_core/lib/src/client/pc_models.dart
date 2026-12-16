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
  static const fsRead = 'fs.read';
  static const fsWrite = 'fs.write';
  static const fsRecycle = 'fs.recycle';
  // Android ajanı (ADR-0025).
  static const androidGlobalAction = 'android.globalAction';
  static const audioStreams = 'audio.streams';
  static const audioRinger = 'audio.ringer';
}

enum CapabilityState {
  available,
  noSession,

  /// Android: gereken izin verilmemiş (telefonda verilebilir).
  noPermission,
  unsupported;

  /// Tanınmayan değer [unsupported] sayılır.
  static CapabilityState parse(Object? v) => switch (v) {
    'available' => available,
    'no_session' => noSession,
    'no_permission' => noPermission,
    _ => unsupported,
  };
}

class Capabilities {
  const Capabilities({
    required this.states,
    required this.sessionActive,
    this.user,
  });

  factory Capabilities.fromJson(Object? json) {
    final m = asObject(json, 'yetenekler');
    final caps = asObject(m['capabilities'], 'capabilities');
    final session = asObject(m['session'], 'session');
    return Capabilities(
      states: {
        for (final e in caps.entries) e.key: CapabilityState.parse(e.value),
      },
      sessionActive: _bool(session, 'active'),
      user: _opt<String>(session, 'user'),
    );
  }

  final Map<String, CapabilityState> states;
  final bool sessionActive;
  final String? user;

  CapabilityState of(String name) =>
      states[name] ?? CapabilityState.unsupported;
}

class CpuInfo {
  const CpuInfo(this.model, this.cores, this.percent);
  final String model;
  final int cores;
  final double percent;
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
  const BatteryInfo(this.percent, this.charging);
  final int percent;
  final bool charging;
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
        _num(cpu, 'percent'),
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
          : BatteryInfo(_int(bat, 'percent'), _bool(bat, 'charging')),
      activeWindow: _opt<String>(m, 'activeWindow'),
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

enum PowerAction { shutdown, restart }

class PowerPending {
  const PowerPending(this.action, this.at);
  final PowerAction action;
  final DateTime at;
}

/// Medya tuşları; [name] protokoldeki `key` değeridir.
enum MediaKey { playPause, next, previous, stop }
