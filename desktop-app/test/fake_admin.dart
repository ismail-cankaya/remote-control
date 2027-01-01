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
  Future<PairingOffer> startPairing({Duration? guest}) async {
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

  var settings_ = const AgentSettings(
    elevationMethod: ElevationMethod.password,
  );
  @override
  Future<AgentSettings?> settings() async => settings_;
  @override
  Future<AgentSettings> setElevationMethod(ElevationMethod m) async {
    calls.add('elevation ${m.name}');
    return settings_ = AgentSettings(
      elevationMethod: m,
      allowHiddenIndicator: settings_.allowHiddenIndicator,
    );
  }

  @override
  Future<AgentSettings> setAllowHiddenIndicator(bool allow) async {
    calls.add('hidden $allow');
    return settings_ = AgentSettings(
      elevationMethod: settings_.elevationMethod,
      allowHiddenIndicator: allow,
    );
  }

  @override
  Future<AgentSettings> setAllowClipboard(bool allow) async {
    calls.add('clipboard $allow');
    return settings_ = AgentSettings(
      elevationMethod: settings_.elevationMethod,
      allowClipboard: allow,
    );
  }

  @override
  Future<AgentSettings> setAllowBluetooth(bool allow) async {
    calls.add('bluetooth $allow');
    return settings_ = AgentSettings(
      elevationMethod: settings_.elevationMethod,
      allowBluetooth: allow,
    );
  }

  @override
  Future<AgentSettings> setAllowDirectCall(bool allow) async {
    calls.add('call $allow');
    return settings_ = AgentSettings(
      elevationMethod: settings_.elevationMethod,
      allowDirectCall: allow,
    );
  }

  @override
  Future<AgentSettings> setAllowAudio(bool allow) async {
    calls.add('audio $allow');
    return settings_ = AgentSettings(
      elevationMethod: settings_.elevationMethod,
      allowAudio: allow,
    );
  }

  @override
  Future<AgentSettings> setAllowSas(bool allow) async {
    calls.add('sas $allow');
    return settings_ = AgentSettings(
      elevationMethod: settings_.elevationMethod,
      allowSas: allow,
    );
  }
}
