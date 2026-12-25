import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../bluetooth_input/bt_device.dart';
import '../screens/this_device/admin_gateway.dart';
import '../version.dart';
import 'agent_discovery.dart';
import 'agent_gateway.dart';
import 'app_prefs.dart';
import 'bluetooth_link.dart';
import 'paired_agent_store.dart';
import 'reachable.dart';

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

  Future<void> _tail = Future.value();

  /// Bütün kayıt değişiklikleri tek sıradan geçer: her biri öncekinin **yazılmış** sonucunu
  /// okur; aynı anda gelen iki değişiklik (ör. ilk bağlantıda adres ve platform) birbirini
  /// ezmez. [f] aynı listeyi dönerse yazılmaz.
  Future<void> _change(List<PairedAgent> Function(List<PairedAgent>) f) {
    final run = _tail.then((_) async {
      final current = await future;
      final next = f(current);
      if (identical(next, current)) return;
      await ref.read(pairedAgentStoreProvider).save(next);
      if (ref.mounted) state = AsyncData(next);
    });
    _tail = run.catchError((Object _) {});
    return run;
  }

  /// Tek cihazın kaydını değiştirir; [f] aynı nesneyi dönerse ya da cihaz yoksa yazılmaz.
  Future<void> _changeOne(
    String deviceId,
    PairedAgent Function(PairedAgent) f,
  ) => _change((list) {
    final i = list.indexWhere((x) => x.deviceId == deviceId);
    if (i < 0) return list;
    final next = f(list[i]);
    return identical(next, list[i]) ? list : ([...list]..[i] = next);
  });

  Future<void> _refreshAddresses(List<DiscoveredAgent> found) =>
      _change((current) {
        var changed = false;
        final updated = <PairedAgent>[];
        for (final a in current) {
          final d = found
              .where(
                (d) =>
                    d.deviceId == a.deviceId && d.fingerprint == a.fingerprint,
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
        return changed ? updated : current;
      });

  /// Aynı `deviceId` varsa yenisiyle değiştirir (yeniden eşleştirme); kullanıcının verdiği ad
  /// korunur. Kimlik (parmak izi) aynıysa eski kaydın adresleri ek adres olarak korunur: cihazı
  /// Tailscale adresiyle yeniden eşleştirmek evdeki adresini unutturmaz.
  Future<void> add(PairedAgent a) => _change((current) {
    final old = current.where((x) => x.deviceId == a.deviceId).firstOrNull;
    var next = a;
    if (old != null) {
      next = a.copyWith(
        platform: a.platform ?? old.platform,
        osVersion: a.osVersion ?? old.osVersion,
        customName: () => a.customName ?? old.customName,
      );
      if (old.fingerprint == a.fingerprint) {
        next = next.inheritAddresses(old);
      }
    }
    return [
      for (final x in current)
        if (x.deviceId != a.deviceId) x,
      next,
    ];
  });

  /// Bağlanılan [address]'i birincil yapar (son başarılı adres önce denenir).
  Future<void> promote(String deviceId, AgentAddress address) => _changeOne(
    deviceId,
    (a) => a.addresses.first == address ? a : a.withPrimary(address),
  );

  /// Bağlanınca öğrenilen tür ve işletim sistemi; değişmediyse yazılmaz.
  Future<void> setInfo(
    String deviceId, {
    required String platform,
    required String osVersion,
    String? bluetoothAddress,
    AgentAddress? lanAddress,
  }) => _changeOne(deviceId, (a) {
    final bt = bluetoothAddress ?? a.bluetoothAddress;
    var out = a;
    if (a.platform != platform ||
        a.osVersion != osVersion ||
        a.bluetoothAddress != bt) {
      out = a.copyWith(
        platform: platform,
        osVersion: osVersion,
        bluetoothAddress: bt,
      );
    }
    return lanAddress == null || out.addresses.contains(lanAddress)
        ? out
        : out.withExtra(lanAddress);
  });

  /// Görünen adı değiştirir; boş ya da null ise cihazın kendi adına döner.
  Future<void> rename(String deviceId, String? name) {
    var n = name?.trim();
    if (n != null && n.length > kMaxClientNameLength) {
      n = n.substring(0, kMaxClientNameLength);
    }
    if (n != null && n.isEmpty) n = null;
    return _changeOne(
      deviceId,
      (a) => a.customName == n ? a : a.copyWith(customName: () => n),
    );
  }

  /// Elle adres ekler; sayısı sınırsızdır ve kendiliğinden silinmez.
  Future<void> addAddress(
    String deviceId,
    AgentAddress address, {
    String? name,
  }) => _changeOne(deviceId, (a) {
    final n = _addressName(name);
    return a.keptAddresses.contains(address) &&
            a.addresses.contains(address) &&
            n == null
        ? a
        : a.withKept(address, name: n);
  });

  /// Adresin adını değiştirir; boş ya da null adı kaldırır.
  Future<void> nameAddress(
    String deviceId,
    AgentAddress address,
    String? name,
  ) => _changeOne(deviceId, (a) {
    final n = _addressName(name);
    return a.addressNames[address] == n ? a : a.withAddressName(address, n);
  });

  static String? _addressName(String? name) {
    final n = name?.trim() ?? '';
    if (n.isEmpty) return null;
    return n.length > kMaxClientNameLength
        ? n.substring(0, kMaxClientNameLength)
        : n;
  }

  /// Adresi siler; cihazın son adresi silinmez.
  Future<void> removeAddress(String deviceId, AgentAddress address) =>
      _changeOne(
        deviceId,
        (a) => !a.addresses.contains(address) || a.addresses.length == 1
            ? a
            : a.withoutAddress(address),
      );

  Future<void> remove(String deviceId) => _change(
    (list) => list.every((x) => x.deviceId != deviceId)
        ? list
        : [
            for (final x in list)
              if (x.deviceId != deviceId) x,
          ],
  );
}

final pairedAgentsProvider =
    AsyncNotifierProvider<PairedAgentsNotifier, List<PairedAgent>>(
      PairedAgentsNotifier.new,
    );

/// Misafir olduğumuz cihazlar dışındakiler (ADR-0097): pano, bildirim, uyarı, yedek ve kısayol
/// gibi kendi başına bağlanan işler yalnız bunlarla çalışır.
List<PairedAgent> ownAgents(List<PairedAgent> all) => [
  for (final a in all)
    if (!a.guest) a,
];

/// Tek cihazın güncel kaydı; silindiyse null.
final pairedAgentProvider = Provider.family<PairedAgent?, String>(
  (ref, deviceId) => ref
      .watch(pairedAgentsProvider)
      .value
      ?.where((a) => a.deviceId == deviceId)
      .firstOrNull,
);

final _allDiscoveredProvider = StreamProvider<List<DiscoveredAgent>>(
  // "Ağdaki cihazları bul" kapalıyken mDNS hiç dinlenmez.
  (ref) => ref.watch(appPrefsProvider.select((p) => p.discovery))
      ? ref.watch(agentDiscoveryProvider).watch()
      : Stream.value(const []),
);

/// Açık ve ayakta olan cihaz oturumları. Yalnız oturum sağlayıcısı yazar; buraya bakmak oturum
/// başlatmaz ve oturumu açık tutmaz.
class OpenSessionsNotifier extends Notifier<Map<String, Object>> {
  @override
  Map<String, Object> build() => const {};

  void up(String deviceId, Object session) {
    if (ref.mounted) state = {...state, deviceId: session};
  }

  /// Yalnız kapanan oturum hâlâ kayıtlı olansa siler (yenisi açılmış olabilir).
  void down(String deviceId, Object session) {
    if (!ref.mounted || !identical(state[deviceId], session)) return;
    state = {...state}..remove(deviceId);
  }
}

final openSessionsProvider =
    NotifierProvider<OpenSessionsNotifier, Map<String, Object>>(
      OpenSessionsNotifier.new,
    );

/// Cihazın ağ durumu. [notSeen] "kapalı" demek değildir: VPN'de mDNS çalışmaz. [unknown]: ağda
/// arama kapalı.
enum Presence {
  connected,
  onNetwork,
  notSeen,
  unknown,

  /// Yoklama sürüyor.
  searching,

  /// Bilinen adreslerinin hiçbirinden yanıt yok.
  unreachable,

  /// Ağ yok, Bluetooth'tan bağlı (ADR-0042).
  bluetoothConnected,

  /// Wi-Fi'den ulaşılamıyor ama telefonla Bluetooth'tan eşli.
  bluetoothPaired;

  bool get online =>
      this == connected || this == onNetwork || this == bluetoothConnected;
}

final presenceProvider = Provider.autoDispose.family<Presence, String>((
  ref,
  deviceId,
) {
  if (ref.watch(openSessionsProvider.select((m) => m.containsKey(deviceId)))) {
    return ref.watch(linkPathProvider(deviceId)) == LinkPath.bluetooth
        ? Presence.bluetoothConnected
        : Presence.connected;
  }
  if (ref.watch(probedProvider(deviceId))) {
    switch (ref.watch(reachableProvider(deviceId)).value) {
      case true:
        return Presence.onNetwork;
      case null:
        return Presence.searching;
      case false:
        final name = ref.watch(pairedAgentProvider(deviceId))?.name ?? '';
        final hosts = ref.watch(btComputersProvider).value ?? const [];
        return btComputerNamed(name, hosts) == null
            ? Presence.unreachable
            : Presence.bluetoothPaired;
    }
  }
  if (!ref.watch(appPrefsProvider.select((p) => p.discovery))) {
    return Presence.unknown;
  }
  final agent = ref
      .watch(pairedAgentsProvider)
      .value
      ?.where((a) => a.deviceId == deviceId)
      .firstOrNull;
  final found = ref.watch(_allDiscoveredProvider).value ?? const [];
  return found.any(
        (d) =>
            d.deviceId == deviceId &&
            (agent == null || d.fingerprint == agent.fingerprint),
      )
      ? Presence.onNetwork
      : Presence.notSeen;
});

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
