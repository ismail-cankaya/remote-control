import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../screens/this_device/admin_gateway.dart';
import '../version.dart';
import 'agent_discovery.dart';
import 'agent_gateway.dart';
import 'paired_agent_store.dart';

/// Kumandanın platformu, sürümü ve varsayılan adı (uygulama geçersiz kılabilir).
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
    name: Platform.isAndroid ? 'Telefonum' : Platform.localHostname,
    platform: Platform.isAndroid ? 'android' : 'windows',
    appVersion: rcAppVersion,
  ),
);

final pairedAgentStoreProvider = Provider<PairedAgentStore>(
  (ref) => SecurePairedAgentStore(),
);

final agentDiscoveryProvider = Provider<AgentDiscovery>(
  (ref) => BonsoirAgentDiscovery(),
);

/// Kumanda adının en fazla uzunluğu (ajan 200'e kadar kabul eder).
const kMaxClientNameLength = 64;

/// Kumandanın PC'de görünen adı: kullanıcı verdiyse o, yoksa varsayılan.
class ClientNameNotifier extends AsyncNotifier<String> {
  @override
  Future<String> build() async =>
      await ref.watch(pairedAgentStoreProvider).clientName() ??
      ref.watch(clientDescriptionProvider).name;

  /// Boşlukları kırpar; boş ad kaydedilmez.
  Future<void> set(String name) async {
    final n = name.trim();
    if (n.isEmpty) throw ArgumentError.value(name, 'name', 'boş olamaz');
    final v = n.length > kMaxClientNameLength
        ? n.substring(0, kMaxClientNameLength)
        : n;
    await ref.read(pairedAgentStoreProvider).setClientName(v);
    state = AsyncData(v);
  }
}

final clientNameProvider = AsyncNotifierProvider<ClientNameNotifier, String>(
  ClientNameNotifier.new,
);

/// Her bağlantıda `hello` ve eşleştirmede gönderilen kimlik (güncel adla).
final clientIdentityProvider = Provider<Future<ClientIdentity> Function()>((
  ref,
) {
  final store = ref.watch(pairedAgentStoreProvider);
  final d = ref.watch(clientDescriptionProvider);
  return () async => ClientIdentity(
    clientId: await store.clientId(),
    name: await ref.read(clientNameProvider.future),
    platform: d.platform,
    appVersion: d.appVersion,
  );
});

final agentGatewayProvider = Provider<AgentGateway>(
  (ref) => RcAgentGateway(ref.watch(clientIdentityProvider)),
);

/// Eşleşmiş ajanlar; değişiklikler hemen depoya yazılır.
class PairedAgentsNotifier extends AsyncNotifier<List<PairedAgent>> {
  @override
  Future<List<PairedAgent>> build() {
    // PC'nin IP'si değişirse (DHCP) mDNS'teki yeni adres benimsenir — yalnız TXT'deki
    // parmak izi sabitlenenle aynıysa. Sabitleme her bağlantıda yine uygulanır.
    ref.listen(_allDiscoveredProvider, (_, next) {
      final found = next.value;
      if (found != null && found.isNotEmpty) _refreshAddresses(found);
    }, fireImmediately: true);
    return ref.watch(pairedAgentStoreProvider).load();
  }

  Future<void> _refreshAddresses(List<DiscoveredAgent> found) async {
    final current = await future;
    var changed = false;
    final updated = <PairedAgent>[];
    for (final a in current) {
      final d = found
          .where(
            (d) => d.deviceId == a.deviceId && d.fingerprint == a.fingerprint,
          )
          .firstOrNull;
      if (d != null && (d.host != a.host || d.port != a.port)) {
        // Eski adres (ör. Tailscale) ek adres olarak kalır; dışarıda yine denenir.
        updated.add(a.withPrimary((host: d.host, port: d.port)));
        changed = true;
      } else {
        updated.add(a);
      }
    }
    if (!changed) return;
    await ref.read(pairedAgentStoreProvider).save(updated);
    state = AsyncData(updated);
  }

  /// Aynı `deviceId` varsa yenisiyle değiştirir (yeniden eşleştirme). Kimlik (parmak izi)
  /// aynıysa eski kaydın adresleri ek adres olarak korunur: cihazı Tailscale adresiyle
  /// yeniden eşleştirmek evdeki adresini unutturmaz.
  Future<void> add(PairedAgent a) async {
    final current = await future;
    final old = current
        .where(
          (x) => x.deviceId == a.deviceId && x.fingerprint == a.fingerprint,
        )
        .firstOrNull;
    final list = [
      for (final x in current)
        if (x.deviceId != a.deviceId) x,
      old == null ? a : a.mergeAddresses(old.addresses),
    ];
    await ref.read(pairedAgentStoreProvider).save(list);
    state = AsyncData(list);
  }

  /// Bağlanılan [address]'i birincil yapar (son başarılı adres önce denenir).
  Future<void> promote(String deviceId, AgentAddress address) async {
    final current = await future;
    final i = current.indexWhere((x) => x.deviceId == deviceId);
    if (i < 0 || current[i].addresses.first == address) return;
    final list = [...current]..[i] = current[i].withPrimary(address);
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

/// Bu cihazda çalışan ajanın kimliği; servis yoksa, eskiyse ya da telefondaysa null.
final localDeviceIdProvider = FutureProvider<String?>((ref) async {
  try {
    final gw = await ref.watch(adminGatewayProvider.future);
    return (await gw.settings())?.deviceId;
  } catch (_) {
    return null;
  }
});

/// Ağda bulunan ama henüz eşleşmemiş ajanlar; bu cihazın kendisi listelenmez (ADR-0035).
final discoveredAgentsProvider = Provider<List<DiscoveredAgent>>((ref) {
  final all = ref.watch(_allDiscoveredProvider).value ?? const [];
  final paired = {
    for (final a
        in ref.watch(pairedAgentsProvider).value ?? const <PairedAgent>[])
      a.deviceId,
  };
  final local = ref.watch(localDeviceIdProvider).value;
  return [
    for (final a in all)
      if (a.deviceId != local && !paired.contains(a.deviceId)) a,
  ];
});
