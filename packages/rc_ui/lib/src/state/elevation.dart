import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../screens/this_device/admin_gateway.dart';
import 'panel_providers.dart';

/// Bir cihazın ([deviceId]) ya da bu bilgisayarın (null) Yönetici Modu. Durum null ise
/// desteklenmiyor ya da henüz okunmadı. Kalan süre yerelde sayılır; bitişi karşı taraf bildirir.
class ElevationNotifier extends Notifier<ElevationStatus?> {
  ElevationNotifier(this.deviceId);
  final String? deviceId;

  static const touchEvery = Duration(seconds: 20);

  ElevationApi? _api;
  ElevationApi? get api => _api;
  Timer? _tick;
  DateTime? _touched;

  ElevationApi? _find() {
    if (deviceId case final id?) {
      final ok = ref.watch(
        capabilitiesProvider(id).select(
          (c) => c.value?.of(Cap.adminElevation) == CapabilityState.available,
        ),
      );
      final s = ref.watch(agentSessionProvider(id)).value;
      return ok ? s?.elevation : null;
    }
    final gw = ref.watch(adminGatewayProvider).value;
    return gw is ElevationGateway ? (gw as ElevationGateway).elevation : null;
  }

  @override
  ElevationStatus? build() {
    final api = _api = _find();
    _touched = null;
    if (api == null) return null;
    var live = true;
    var gotEvent = false;
    final sub = api.changes.listen((s) {
      gotEvent = true;
      _set(s);
    }, onError: (Object _) {});
    ref.onDispose(() {
      live = false;
      _tick?.cancel();
      sub.cancel();
    });
    unawaited(() async {
      try {
        final s = await api.status();
        if (live && !gotEvent) _set(s);
      } catch (_) {} // eski sürüm: satır gösterilmez
    }());
    return null;
  }

  void _set(ElevationStatus s) {
    if (!ref.mounted) return;
    _tick?.cancel();
    state = s;
    if (!s.active) return;
    final clock = Stopwatch()..start();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      final left = s.remaining - clock.elapsed;
      state = s.withRemaining(left.isNegative ? Duration.zero : left);
    });
  }

  /// Kullanıcı sayfada bir şey yaptı. Karşıya en sık [touchEvery]'de bir gider.
  void touch() {
    final api = _api;
    final now = DateTime.now();
    if (api == null || state?.active != true) return;
    if (_touched case final t? when now.difference(t).abs() < touchEvery) {
      return;
    }
    _touched = now;
    unawaited(() async {
      try {
        final s = await api.touch();
        if (identical(api, _api)) _set(s);
      } catch (_) {}
    }());
  }

  Future<void> end() async {
    final api = _api;
    if (api == null) return;
    final s = await api.end();
    if (identical(api, _api)) _set(s);
  }
}

final elevationProvider = NotifierProvider.autoDispose
    .family<ElevationNotifier, ElevationStatus?, String?>(
      ElevationNotifier.new,
    );
