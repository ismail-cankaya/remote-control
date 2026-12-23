import 'dart:async';

import 'package:rc_core/rc_core.dart';
import 'package:rc_core/rc_core.dart' as rc show deviceInfo, pairWithQr;

import 'agent_session.dart';

/// Kullanıcı onayını bekleyen SAS eşleştirmesi.
abstract class SasSession {
  String get sas;
  Future<PairedAgent> confirm();
  Future<void> cancel();
}

/// Ekranların ajanlarla konuştuğu tek kapı (testlerde sahtesiyle değiştirilir).
abstract class AgentGateway {
  Future<PairedAgent> pairWithQr(String uri);
  Future<SasSession> beginSas({
    required String host,
    required int port,
    required String code,
  });

  /// Ajana şu an ulaşılıyor mu: parmak izi tutan bir bağlantı açılıp hemen kapatılır.
  Future<bool> reachable(PairedAgent a);

  /// [open]'ın yerel Bluetooth köprüsünün ([port]) içinden olanı.
  Future<AgentSession> openBluetooth(PairedAgent a, int port);

  /// Eşleşmiş ajana bağlanır ve `device.info`'yu alır; bağlantı açık kalır.
  Future<AgentSession> open(PairedAgent a);
}

/// `rc_core` ile gerçek uygulama.
class RcAgentGateway implements AgentGateway {
  RcAgentGateway(this._identity);

  /// Kumanda kimliği (clientId depodan geldiği için zaman uyumsuz).
  final Future<ClientIdentity> Function() _identity;

  @override
  Future<PairedAgent> pairWithQr(String uri) async =>
      rc.pairWithQr(PairingUri.parse(uri), await _identity());

  @override
  Future<SasSession> beginSas({
    required String host,
    required int port,
    required String code,
  }) async => _RcSasSession(
    await SasPairing.begin(
      host: host,
      port: port,
      code: code,
      me: await _identity(),
    ),
  );

  @override
  Future<bool> reachable(PairedAgent a) async {
    Future<bool> one(AgentAddress x) async {
      try {
        final c = await RcConnection.connect(
          host: x.host,
          port: x.port,
          pinnedFingerprint: a.fingerprint,
          timeout: const Duration(seconds: 4),
        );
        await c.close();
        return true;
      } on RcClientException {
        return false;
      }
    }

    final done = Completer<bool>();
    unawaited(
      Future.wait([
        for (final x in a.addresses)
          one(x).then((ok) {
            if (ok && !done.isCompleted) done.complete(true);
          }),
      ]).then((_) {
        if (!done.isCompleted) done.complete(false);
      }),
    );
    return done.future;
  }

  @override
  Future<AgentSession> open(PairedAgent a) => _open(a, null);

  @override
  Future<AgentSession> openBluetooth(PairedAgent a, int port) => _open(a, port);

  Future<AgentSession> _open(PairedAgent a, int? port) async {
    final c = await connectPaired(a, await _identity(), bluetoothPort: port);
    try {
      return RcAgentSession(c, await rc.deviceInfo(c));
    } catch (_) {
      await c.close();
      rethrow;
    }
  }
}

class _RcSasSession implements SasSession {
  _RcSasSession(this._p);
  final SasPairing _p;
  @override
  String get sas => _p.sas;
  @override
  Future<PairedAgent> confirm() => _p.confirm();
  @override
  Future<void> cancel() => _p.cancel();
}
