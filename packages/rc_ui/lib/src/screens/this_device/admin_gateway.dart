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

  /// Pano paylaşımı izni (ADR-0038).
  Future<AgentSettings> setAllowClipboard(bool allow);

  /// Bilgisayarın sesini sormadan dinleme izni (ADR-0047); yalnız PC.
  Future<AgentSettings> setAllowAudio(bool allow);

  /// Bluetooth'tan bağlanma izni (ADR-0042); yalnız PC.
  Future<AgentSettings> setAllowBluetooth(bool allow);
}

/// Yalnız Windows servisi: Yönetici Modu (ADR-0063). Desteklemeyen servisle
/// `elevation.status` hata verir.
abstract class ElevationGateway {
  ElevationApi get elevation;
  AuditApi get audit;
  Future<AgentSettings> setElevationIdle(int minutes);
}

/// Yalnız Windows servisi: otomasyon kuralları (ADR-0055).
abstract class AutomationGateway {
  /// null: servis desteklemiyor.
  Future<Automations?> automations();
  Future<Automations> saveAutomation(AutomationRule rule);
  Future<Automations> removeAutomation(String id);

  /// Son çalışmalar, en yenisi başta.
  Future<List<AutomationEntry>> automationHistory();

  /// Bekleyen kapatmayı iptal eder.
  Future<void> cancelShutdown();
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

/// Bu PC'deki ajanın ayarları. Null: ajan desteklemiyor (telefon ya da eski ajan) veya ayar
/// okunamadı; ilgili satırlar gösterilmez.
class AgentSettingsNotifier extends AsyncNotifier<AgentSettings?> {
  @override
  Future<AgentSettings?> build() async {
    final gw = await ref.watch(adminGatewayProvider.future);
    try {
      return await gw.settings();
    } catch (_) {
      return null;
    }
  }

  /// Ajan kaydederse yeni değeri yayar; kaydedemezse hatayı fırlatır, eski değer kalır.
  Future<void> save(
    Future<AgentSettings> Function(AdminGateway gw) change,
  ) async {
    final next = await change(await ref.read(adminGatewayProvider.future));
    if (ref.mounted) state = AsyncData(next);
  }
}

/// Bu PC'deki otomasyonlar; null: desteklenmiyor ya da okunamadı.
class AutomationsNotifier extends AsyncNotifier<Automations?> {
  @override
  Future<Automations?> build() async {
    final gw = await ref.watch(adminGatewayProvider.future);
    if (gw is! AutomationGateway) return null;
    try {
      return await (gw as AutomationGateway).automations();
    } catch (_) {
      return null;
    }
  }

  Future<void> _change(
    Future<Automations> Function(AutomationGateway gw) change,
  ) async {
    final gw = await ref.read(adminGatewayProvider.future);
    final next = await change(gw as AutomationGateway);
    if (ref.mounted) state = AsyncData(next);
  }

  Future<void> save(AutomationRule r) => _change((gw) => gw.saveAutomation(r));
  Future<void> remove(String id) => _change((gw) => gw.removeAutomation(id));

  Future<void> cancelShutdown() => _change((gw) async {
    await gw.cancelShutdown();
    return (await gw.automations())!;
  });
}

final automationHistoryProvider =
    FutureProvider.autoDispose<List<AutomationEntry>>((ref) async {
      final gw = await ref.watch(adminGatewayProvider.future);
      return (gw as AutomationGateway).automationHistory();
    }, retry: (_, _) => null);

final automationsProvider =
    AsyncNotifierProvider.autoDispose<AutomationsNotifier, Automations?>(
      AutomationsNotifier.new,
      retry: (_, _) => null,
    );

final agentSettingsProvider =
    AsyncNotifierProvider.autoDispose<AgentSettingsNotifier, AgentSettings?>(
      AgentSettingsNotifier.new,
      retry: (_, _) => null,
    );
