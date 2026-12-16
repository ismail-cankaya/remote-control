import 'package:rc_core/rc_core.dart';

/// Eşleşmiş bir ajanla açık bağlantı (cihaz paneli açıkken yaşar).
abstract class AgentSession {
  /// Bağlantı açılırken alınan `device.info`.
  DeviceInfo get info;

  /// Bağlantı kapanınca tamamlanır.
  Future<void> get done;

  Future<Capabilities> capabilities();
  Stream<Capabilities> get capabilityChanges;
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
  Future<AudioState> audio();
  Future<AudioState> setVolume(int volume);
  Future<AudioState> setMuted(bool muted);
  Future<void> mediaKey(MediaKey key);

  // Dosyalar (protocol/README.md §5.8)
  Future<FsRoots> fsRoots();
  Future<FsListing> fsList(String path, {bool showHidden = false});
  Future<void> fsMkdir(String path);
  Future<String> fsRename(String path, String newName);

  /// Geri Dönüşüm Kutusu'na ([permanent] false) veya kalıcı siler; oturum
  /// yoksa geri dönüşüm [RcNoSessionException] verir.
  Future<List<DeleteResult>> fsDelete(
    List<String> paths, {
    bool permanent = false,
  });
  String fsJoin(String dir, String name);
  Future<void> close();
}

/// `rc_core` bağlantısı üzerinde gerçek uygulama.
class RcAgentSession implements AgentSession {
  RcAgentSession(this._c, this.info) : _pc = PcControl(_c), _fs = FsClient(_c);

  final RcConnection _c;
  final PcControl _pc;
  final FsClient _fs;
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
  Future<AudioState> audio() => _pc.audio();
  @override
  Future<AudioState> setVolume(int volume) => _pc.setVolume(volume);
  @override
  Future<AudioState> setMuted(bool muted) => _pc.setMuted(muted);
  @override
  Future<void> mediaKey(MediaKey key) => _pc.mediaKey(key);
  @override
  Future<FsRoots> fsRoots() => _fs.roots();
  @override
  Future<FsListing> fsList(String path, {bool showHidden = false}) =>
      _fs.list(path, showHidden: showHidden);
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
  Future<void> close() => _c.close();
}
