import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../screens/this_device/admin_gateway.dart';
import 'elevation.dart';
import 'panel_providers.dart';

/// Yalnız Windows servisi: bu bilgisayarın ayar kilidi (ADR-0105).
abstract class LockGateway {
  LocalLockApi get lock;
}

/// [deviceId]'deki bilgisayarın ya da bu bilgisayarın (null) kilidi; desteklenmiyorsa null.
class DeviceLockNotifier extends AsyncNotifier<DeviceLock?> {
  DeviceLockNotifier(this.deviceId);
  final String? deviceId;

  LockApi? _api;

  Future<LockApi?> _find() async {
    if (deviceId case final id?) {
      final ok = ref.watch(
        capabilitiesProvider(id).select(
          (c) => c.value?.of(Cap.lockSettings) == CapabilityState.available,
        ),
      );
      return ok
          ? (await ref.watch(agentSessionProvider(id).future)).lockApi
          : null;
    }
    final gw = await ref.watch(adminGatewayProvider.future);
    return gw is LockGateway ? (gw as LockGateway).lock : null;
  }

  @override
  Future<DeviceLock?> build() async {
    final api = _api = await _find();
    if (api == null) return null;
    final sub = api.changes.listen(
      (_) => ref.invalidateSelf(),
      onError: (Object _) {},
    );
    ref.onDispose(sub.cancel);
    try {
      return await api.get();
    } on RcRemoteException {
      return null; // eski servis ya da açılamayan veritabanı
    }
  }

  Future<void> _run(Future<DeviceLock> Function(LockApi api) f) async {
    final api = _api;
    if (api == null) throw const RcConnectionClosedException();
    final next = await f(api);
    if (ref.mounted) state = AsyncData(next);
  }

  Future<void> set(Set<String> sids, {Set<LockFunction>? functions}) =>
      _run((a) => (a as RemoteLockApi).set(sids, functions: functions));
  Future<void> cancel() => _run((a) => (a as RemoteLockApi).cancel());
  Future<void> permit(bool allow) =>
      _run((a) => (a as RemoteLockApi).permit(allow));
  Future<void> manager(String id, bool on) =>
      _run((a) => (a as RemoteLockApi).manager(id, on));

  /// Yeni kurtarma kodu.
  Future<String> code() async {
    var code = '';
    await _run((a) async {
      final (l, c) = await (a as RemoteLockApi).code();
      code = c;
      return l;
    });
    return code;
  }

  Future<void> ask() => _run((a) => (a as LocalLockApi).ask());
  Future<void> remove() => _run((a) => a.remove());
  Future<void> answer(bool approve, {String? password}) =>
      _run((a) => (a as LocalLockApi).answer(approve, password: password));
  Future<void> setParentPassword(
    String password, {
    required String account,
    required String windowsPassword,
  }) async {
    final api = _api;
    if (api is! LocalLockApi) throw const RcConnectionClosedException();
    await api.setParentPassword(
      password,
      account: account,
      windowsPassword: windowsPassword,
    );
  }
}

/// Bu cihazın uygulamasında şu an kapalı işlevler (ADR-0109). Ebeveyn parolasıyla açılan Yönetici
/// Modu hepsini açar.
final lockedFunctionsProvider = Provider.autoDispose<Set<LockFunction>>((ref) {
  final closed = ref.watch(
    deviceLockProvider(null).select((l) => l.value?.closed ?? const {}),
  );
  if (closed.isEmpty) return const {};
  final admin = ref.watch(
    elevationProvider(null).select((s) => s?.active == true),
  );
  return admin ? const {} : closed;
});

final deviceLockProvider = AsyncNotifierProvider.autoDispose
    .family<DeviceLockNotifier, DeviceLock?, String?>(
      DeviceLockNotifier.new,
      retry: (_, _) => null,
    );
