import '../protocol/message.dart';
import 'admin_client.dart';
import 'automation_models.dart';
import 'elevation.dart';
import 'screen_models.dart';

/// Başka bir cihazda ya da bilgisayarın kendisinde yapılan değişiklik (§5.20).
enum AdminChange {
  settings('admin.settings.changed'),
  devices('admin.devices.changed'),
  automations('admin.automations.changed');

  const AdminChange(this.event);
  final String event;
}

/// Eşleşmiş bilgisayarın ayarları, cihazları ve otomasyonları uzaktan (§5.20, ADR-0065).
/// [settings] dışında hepsi Yönetici Modu ister.
class RemoteAdminClient {
  RemoteAdminClient(this._request, this.events);
  final RcRequestFn _request;
  final Stream<RcEvent> events;

  Future<Object?> _call(
    String method, [
    Map<String, Object?> params = const {},
  ]) => _request(method, params, const Duration(seconds: 10));

  Future<AgentSettings> settings() async =>
      AgentSettings.fromJson(await _call('admin.settings.get'));

  /// Uzaktan değişebilen ayarlar yalnız bunlardır; ötekileri bilgisayar reddeder.
  Future<AgentSettings> change({
    bool? allowClipboard,
    bool? allowBluetooth,
    int? elevationIdleMinutes,
  }) async => AgentSettings.fromJson(
    await _call('admin.settings.set', {
      'allowClipboard': ?allowClipboard,
      'allowBluetooth': ?allowBluetooth,
      'elevationIdleMinutes': ?elevationIdleMinutes,
    }),
  );

  Future<List<PairedClient>> listDevices() async =>
      PairedClient.listFromResult(await _call('admin.devices.list'));
  Future<void> revoke(String clientId) =>
      _call('admin.devices.revoke', {'clientId': clientId});

  Future<Automations> automations() async =>
      Automations.fromResult(await _call('admin.automations.list'));
  Future<Automations> saveAutomation(AutomationRule rule) async =>
      Automations.fromResult(
        await _call('admin.automations.save', {'rule': rule.toJson()}),
      );
  Future<Automations> removeAutomation(String id) async =>
      Automations.fromResult(
        await _call('admin.automations.remove', {'id': id}),
      );
  Future<List<AutomationEntry>> automationHistory() async =>
      AutomationEntry.listFromResult(await _call('admin.automations.history'));
  Future<void> cancelShutdown() => _call('power.cancel');
}
