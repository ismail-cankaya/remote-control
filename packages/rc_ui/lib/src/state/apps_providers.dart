import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import 'agent_session.dart';
import 'app_prefs.dart';
import 'bluetooth_link.dart';
import 'panel_providers.dart';
import 'poll.dart';
import 'reconnect.dart';

const kWindowsInterval = Duration(seconds: 3);

/// PC tararken listenin yeniden sorulma aralığı.
const kAppScanInterval = Duration(seconds: 1);

/// Bir cihazda sabitlenebilen uygulama sayısı.
const kMaxPinnedApps = 24;

/// Açık pencereler; yalnız görünürken yoklanır.
final windowsProvider = StreamProvider.autoDispose
    .family<List<WindowInfo>, String>((ref, deviceId) {
      final s = ref.watch(agentSessionProvider(deviceId)).value;
      if (s == null || ref.watch(linkStatusProvider(deviceId)).reconnecting) {
        return const Stream.empty();
      }
      return pollWhileVisible(ref, kWindowsInterval, s.windows);
    }, retry: (_, _) => null);

/// Yüklü uygulamalar, ada göre sıralı. PC tararken önceki liste görünür kalır ve
/// [kAppScanInterval] aralıkla yeniden sorulur.
class AppsNotifier extends AsyncNotifier<AppList> {
  AppsNotifier(this.deviceId);
  final String deviceId;
  Timer? _timer;
  late AgentSession _session;

  /// Yeni istek eskisinin geç gelen yanıtını geçersiz kılar.
  var _round = 0;

  @override
  Future<AppList> build() async {
    ref.onDispose(() {
      _round++;
      _timer?.cancel();
    });
    final round = ++_round;
    _session = await ref.watch(agentSessionProvider(deviceId).future);
    return _load(round, refresh: false);
  }

  Future<AppList> _load(int round, {required bool refresh}) async {
    final l = await _session.apps(refresh: refresh);
    final sorted = AppList(
      [...l.apps]..sort((a, b) => compareTurkish(a.name, b.name)),
      ready: l.ready,
    );
    if (round == _round && !l.ready) {
      _timer?.cancel();
      _timer = Timer(kAppScanInterval, () => _update(round, refresh: false));
    }
    return sorted;
  }

  Future<void> _update(int round, {required bool refresh}) async {
    final next = await AsyncValue.guard(() => _load(round, refresh: refresh));
    if (round != _round) return;
    final old = state.value?.apps ?? const [];
    // Yenileme başarısızsa eldeki liste kalır.
    state = next.hasError && old.isNotEmpty
        ? AsyncData(AppList(old, ready: true))
        : next;
  }

  /// PC'ye yeniden taratır.
  Future<void> refresh() async {
    if (!state.hasValue && !state.hasError) return; // ilk yükleme sürüyor
    _timer?.cancel();
    final round = ++_round;
    if (state.value case final v?) {
      state = AsyncData(AppList(v.apps, ready: false));
    }
    await _update(round, refresh: true);
  }
}

final appsProvider = AsyncNotifierProvider.autoDispose
    .family<AppsNotifier, AppList, String>(
      AppsNotifier.new,
      retry: (_, _) => null,
    );

/// Uygulama simgeleri (kimlik → PNG; null: simgesi yok). Yalnız görünen satırlar ister;
/// istekler parça parça ve sırayla gider.
class AppIconsNotifier extends Notifier<Map<String, Uint8List?>> {
  AppIconsNotifier(this.deviceId);
  final String deviceId;

  static const _retryDelay = Duration(seconds: 5);
  static const _maxFailures = 3;

  /// Görünen satırların kimlikleri ve kaç satırda oldukları; son istenen sondadır ve önce
  /// gider (hızlı kaydırınca görünenler beklemesin).
  final _wanted = <String, int>{};
  final _missed = <String, int>{};
  var _busy = false;
  var _failures = 0;
  Timer? _timer;
  AgentSession? _session;

  @override
  Map<String, Uint8List?> build() {
    ref.onDispose(() => _timer?.cancel());
    final s = ref.watch(agentSessionProvider(deviceId)).value;
    final old = stateOrNull ?? const {};
    if (identical(s, _session)) return old;
    _session = s;
    return _forgetMissing(old);
  }

  /// "Simgesi yok" kayıtlarını unutur; görünenler yeniden istenir.
  Map<String, Uint8List?> _forgetMissing(Map<String, Uint8List?> old) {
    _missed.clear();
    _failures = 0;
    _start();
    return {
      for (final e in old.entries)
        if (e.value != null) e.key: e.value,
    };
  }

  void retry() => state = _forgetMissing(state);

  /// Satır göründü; [cancel] ile eşlenir.
  void request(String id) {
    _wanted[id] = (_wanted.remove(id) ?? 0) + 1;
    if (!state.containsKey(id)) _start();
  }

  /// Satır ekrandan çıktı; başka satır da göstermiyorsa istenmez.
  void cancel(String id) {
    final n = (_wanted[id] ?? 0) - 1;
    if (n > 0) {
      _wanted[id] = n;
    } else {
      _wanted.remove(id);
    }
  }

  void _start() {
    // Bluetooth yavaştır: simgeler istenmez, harfli kutu kalır (ADR-0042 §7).
    if (_busy || ref.read(linkPathProvider(deviceId)) == LinkPath.bluetooth) {
      return;
    }
    _busy = true;
    scheduleMicrotask(_pump);
  }

  Future<void> _pump() async {
    try {
      while (ref.mounted) {
        final s = _session;
        final ids = [
          for (final id in _wanted.keys.toList().reversed)
            if (!state.containsKey(id)) id,
        ].take(PcControl.maxIconIds).toList();
        if (s == null || ids.isEmpty || _failures >= _maxFailures) return;
        final Map<String, Uint8List?> got;
        try {
          got = await s.appIcons(ids);
        } catch (_) {
          if (!ref.mounted) return;
          // Oturum değiştiyse yenisiyle hemen, yoksa biraz sonra yeniden.
          if (!identical(s, _session)) continue;
          if (++_failures < _maxFailures) {
            _timer?.cancel();
            _timer = Timer(_retryDelay, _start);
          }
          return;
        }
        if (!ref.mounted) return;
        if (!identical(s, _session)) continue;
        _failures = 0;
        final next = {...state};
        for (final id in ids) {
          if (got.containsKey(id)) {
            next[id] = got[id];
            continue;
          }
          // Süre ya da boyut yetmedi: bir kez daha istenir, sonra simgesiz kalır.
          final n = _missed[id] = (_missed[id] ?? 0) + 1;
          if (n >= 2) next[id] = null;
        }
        state = next;
      }
    } finally {
      _busy = false;
    }
  }
}

final appIconsProvider = NotifierProvider.autoDispose
    .family<AppIconsNotifier, Map<String, Uint8List?>, String>(
      AppIconsNotifier.new,
    );

/// Son açma istekleri: aynı uygulama art arda dokununca iki kez açılmaz.
class LaunchGuard {
  static const _hold = Duration(seconds: 2);
  final _running = <String>{};
  final _last = <String, DateTime>{};

  /// false: açma sürüyor ya da az önce yapıldı.
  bool begin(String key) {
    final t = _last[key];
    if (_running.contains(key) ||
        t != null && DateTime.now().difference(t) < _hold) {
      return false;
    }
    _running.add(key);
    return true;
  }

  void end(String key, {required bool ok}) {
    _running.remove(key);
    if (ok) _last[key] = DateTime.now();
  }
}

final launchGuardProvider = Provider<LaunchGuard>((ref) => LaunchGuard());

/// Sabitlenmiş ve hâlâ yüklü uygulamalar, sabitleme sırasıyla.
List<AppInfo> pinnedOf(AppPrefs prefs, String deviceId, List<AppInfo> apps) {
  final byId = {for (final a in apps) a.id: a};
  return [
    for (final id in prefs.pinnedApps[deviceId] ?? const <String>[]) ?byId[id],
  ];
}

const _alphabet = 'abcçdefgğhıijklmnoöpqrsştuüvwxyz';

/// Türkçe alfabeye göre, büyük/küçük harf ayırmadan karşılaştırır.
int compareTurkish(String a, String b) {
  final x = _lower(a), y = _lower(b);
  for (var i = 0; i < x.length && i < y.length; i++) {
    if (x[i] == y[i]) continue;
    final p = _alphabet.indexOf(x[i]), q = _alphabet.indexOf(y[i]);
    // Harf olmayan (sayı, imler) önce gelir.
    if (p >= 0 && q >= 0) return p.compareTo(q);
    if (p >= 0 || q >= 0) return p >= 0 ? 1 : -1;
    return x.codeUnitAt(i).compareTo(y.codeUnitAt(i));
  }
  final c = x.length.compareTo(y.length);
  return c != 0 ? c : a.compareTo(b);
}

String _lower(String s) =>
    s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();
