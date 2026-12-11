import 'dart:async';

import 'package:bonsoir/bonsoir.dart';

/// Yerel ağda mDNS ile bulunan ajan (TXT kaydından).
class DiscoveredAgent {
  const DiscoveredAgent({
    required this.deviceId,
    required this.name,
    required this.host,
    required this.port,
    required this.fingerprint,
  });
  final String deviceId;
  final String name;
  final String host;
  final int port;
  final String fingerprint;
}

/// Ağdaki ajanları izler; her değişiklikte güncel listeyi yayar.
abstract class AgentDiscovery {
  Stream<List<DiscoveredAgent>> watch();
}

/// `_rcontrol._tcp` hizmetlerini Bonsoir ile arar.
class BonsoirAgentDiscovery implements AgentDiscovery {
  static const serviceType = '_rcontrol._tcp';
  static final _fp = RegExp(r'^[0-9a-f]{64}$');

  @override
  Stream<List<DiscoveredAgent>> watch() {
    late StreamController<List<DiscoveredAgent>> ctrl;
    BonsoirDiscovery? discovery;
    StreamSubscription<BonsoirDiscoveryEvent>? sub;
    final found = <String, DiscoveredAgent>{}; // hizmet adı → ajan

    Future<void> start() async {
      try {
        final d = BonsoirDiscovery(type: serviceType);
        discovery = d;
        await d.initialize();
        sub = d.eventStream?.listen((event) {
          switch (event) {
            case BonsoirDiscoveryServiceFoundEvent(:final service):
              d.serviceResolver.resolveService(service);
            case BonsoirDiscoveryServiceResolvedEvent(:final service) ||
                BonsoirDiscoveryServiceUpdatedEvent(:final service):
              final a = toAgent(service);
              if (a != null) found[service.name] = a;
              ctrl.add(found.values.toList());
            case BonsoirDiscoveryServiceLostEvent(:final service):
              found.remove(service.name);
              ctrl.add(found.values.toList());
            default:
          }
        });
        await d.start();
      } catch (_) {
        ctrl.add(const []); // keşif kullanılamıyorsa elle ekleme yine çalışır
      }
    }

    ctrl = StreamController<List<DiscoveredAgent>>(
      onListen: start,
      onCancel: () async {
        await sub?.cancel();
        await discovery?.stop();
      },
    );
    return ctrl.stream;
  }

  /// TXT kaydını doğrular; geçersizse null.
  static DiscoveredAgent? toAgent(BonsoirService s) {
    final attr = s.attributes;
    final host =
        s.hostAddresses.where((h) => !h.contains(':')).firstOrNull ??
        s.hostAddress;
    final id = attr['id'] ?? '';
    final fp = attr['fp'] ?? '';
    if (attr['v'] != '1' ||
        id.isEmpty ||
        !_fp.hasMatch(fp) ||
        host == null ||
        s.port <= 0) {
      return null;
    }
    return DiscoveredAgent(
      deviceId: id,
      name: attr['name'] ?? s.name,
      host: host,
      port: s.port,
      fingerprint: fp,
    );
  }
}
