import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

const fp = 'abababababababababababababababababababababababababababababababab';

PairedAgent agent(
  String id, {
  String name = 'Çalışma Masası PC',
  String host = '192.168.1.20',
}) => PairedAgent(
  deviceId: id,
  name: name,
  host: host,
  port: 47800,
  fingerprint: fp,
  token: 't-$id',
);

class FakeStore implements PairedAgentStore {
  FakeStore([List<PairedAgent>? initial]) : agents = [...?initial];
  List<PairedAgent> agents;
  @override
  Future<List<PairedAgent>> load() async => [...agents];
  @override
  Future<void> save(List<PairedAgent> a) async => agents = [...a];
  @override
  Future<String> clientId() async => 'client-1';
}

class FakeDiscovery implements AgentDiscovery {
  FakeDiscovery([this.initial = const []]);
  final List<DiscoveredAgent> initial;
  @override
  Stream<List<DiscoveredAgent>> watch() => Stream.value(initial);
}

class FakeSasSession implements SasSession {
  FakeSasSession(this.sas, {this.result, this.delay = Duration.zero});
  @override
  final String sas;
  final PairedAgent? result;
  final Duration delay;
  var cancelled = false;
  @override
  Future<PairedAgent> confirm() async {
    await Future<void>.delayed(delay);
    return result!;
  }

  @override
  Future<void> cancel() async => cancelled = true;
}

class FakeGateway implements AgentGateway {
  FakeGateway({
    this.info,
    this.infoError,
    this.infoDelay = Duration.zero,
    this.sas,
  });
  final DeviceInfo? info;
  final Object? infoError;
  final Duration infoDelay;
  final SasSession? sas;
  var infoCalls = 0;
  final sasCalls = <String>[];

  @override
  Future<DeviceInfo> deviceInfo(PairedAgent a) async {
    infoCalls++;
    await Future<void>.delayed(infoDelay);
    if (infoError != null) throw infoError!;
    return info!;
  }

  @override
  Future<SasSession> beginSas({
    required String host,
    required int port,
    required String code,
  }) async {
    sasCalls.add('$host:$port/$code');
    return sas!;
  }

  @override
  Future<PairedAgent> pairWithQr(String uri) async => agent('qr');
}

Widget app(
  Widget home, {
  PairedAgentStore? store,
  AgentDiscovery? discovery,
  AgentGateway? gateway,
}) => ProviderScope(
  overrides: [
    pairedAgentStoreProvider.overrideWithValue(store ?? FakeStore()),
    agentDiscoveryProvider.overrideWithValue(discovery ?? FakeDiscovery()),
    agentGatewayProvider.overrideWithValue(gateway ?? FakeGateway()),
  ],
  child: MaterialApp(
    locale: const Locale('tr'),
    localizationsDelegates: RcLocalizations.localizationsDelegates,
    supportedLocales: RcLocalizations.supportedLocales,
    theme: buildRcTheme(Brightness.light),
    home: home,
  ),
);

Future<void> settle(WidgetTester t) async {
  await t.pump();
  await t.pumpAndSettle();
}
