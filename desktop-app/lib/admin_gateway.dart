import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Windows: yerel servisin yönetim kanalı (ADR-0019) üzerinden [AdminGateway].
class RcAdminGateway implements AdminGateway {
  RcAdminGateway(this._c);
  final AdminClient _c;
  @override
  Future<PairingOffer> startPairing() => _c.startPairing();
  @override
  Future<void> cancelPairing() => _c.cancelPairing();
  @override
  Future<void> decide(bool approve) => _c.decide(approve);
  @override
  Future<List<PairedClient>> listDevices() => _c.listDevices();
  @override
  Future<void> revoke(String clientId) => _c.revoke(clientId);
  @override
  Stream<RcEvent> get events => _c.events;
}

/// `adminGatewayProvider` override'ı. Token okunamazsa (servis kurulu değil / yetki yok) veya
/// bağlanılamazsa hata durumundadır; bağlantı koparsa (servis yeniden başladı) kendini yeniler.
final desktopAdminGateway = adminGatewayProvider.overrideWith((ref) async {
  final token = await readAdminToken();
  final client = await AdminClient.connect(token: token);
  ref.onDispose(client.close);
  client.done.then((_) => ref.invalidateSelf());
  return RcAdminGateway(client);
});
