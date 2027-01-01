import 'dart:async';

import 'package:digital_balance_ui/digital_balance_ui.dart' show BalanceApi;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:rc_core/rc_core.dart';

import '../../state/device_admin.dart';

/// Bu cihazın ajanının yönetim kanalı: Windows'ta yerel servis (ADR-0019, `RcAdminGateway`),
/// Android'de platform kanalı (`ChannelAdminGateway`). Uygulama [adminGatewayProvider]'ı
/// override eder; testlerde sahtesiyle değiştirilir.
abstract class AdminGateway {
  /// [guest] verilirse kod misafir içindir ve erişim o kadar sürer (ADR-0097).
  Future<PairingOffer> startPairing({Duration? guest});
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
  Future<AgentSettings> setAllowDirectCall(bool allow);

  /// Bluetooth'tan bağlanma izni (ADR-0042); yalnız PC.
  Future<AgentSettings> setAllowBluetooth(bool allow);
}

/// Yalnız Windows servisi: Yönetici Modu (ADR-0063). Desteklemeyen servisle
/// `elevation.status` hata verir.
abstract class ElevationGateway {
  ElevationApi get elevation;
  AuditApi get audit;
  Future<AgentSettings> setElevationIdle(int minutes);
  Future<AgentSettings> setStrictMode(bool on);

  /// Servisin bu bilgisayarda gösterdiği yazıların dili (ADR-0093).
  Future<AgentSettings> setLanguage(String language);
}

/// Yalnız Windows servisi: eşleşmiş kumandalarla mesajlaşma (ADR-0066).
abstract class MessageGateway {
  /// null: servis desteklemiyor.
  Future<List<ChatConversation>?> conversations();
  MessageApi chat(String clientId);
}

/// Yalnız Windows servisi: kabul edilen görüşmeye katılma (ADR-0067).
abstract class SupportGateway {
  SupportPcApi get support;
}

/// Yalnız Windows servisi: dijital denge (ADR-0068).
abstract class BalanceGateway {
  BalanceApi get balance;
}

/// Güvenlik ağının yöneticisini cihazın başında seçme (ADR-0085, telefonda ADR-0087).
abstract class NetguardGateway {
  NetguardApi get netguard;
}

/// Telefon: motorun VPN izni ekranı.
abstract class NetguardSetupGateway {
  Future<void> openNetguardSetup();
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
final pairedClientsProvider = FutureProvider.autoDispose<List<PairedClient>>((
  ref,
) async {
  final gw = await ref.watch(adminGatewayProvider.future);
  _onChange(ref, gw, AdminChange.devices, (_) => ref.invalidateSelf());
  final list = await gw.listDevices();
  // Süresi ilk dolacak misafir listeden zamanında düşer.
  final ends = [for (final c in list) ?c.guestUntil]..sort();
  if (ends.firstOrNull case final end?) {
    final t = Timer(
      end.difference(DateTime.now()) + const Duration(seconds: 1),
      ref.invalidateSelf,
    );
    ref.onDispose(t.cancel);
  }
  return list;
}, retry: (_, _) => null);

/// Bu PC'deki ajanın ayarları. Null: ajan desteklemiyor (telefon ya da eski ajan) veya ayar
/// okunamadı; ilgili satırlar gösterilmez.
class AgentSettingsNotifier extends AsyncNotifier<AgentSettings?> {
  @override
  Future<AgentSettings?> build() async {
    final gw = await ref.watch(adminGatewayProvider.future);
    AgentSettings? newer; // okuma sürerken gelen olay daha yenidir
    _onChange(ref, gw, AdminChange.settings, (e) {
      newer = AgentSettings.fromJson(e.data);
      state = AsyncData(newer);
    });
    try {
      final read = await gw.settings();
      return newer ?? read;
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

/// Yalnız Windows servisi değişiklik olayı yollar.
void _onChange(
  Ref ref,
  AdminGateway gw,
  AdminChange c,
  void Function(RcEvent e) then,
) {
  if (gw is ElevationGateway) onAdminChange(ref, gw.events, c, then);
}

/// Bu PC'deki ([deviceId] null) ya da eşleşmiş bilgisayardaki otomasyonlar; null:
/// desteklenmiyor, okunamadı ya da karşıda Yönetici Modu kapalı.
class AutomationsNotifier extends AsyncNotifier<Automations?> {
  AutomationsNotifier(this.deviceId);
  final String? deviceId;

  @override
  Future<Automations?> build() async {
    final AutomationGateway source;
    if (deviceId case final id?) {
      final admin = await ref.watch(elevatedAdminProvider(id).future);
      if (admin == null) return null;
      onAdminChange(
        ref,
        admin.events,
        AdminChange.automations,
        (_) => ref.invalidateSelf(),
      );
      source = admin;
    } else {
      final gw = await ref.watch(adminGatewayProvider.future);
      if (gw is! AutomationGateway) return null;
      _onChange(ref, gw, AdminChange.automations, (_) => ref.invalidateSelf());
      source = gw as AutomationGateway;
    }
    try {
      return await source.automations();
    } catch (_) {
      return null;
    }
  }

  Future<void> _change(
    Future<Automations> Function(AutomationGateway gw) change,
  ) async {
    final next = await change(await _automationGateway(ref.read, deviceId));
    if (ref.mounted) state = AsyncData(next);
  }

  Future<void> save(AutomationRule r) => _change((gw) => gw.saveAutomation(r));
  Future<void> remove(String id) => _change((gw) => gw.removeAutomation(id));

  Future<void> cancelShutdown() => _change((gw) async {
    await gw.cancelShutdown();
    return (await gw.automations())!;
  });
}

final automationHistoryProvider = FutureProvider.autoDispose
    .family<List<AutomationEntry>, String?>(
      (ref, id) async =>
          (await _automationGateway(ref.watch, id)).automationHistory(),
      retry: (_, _) => null,
    );

Future<AutomationGateway> _automationGateway(
  T Function<T>(ProviderListenable<T>) read,
  String? deviceId,
) async {
  if (deviceId == null) {
    return await read(adminGatewayProvider.future) as AutomationGateway;
  }
  final DeviceAdmin? admin = await read(deviceAdminProvider(deviceId).future);
  return admin ?? (throw const RcConnectionClosedException());
}

final automationsProvider = AsyncNotifierProvider.autoDispose
    .family<AutomationsNotifier, Automations?, String?>(
      AutomationsNotifier.new,
      retry: (_, _) => null,
    );

final agentSettingsProvider =
    AsyncNotifierProvider.autoDispose<AgentSettingsNotifier, AgentSettings?>(
      AgentSettingsNotifier.new,
      retry: (_, _) => null,
    );
