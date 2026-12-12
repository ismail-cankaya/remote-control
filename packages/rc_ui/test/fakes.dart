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

  String? name;
  @override
  Future<String?> clientName() async => name;
  @override
  Future<void> setClientName(String n) async => name = n;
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

const sampleInfo = DeviceInfo(
  deviceId: 'pc-1',
  deviceName: 'Çalışma Masası PC',
  platform: 'windows',
  osVersion: 'Windows 11 Pro (26200)',
  appVersion: '0.1.0',
);

const allCaps = [
  Cap.powerShutdown,
  Cap.powerRestart,
  Cap.powerSleep,
  Cap.powerHibernate,
  Cap.powerLogoff,
  Cap.powerLock,
  Cap.systemInfo,
  Cap.processList,
  Cap.processKill,
  Cap.audioVolume,
  Cap.audioMedia,
];

const sessionCaps = {
  Cap.powerLogoff,
  Cap.powerLock,
  Cap.audioVolume,
  Cap.audioMedia,
};

/// [session] false ise oturum gerektirenler no_session; [except] unsupported.
Capabilities caps({bool session = true, Set<String> except = const {}}) =>
    Capabilities(
      states: {
        for (final c in allCaps)
          c: except.contains(c)
              ? CapabilityState.unsupported
              : (!session && sessionCaps.contains(c))
              ? CapabilityState.noSession
              : CapabilityState.available,
      },
      sessionActive: session,
      user: session ? 'İsmail' : null,
    );

SystemInfo sampleSys({BatteryInfo? battery, String? window}) => SystemInfo(
  hostname: 'MASAUSTU',
  osVersion: 'Windows 11 Pro (26200)',
  uptime: const Duration(seconds: 5400),
  cpu: const CpuInfo('AMD Ryzen 7', 16, 12),
  memory: const MemoryInfo(34359738368, 12884901888),
  disks: const [DiskInfo('C:', 'Sistem', 1000202039296, 402653184000)],
  network: const [
    NetInfo('Wi-Fi', ['192.168.1.20'], 1200, 800),
  ],
  battery: battery,
  activeWindow: window,
);

class FakeAgentSession implements AgentSession {
  FakeAgentSession({
    Capabilities? capabilities,
    SystemInfo? sys,
    this.audioState = const AudioState(35, false),
    this.pending,
    this.procs = const [],
  }) : currentCaps = capabilities ?? caps(),
       sys = sys ?? sampleSys();

  Capabilities currentCaps;
  SystemInfo sys;
  AudioState audioState;
  PowerPending? pending;
  List<ProcessInfo> procs;
  final calls = <String>[];
  var sysCalls = 0;
  var procCalls = 0;
  var closed = false;

  /// Verilirse eylemler (güç, ses, işlem) bu hatayı fırlatır.
  Object? actionError;

  /// Verilirse yalnız `cancelPower` bu hatayı fırlatır.
  Object? cancelError;
  final changes = StreamController<Capabilities>.broadcast();
  final _done = Completer<void>();

  void drop() {
    if (!_done.isCompleted) _done.complete();
  }

  Future<void> _act(String call) async {
    calls.add(call);
    if (actionError != null) throw actionError!;
  }

  @override
  DeviceInfo get info => sampleInfo;
  @override
  Future<void> get done => _done.future;
  @override
  Future<Capabilities> capabilities() async => currentCaps;
  @override
  Stream<Capabilities> get capabilityChanges => changes.stream;
  @override
  Future<DateTime> shutdown({int delaySeconds = 0, bool force = false}) async {
    await _act('shutdown:$delaySeconds:$force');
    final at = DateTime.now().toUtc().add(Duration(seconds: delaySeconds));
    if (delaySeconds > 0) pending = PowerPending(PowerAction.shutdown, at);
    return at;
  }

  @override
  Future<DateTime> restart({int delaySeconds = 0, bool force = false}) async {
    await _act('restart:$delaySeconds:$force');
    final at = DateTime.now().toUtc().add(Duration(seconds: delaySeconds));
    if (delaySeconds > 0) pending = PowerPending(PowerAction.restart, at);
    return at;
  }

  @override
  Future<bool> cancelPower() async {
    await _act('cancelPower');
    if (cancelError != null) throw cancelError!;
    final had = pending != null;
    pending = null;
    return had;
  }

  @override
  Future<PowerPending?> powerState() async => pending;
  @override
  Future<void> sleep() => _act('sleep');
  @override
  Future<void> hibernate() => _act('hibernate');
  @override
  Future<void> logoff({bool force = false}) => _act('logoff:$force');
  @override
  Future<void> lock() => _act('lock');
  @override
  Future<SystemInfo> systemInfo() async {
    sysCalls++;
    return sys;
  }

  @override
  Future<List<ProcessInfo>> processes() async {
    procCalls++;
    return procs;
  }

  @override
  Future<void> killProcess(int pid, {String? name}) async {
    await _act('kill:$pid:$name');
    procs = [
      for (final p in procs)
        if (p.pid != pid) p,
    ];
  }

  @override
  Future<AudioState> audio() async => audioState;
  @override
  Future<AudioState> setVolume(int volume) async {
    await _act('setVolume:$volume');
    return audioState = AudioState(volume, audioState.muted);
  }

  @override
  Future<AudioState> setMuted(bool muted) async {
    await _act('setMuted:$muted');
    return audioState = AudioState(audioState.volume, muted);
  }

  @override
  Future<void> mediaKey(MediaKey key) => _act('media:${key.name}');
  @override
  Future<void> close() async {
    closed = true;
    drop();
  }
}

class FakeGateway implements AgentGateway {
  FakeGateway({
    List<FakeAgentSession>? sessions,
    this.openError,
    this.openDelay = Duration.zero,
    this.sas,
  }) : sessions = sessions ?? [FakeAgentSession()];
  final List<FakeAgentSession> sessions;
  final Object? openError;
  final Duration openDelay;
  final SasSession? sas;
  var openCalls = 0;
  final sasCalls = <String>[];

  FakeAgentSession get session =>
      sessions[(openCalls - 1).clamp(0, sessions.length - 1)];

  @override
  Future<AgentSession> open(PairedAgent a) async {
    openCalls++;
    await Future<void>.delayed(openDelay);
    if (openError != null) throw openError!;
    return session;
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

/// Paneldeki tüm bölümler ekrana sığsın (dokunma testleri için).
void tall(WidgetTester t) {
  t.view.physicalSize = const Size(1000, 4000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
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
