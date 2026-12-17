import 'connection.dart';
import 'errors.dart';
import 'pc_models.dart';

/// Ajanın cihaz kontrol metotları (protocol/README.md §5.2–5.7, §5.9): Windows ve Android.
/// Eşleşmiş bir [RcConnection] üzerinde çalışır.
class PcControl {
  PcControl(this._c);

  final RcConnection _c;

  static const maxDelaySeconds = 600;

  Future<Map<String, Object?>> _call(
    String method, [
    Map<String, Object?> params = const {},
  ]) async => asObject(await _c.request(method, params), method);

  Future<Capabilities> capabilities() async =>
      Capabilities.fromJson(await _call('device.capabilities'));

  /// Oturum açılıp kapanınca ajanın gönderdiği güncel yetenekler.
  Stream<Capabilities> get capabilityChanges => _c.events
      .where((e) => e.event == 'device.capabilitiesChanged')
      .map((e) => Capabilities.fromJson(e.data));

  Future<DateTime> shutdown({int delaySeconds = 0, bool force = false}) =>
      _schedule('power.shutdown', delaySeconds, force);

  Future<DateTime> restart({int delaySeconds = 0, bool force = false}) =>
      _schedule('power.restart', delaySeconds, force);

  Future<DateTime> _schedule(String method, int delay, bool force) async {
    if (delay < 0 || delay > maxDelaySeconds) {
      throw ArgumentError.value(delay, 'delaySeconds', '0-600 olmalı');
    }
    final r = await _call(method, {'delaySeconds': delay, 'force': force});
    return parseTime(r['scheduledAt'], 'scheduledAt');
  }

  Future<bool> cancelPower() async {
    final v = (await _call('power.cancel'))['cancelled'];
    if (v is bool) return v;
    throw const RcProtocolMismatchException('cancelled bool değil');
  }

  Future<PowerPending?> powerState() async {
    final p = (await _call('power.state'))['pending'];
    if (p == null) return null;
    final m = asObject(p, 'pending');
    final action = switch (m['action']) {
      'shutdown' => PowerAction.shutdown,
      'restart' => PowerAction.restart,
      _ => throw const RcProtocolMismatchException('pending.action'),
    };
    return PowerPending(action, parseTime(m['at'], 'pending.at'));
  }

  Future<void> sleep() => _call('power.sleep');
  Future<void> hibernate() => _call('power.hibernate');
  Future<void> logoff({bool force = false}) =>
      _call('power.logoff', {'force': force});
  Future<void> lock() => _call('power.lock');

  Future<SystemInfo> systemInfo() async =>
      SystemInfo.fromJson(await _call('system.info'));

  Future<List<ProcessInfo>> processes() async {
    final list = (await _call('process.list'))['processes'];
    if (list is! List) {
      throw const RcProtocolMismatchException('processes liste değil');
    }
    return [for (final p in list) ProcessInfo.fromJson(p)];
  }

  /// [name] listede görülen addır: verilirse ajan, PID başka bir işleme
  /// geçmişse sonlandırmaz (`invalid_params`).
  Future<void> killProcess(int pid, {String? name}) =>
      _call('process.kill', {'pid': pid, 'name': ?name});

  Future<AudioState> audio() async =>
      AudioState.fromJson(await _call('audio.get'));

  Future<AudioState> setVolume(int volume) async {
    if (volume < 0 || volume > 100) {
      throw ArgumentError.value(volume, 'volume', '0-100 olmalı');
    }
    return AudioState.fromJson(await _call('audio.set', {'volume': volume}));
  }

  Future<AudioState> setMuted(bool muted) async =>
      AudioState.fromJson(await _call('audio.mute', {'muted': muted}));

  Future<void> mediaKey(MediaKey key) =>
      _call('audio.mediaKey', {'key': key.name});

  /// Android: erişilebilirlik ile sistem eylemi (izin yoksa `permission_denied`, `reason: accessibility`).
  Future<void> globalAction(GlobalAction a) =>
      _call('android.globalAction', {'action': a.name});

  Future<List<StreamVolume>> audioStreams() async =>
      StreamVolume.listFromJson(await _call('audio.streams'));

  /// Akışı ayarlar ve güncel listeyi döner (ayarlanan akış ajanın yuvarladığı gerçek değerle).
  Future<List<StreamVolume>> setStream(AudioStream s, int volume) async {
    if (volume < 0 || volume > 100) {
      throw ArgumentError.value(volume, 'volume', '0-100 olmalı');
    }
    final set = StreamVolume.tryFromJson(
      await _call('audio.setStream', {'stream': s.name, 'volume': volume}),
    );
    return [
      for (final v in await audioStreams())
        v.stream == s && set != null ? set : v,
    ];
  }

  Future<RingerMode> ringerMode() async =>
      RingerMode.fromJson(await _call('audio.ringerMode'));

  /// `silent` ve "Rahatsız Etmeyin" izni yok → `permission_denied`, `reason: notification_policy`.
  Future<RingerMode> setRingerMode(RingerMode m) async =>
      RingerMode.fromJson(await _call('audio.setRingerMode', {'mode': m.name}));
}
