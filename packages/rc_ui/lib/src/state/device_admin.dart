import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../screens/this_device/admin_gateway.dart';
import 'elevation.dart';
import 'panel_providers.dart';

/// Eşleşmiş bilgisayarın uzaktan yönetimi (ADR-0065).
abstract interface class DeviceAdmin implements AutomationGateway {
  Stream<RcEvent> get events;
  Future<AgentSettings> settings();
  Future<AgentSettings> change({
    bool? allowClipboard,
    bool? allowBluetooth,
    int? elevationIdleMinutes,
  });
  Future<List<PairedClient>> listDevices();
  Future<void> revoke(String clientId);
}

class RcDeviceAdmin extends RemoteAdminClient implements DeviceAdmin {
  RcDeviceAdmin(super.request, super.events);
}

/// Karşı bilgisayar uzaktan ayar destekliyorsa yönetimi; yoksa null.
final deviceAdminProvider = FutureProvider.autoDispose
    .family<DeviceAdmin?, String>((ref, id) async {
      final ok = ref.watch(
        capabilitiesProvider(id).select(
          (c) => c.value?.of(Cap.adminRemote) == CapabilityState.available,
        ),
      );
      if (!ok) return null;
      return (await ref.watch(agentSessionProvider(id).future)).admin;
    }, retry: (_, _) => null);

/// Yönetici Modu açıkken yönetim; kapalıyken null (listeler okunamaz).
final elevatedAdminProvider = FutureProvider.autoDispose
    .family<DeviceAdmin?, String>((ref, id) async {
      final active = ref.watch(
        elevationProvider(id).select((s) => s?.active == true),
      );
      final admin = await ref.watch(deviceAdminProvider(id).future);
      return active ? admin : null;
    }, retry: (_, _) => null);

/// [c] değişikliği olunca [then] çalışır.
void onAdminChange(
  Ref ref,
  Stream<RcEvent> events,
  AdminChange c,
  void Function(RcEvent e) then,
) {
  final sub = events
      .where((e) => e.event == c.event)
      .listen(then, onError: (Object _) {});
  ref.onDispose(sub.cancel);
}

/// Karşı bilgisayarın ayarları; her değişiklikte yenilenir.
class DeviceSettingsNotifier extends AsyncNotifier<AgentSettings?> {
  DeviceSettingsNotifier(this.deviceId);
  final String deviceId;

  @override
  Future<AgentSettings?> build() async {
    final admin = await ref.watch(deviceAdminProvider(deviceId).future);
    if (admin == null) return null;
    AgentSettings? newer; // okuma sürerken gelen olay daha yenidir
    onAdminChange(ref, admin.events, AdminChange.settings, (e) {
      newer = AgentSettings.fromJson(e.data);
      state = AsyncData(newer);
    });
    final read = await admin.settings();
    return newer ?? read;
  }

  Future<void> change({
    bool? allowClipboard,
    bool? allowBluetooth,
    int? elevationIdleMinutes,
  }) async {
    final admin = await ref.read(deviceAdminProvider(deviceId).future);
    if (admin == null) throw const RcConnectionClosedException();
    final next = await admin.change(
      allowClipboard: allowClipboard,
      allowBluetooth: allowBluetooth,
      elevationIdleMinutes: elevationIdleMinutes,
    );
    if (ref.mounted) state = AsyncData(next);
  }
}

final deviceSettingsProvider = AsyncNotifierProvider.autoDispose
    .family<DeviceSettingsNotifier, AgentSettings?, String>(
      DeviceSettingsNotifier.new,
      retry: (_, _) => null,
    );

/// Karşı bilgisayara eşleşmiş kumandalar; Yönetici Modu kapalıyken null.
final deviceClientsProvider = FutureProvider.autoDispose
    .family<List<PairedClient>?, String>((ref, id) async {
      final admin = await ref.watch(elevatedAdminProvider(id).future);
      if (admin == null) return null;
      onAdminChange(
        ref,
        admin.events,
        AdminChange.devices,
        (_) => ref.invalidateSelf(),
      );
      return admin.listDevices();
    }, retry: (_, _) => null);
