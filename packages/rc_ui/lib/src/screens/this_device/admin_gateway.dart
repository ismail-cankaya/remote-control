import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

/// Bu cihazın ajanının yönetim kanalı: Windows'ta yerel servis (ADR-0019, `RcAdminGateway`),
/// Android'de platform kanalı (`ChannelAdminGateway`). Uygulama [adminGatewayProvider]'ı
/// override eder; testlerde sahtesiyle değiştirilir.
abstract class AdminGateway {
  Future<PairingOffer> startPairing();
  Future<void> cancelPairing();
  Future<void> decide(bool approve);
  Future<List<PairedClient>> listDevices();
  Future<void> revoke(String clientId);
  Stream<RcEvent> get events;

  /// Ajan ayarları (Faz 5); ajan desteklemiyorsa (telefon) null, ayar satırı gizlenir.
  Future<AgentSettings?> settings();

  /// Yönetici kontrolü onay yöntemi; ajan kaydeder ve güncel ayarı döner.
  Future<AgentSettings> setElevationMethod(ElevationMethod m);

  /// Yönetici bağlantısında göstergeyi gizleme izni (ADR-0029).
  Future<AgentSettings> setAllowHiddenIndicator(bool allow);

  /// Uzaktan Ctrl+Alt+Del izni (ADR-0035).
  Future<AgentSettings> setAllowSas(bool allow);
}

/// Uygulama `overrideWith` ile sağlar (desktop: yerel servis, mobil: platform kanalı).
/// Hata durumunda ekran "Yeniden dene" gösterir; yeniden deneme yalnız kullanıcıyla.
final adminGatewayProvider = FutureProvider<AdminGateway>(
  (ref) => throw UnimplementedError(
    'adminGatewayProvider uygulamada override edilmeli',
  ),
  retry: (_, _) => null,
);

/// Bu cihaza eşleşmiş kumandalar.
final pairedClientsProvider = FutureProvider.autoDispose<List<PairedClient>>(
  (ref) async => (await ref.watch(adminGatewayProvider.future)).listDevices(),
  retry: (_, _) => null,
);
