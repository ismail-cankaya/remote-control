import 'dart:async';

import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

class FakeAdmin implements AdminGateway {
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
  Future<PairingOffer> startPairing() async {
    calls.add('start');
    return PairingOffer(
      code: '042684',
      qrUri: 'rcontrol://pair?v=1&host=1.2.3.4',
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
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

/// Kimliği [deviceId] olan yerel ajan.
FakeAdmin adminOf(String deviceId) => FakeAdmin()
  ..settings_ = AgentSettings(
    elevationMethod: ElevationMethod.password,
    deviceId: deviceId,
  );
