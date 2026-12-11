import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import 'agent_discovery.dart';
import 'agent_gateway.dart';
import 'paired_agent_store.dart';

/// Kumandanın kendini tanıtırken kullandığı ad/platform/sürüm (uygulama geçersiz kılabilir).
class ClientDescription {
  const ClientDescription({
    required this.name,
    required this.platform,
    required this.appVersion,
  });
  final String name;
  final String platform;
  final String appVersion;
}

final clientDescriptionProvider = Provider<ClientDescription>(
  (ref) => ClientDescription(
    name: Platform.isAndroid ? 'Android telefon' : Platform.localHostname,
    platform: Platform.isAndroid ? 'android' : 'windows',
    appVersion: '0.1.0',
  ),
);

final pairedAgentStoreProvider = Provider<PairedAgentStore>(
  (ref) => SecurePairedAgentStore(),
);

final agentDiscoveryProvider = Provider<AgentDiscovery>(
  (ref) => BonsoirAgentDiscovery(),
);

final agentGatewayProvider = Provider<AgentGateway>((ref) {
  final store = ref.watch(pairedAgentStoreProvider);
  final d = ref.watch(clientDescriptionProvider);
  return RcAgentGateway(
    () async => ClientIdentity(
      clientId: await store.clientId(),
      name: d.name,
      platform: d.platform,
      appVersion: d.appVersion,
    ),
  );
});

/// Eşleşmiş ajanlar; değişiklikler hemen depoya yazılır.
class PairedAgentsNotifier extends AsyncNotifier<List<PairedAgent>> {
  @override
  Future<List<PairedAgent>> build() =>
      ref.watch(pairedAgentStoreProvider).load();

  /// Aynı `deviceId` varsa yenisiyle değiştirir (yeniden eşleştirme).
  Future<void> add(PairedAgent a) async {
    final list = [
      for (final x in await future)
        if (x.deviceId != a.deviceId) x,
      a,
    ];
    await ref.read(pairedAgentStoreProvider).save(list);
    state = AsyncData(list);
  }

  Future<void> remove(String deviceId) async {
    final list = [
      for (final x in await future)
        if (x.deviceId != deviceId) x,
    ];
    await ref.read(pairedAgentStoreProvider).save(list);
    state = AsyncData(list);
  }
}

final pairedAgentsProvider =
    AsyncNotifierProvider<PairedAgentsNotifier, List<PairedAgent>>(
      PairedAgentsNotifier.new,
    );

final _allDiscoveredProvider = StreamProvider<List<DiscoveredAgent>>(
  (ref) => ref.watch(agentDiscoveryProvider).watch(),
);

/// Ağda bulunan ama henüz eşleşmemiş ajanlar.
final discoveredAgentsProvider = Provider<List<DiscoveredAgent>>((ref) {
  final all = ref.watch(_allDiscoveredProvider).value ?? const [];
  final paired = {
    for (final a
        in ref.watch(pairedAgentsProvider).value ?? const <PairedAgent>[])
      a.deviceId,
  };
  return [
    for (final a in all)
      if (!paired.contains(a.deviceId)) a,
  ];
});

/// Eşleşmiş ajanın `device.info` yanıtı. Hatalar otomatik yeniden denenmez: parmak izi
/// uyuşmazlığında tekrar bağlanmak anlamsız (ve güvenlik uyarısını gizler); kullanıcı
/// gerekirse "Tekrar dene" ile `ref.invalidate` çağırır.
final deviceInfoProvider = FutureProvider.autoDispose
    .family<DeviceInfo, String>((ref, deviceId) async {
      final agents = await ref.watch(pairedAgentsProvider.future);
      final a = agents.firstWhere((x) => x.deviceId == deviceId);
      return ref.watch(agentGatewayProvider).deviceInfo(a);
    }, retry: (_, _) => null);
