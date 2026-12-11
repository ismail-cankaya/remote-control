import 'package:rc_core/rc_core.dart';
import 'package:rc_core/rc_core.dart' as rc show deviceInfo, pairWithQr;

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
  Future<DeviceInfo> deviceInfo(PairedAgent a);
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
  Future<DeviceInfo> deviceInfo(PairedAgent a) async {
    final c = await connectPaired(a, await _identity());
    try {
      return await rc.deviceInfo(c);
    } finally {
      await c.close();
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
