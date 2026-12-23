import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bluetooth_input/bt_device.dart';
import 'poll.dart';
import 'providers.dart';

/// Cihaz listesi görünürken yoklama aralığı.
const kReachableInterval = Duration(seconds: 20);

/// Yalnız bilgisayarlar yoklanır: telefonu düzenli uyandırmak pilini tüketir.
final probedProvider = Provider.autoDispose.family<bool, String>(
  (ref, deviceId) =>
      ref.watch(pairedAgentProvider(deviceId))?.platform == 'windows',
);

/// Uygulama arka plandayken yoklama yapılmaz.
bool get _hidden => switch (SchedulerBinding.instance.lifecycleState) {
  AppLifecycleState.hidden ||
  AppLifecycleState.paused ||
  AppLifecycleState.detached => true,
  _ => false,
};

/// Bilgisayara bilinen adreslerinden biriyle şu an ulaşılıyor mu.
final reachableProvider = StreamProvider.autoDispose.family<bool, String>((
  ref,
  deviceId,
) {
  // Adres değişince (mDNS, elle ekleme) hemen yeniden bakılır.
  final agent = ref.watch(pairedAgentProvider(deviceId));
  if (agent == null) return Stream.value(false);
  final gateway = ref.watch(agentGatewayProvider);
  bool? last;
  return pollWhileVisible(ref, kReachableInterval, () async {
    final l = last;
    if (l != null && _hidden) return l;
    return last = await gateway.reachable(agent);
  });
}, retry: (_, _) => null);

/// Telefonla Bluetooth'tan eşli bilgisayarlar; bilinmiyorsa boş.
final btComputersProvider = StreamProvider.autoDispose<List<BtHost>>((ref) {
  final device = ref.watch(btInputDeviceProvider);
  if (device == null) return Stream.value(const []);
  var last = const <BtHost>[];
  return pollWhileVisible(ref, kReachableInterval, () async {
    if (_hidden) return last;
    return last = await device.computers() ?? const [];
  });
}, retry: (_, _) => null);
