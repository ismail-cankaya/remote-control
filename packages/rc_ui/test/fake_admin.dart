import 'dart:async';

import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

class FakeAdmin implements AdminGateway, AutomationGateway {
  /// null: servis otomasyon desteklemiyor.
  Automations? automations_;
  var history = <AutomationEntry>[];
  @override
  Future<List<AutomationEntry>> automationHistory() async => history;
  @override
  Future<void> cancelShutdown() async {
    calls.add('cancelShutdown');
    automations_ = Automations(rules: automations_!.rules);
  }

  @override
  Future<Automations?> automations() async => automations_;
  @override
  Future<Automations> saveAutomation(AutomationRule rule) async {
    if (setError != null) throw setError!;
    final old = automations_!;
    final r = AutomationRule.fromJson({
      ...rule.toJson(),
      if (rule.id.isEmpty) 'id': 'r${old.rules.length + 1}',
    })!;
    return automations_ = Automations(
      presence: old.presence,
      battery: old.battery,
      rules: rule.id.isEmpty
          ? [...old.rules, r]
          : [for (final x in old.rules) x.id == r.id ? r : x],
    );
  }

  @override
  Future<Automations> removeAutomation(String id) async =>
      automations_ = Automations(
        presence: automations_!.presence,
        battery: automations_!.battery,
        rules: [
          for (final x in automations_!.rules)
            if (x.id != id) x,
        ],
      );

  final calls = <String>[];
  final events_ = StreamController<RcEvent>.broadcast();
  var clients = [
    PairedClient(
      clientId: 'c1',
      name: 'Çağrı Telefonu',
      platform: 'android',
      pairedAt: DateTime.utc(2026, 12, 11, 9),
      lastSeenAt: DateTime.utc(2026, 12, 11, 10),
    ),
  ];

  @override
  Stream<RcEvent> get events => events_.stream;
  @override
  Future<PairingOffer> startPairing({Duration? guest}) async {
    calls.add(guest == null ? 'start' : 'start:${guest.inMinutes}');
    return PairingOffer(
      code: '042684',
      qrUri: 'rcontrol://pair?v=1&host=1.2.3.4',
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
      guest: guest,
    );
  }

  @override
  Future<void> cancelPairing() async => calls.add('cancel');
  @override
  Future<void> decide(bool approve) async => calls.add('decide $approve');
  @override
  Future<List<PairedClient>> listDevices() async {
    calls.add('list');
    return clients;
  }

  @override
  Future<void> revoke(String clientId) async {
    calls.add('revoke $clientId');
    clients = [];
  }

  /// null: ajan ayarı desteklemiyor (telefon).
  AgentSettings? settings_ = const AgentSettings(
    elevationMethod: ElevationMethod.password,
  );

  /// Verilirse `setElevationMethod` bu hatayı fırlatır.
  Object? setError;

  @override
  Future<AgentSettings?> settings() async => settings_;
  @override
  Future<AgentSettings> setElevationMethod(ElevationMethod m) async {
    calls.add('elevation ${m.name}');
    if (setError != null) throw setError!;
    return settings_ = AgentSettings(
      elevationMethod: m,
      allowHiddenIndicator: settings_!.allowHiddenIndicator,
      allowSas: settings_!.allowSas,
      allowClipboard: settings_!.allowClipboard,
    );
  }

  @override
  Future<AgentSettings> setAllowHiddenIndicator(bool allow) async {
    calls.add('hidden $allow');
    if (setError != null) throw setError!;
    return settings_ = AgentSettings(
      elevationMethod: settings_!.elevationMethod,
      allowHiddenIndicator: allow,
      allowSas: settings_!.allowSas,
      allowClipboard: settings_!.allowClipboard,
    );
  }

  @override
  Future<AgentSettings> setAllowClipboard(bool allow) async {
    calls.add('clipboard $allow');
    if (setError != null) throw setError!;
    return settings_ = AgentSettings(
      elevationMethod: settings_!.elevationMethod,
      allowHiddenIndicator: settings_!.allowHiddenIndicator,
      allowSas: settings_!.allowSas,
      allowClipboard: allow,
    );
  }

  @override
  Future<AgentSettings> setAllowBluetooth(bool allow) async {
    calls.add('bluetooth $allow');
    return settings_ = AgentSettings(
      elevationMethod: settings_!.elevationMethod,
      allowBluetooth: allow,
    );
  }

  @override
  Future<AgentSettings> setAllowDirectCall(bool allow) async {
    calls.add('call $allow');
    return settings_ = AgentSettings(
      elevationMethod: settings_!.elevationMethod,
      allowDirectCall: allow,
    );
  }

  @override
  Future<AgentSettings> setAllowAudio(bool allow) async {
    calls.add('audio $allow');
    return settings_ = AgentSettings(
      elevationMethod: settings_!.elevationMethod,
      allowAudio: allow,
    );
  }

  @override
  Future<AgentSettings> setAllowSas(bool allow) async {
    calls.add('sas $allow');
    if (setError != null) throw setError!;
    return settings_ = AgentSettings(
      elevationMethod: settings_!.elevationMethod,
      allowHiddenIndicator: settings_!.allowHiddenIndicator,
      allowSas: allow,
      allowClipboard: settings_!.allowClipboard,
    );
  }
}

/// Yönetici Modu isteyen servis: açık değilken değişiklikler `admin_required` döner.
/// Ayarları kilitlenebilen telefon: Yönetici Modu yok, kilit doğrudan reddeder.
class PhoneFakeAdmin extends FakeAdmin implements LockGateway {
  @override
  final FakeLock lock = FakeLock();

  @override
  Future<void> revoke(String clientId) async {
    if (lock.now.effective && lock.now.permit == Duration.zero) {
      throw const RcRemoteException('permission_denied', 'Bu ayar kilitli', {
        'reason': 'locked',
      });
    }
    await super.revoke(clientId);
  }
}

class ElevatedFakeAdmin extends FakeAdmin
    implements ElevationGateway, MessageGateway, SupportGateway, LockGateway {
  @override
  final FakeLock lock = FakeLock();
  @override
  final FakeSupport support = FakeSupport();
  final chats = FakeChatStore();
  @override
  MessageApi chat(String clientId) => FakeMessages(chats, clientId, isPc: true);
  @override
  Future<List<ChatConversation>?> conversations() async => [
    for (final c in clients)
      ChatConversation(
        clientId: c.clientId,
        name: c.name,
        platform: c.platform,
        last: chats.of(c.clientId).lastOrNull,
        unread: chats.of(c.clientId).where((m) => !m.fromPc && !m.read).length,
      ),
  ];

  @override
  final FakeElevation elevation = FakeElevation();
  @override
  late final FakeAudit audit = FakeAudit(elevation);

  void _need() {
    if (!elevation.active) throw adminRequired;
  }

  @override
  Future<AgentSettings> setLanguage(String language) async {
    calls.add('language $language');
    return settings_!;
  }

  @override
  Future<AgentSettings> setStrictMode(bool on) async {
    _need();
    calls.add('strict $on');
    return settings_ = AgentSettings(
      elevationMethod: settings_!.elevationMethod,
      strictMode: on,
    );
  }

  @override
  Future<AgentSettings> setElevationIdle(int minutes) async {
    _need();
    calls.add('idle $minutes');
    return settings_ = AgentSettings(
      elevationMethod: settings_!.elevationMethod,
      elevationIdleMinutes: minutes,
    );
  }

  @override
  Future<PairingOffer> startPairing({Duration? guest}) async {
    _need();
    return super.startPairing();
  }

  @override
  Future<void> revoke(String clientId) async {
    _need();
    return super.revoke(clientId);
  }

  @override
  Future<AgentSettings> setAllowSas(bool allow) async {
    _need();
    calls.add('sas $allow');
    return settings_ = AgentSettings(
      elevationMethod: settings_!.elevationMethod,
      allowSas: allow,
      elevationIdleMinutes: settings_!.elevationIdleMinutes,
    );
  }
}

/// Kimliği [deviceId] olan yerel ajan.
FakeAdmin adminOf(String deviceId) => FakeAdmin()
  ..settings_ = AgentSettings(
    elevationMethod: ElevationMethod.password,
    deviceId: deviceId,
  );
