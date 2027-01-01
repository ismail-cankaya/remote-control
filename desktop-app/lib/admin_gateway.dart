import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Windows: yerel servisin yönetim kanalı (ADR-0019) üzerinden [AdminGateway].
class RcAdminGateway
    implements
        AdminGateway,
        AutomationGateway,
        ElevationGateway,
        MessageGateway,
        BalanceGateway,
        NetguardGateway,
        LockGateway,
        SupportGateway {
  RcAdminGateway(this._c);
  final AdminClient _c;
  @override
  ElevationApi get elevation => _c.elevation;
  @override
  AuditApi get audit => _c.audit;
  @override
  MessageApi chat(String clientId) => _c.chat(clientId);
  @override
  SupportPcApi get support => _c.support;
  @override
  late final BalanceApi balance = balanceApi(_c.balance);
  @override
  LocalLockApi get lock => _c.lock;
  @override
  NetguardApi get netguard => _c.netguard;
  @override
  Future<List<ChatConversation>?> conversations() async {
    try {
      return await _c.conversations();
    } on RcRemoteException catch (e) {
      if (e.code == 'unknown_method' || e.code == 'unavailable') return null;
      rethrow;
    }
  }

  @override
  Future<AgentSettings> setElevationIdle(int minutes) =>
      _c.setElevationIdle(minutes);
  @override
  Future<AgentSettings> setStrictMode(bool on) => _c.setStrictMode(on);
  @override
  Future<AgentSettings> setLanguage(String language) =>
      _c.setLanguage(language);
  @override
  Future<PairingOffer> startPairing({Duration? guest}) =>
      _c.startPairing(guest: guest);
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
  @override
  Future<AgentSettings?> settings() async {
    try {
      return await _c.settings();
    } on RcRemoteException catch (e) {
      // Faz 5 öncesi servis: ayar yok, satır gizlenir.
      if (e.code == 'unknown_method') return null;
      rethrow;
    }
  }

  @override
  Future<AgentSettings> setElevationMethod(ElevationMethod m) =>
      _c.setElevationMethod(m);
  @override
  Future<AgentSettings> setAllowHiddenIndicator(bool allow) =>
      _c.setAllowHiddenIndicator(allow);
  @override
  Future<AgentSettings> setAllowSas(bool allow) => _c.setAllowSas(allow);
  @override
  Future<AgentSettings> setAllowBluetooth(bool allow) =>
      _c.setAllowBluetooth(allow);
  @override
  Future<AgentSettings> setAllowClipboard(bool allow) =>
      _c.setAllowClipboard(allow);
  @override
  Future<AgentSettings> setAllowAudio(bool allow) => _c.setAllowAudio(allow);
  @override
  Future<AgentSettings> setAllowDirectCall(bool allow) =>
      _c.setAllowDirectCall(allow);
  @override
  Future<Automations?> automations() async {
    try {
      return await _c.automations();
    } on RcRemoteException catch (e) {
      if (e.code == 'unknown_method' || e.code == 'unavailable') return null;
      rethrow;
    }
  }

  @override
  Future<Automations> saveAutomation(AutomationRule rule) =>
      _c.saveAutomation(rule);
  @override
  Future<Automations> removeAutomation(String id) => _c.removeAutomation(id);
  @override
  Future<List<AutomationEntry>> automationHistory() => _c.automationHistory();
  @override
  Future<void> cancelShutdown() => _c.cancelShutdown();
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
