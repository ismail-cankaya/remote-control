import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

/// Yerel servisin yönetim kanalı (ADR-0019); testlerde sahtesiyle değiştirilir.
abstract class AdminGateway {
  Future<PairingOffer> startPairing();
  Future<void> cancelPairing();
  Future<void> decide(bool approve);
  Future<List<PairedClient>> listDevices();
  Future<void> revoke(String clientId);
  Stream<RcEvent> get events;
}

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

/// Yönetim kanalı bağlantısı. Token okunamazsa (servis kurulu değil / yetki yok) veya
/// bağlanılamazsa hata durumundadır; bağlantı koparsa (servis yeniden başladı) kendini yeniler.
final adminGatewayProvider = FutureProvider<AdminGateway>(
  (ref) async {
    final token = await readAdminToken();
    final client = await AdminClient.connect(token: token);
    ref.onDispose(client.close);
    client.done.then((_) => ref.invalidateSelf());
    return RcAdminGateway(client);
  },
  retry: (_, _) =>
      null, // yeniden deneme kullanıcının "Yeniden dene" düğmesiyle
);

/// Bu bilgisayara eşleşmiş kumandalar.
final pairedClientsProvider = FutureProvider.autoDispose<List<PairedClient>>(
  (ref) async => (await ref.watch(adminGatewayProvider.future)).listDevices(),
  retry: (_, _) => null,
);
