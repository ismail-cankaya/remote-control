import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_desktop/app.dart';
import 'package:rc_ui/rc_ui.dart';

const _phone = PairedAgent(
  deviceId: 'phone-1',
  name: 'Telefonum',
  host: '192.168.1.30',
  port: 47800,
  fingerprint: 'bb',
  token: 't',
);

class _Store implements PairedAgentStore {
  @override
  Future<List<PairedAgent>> load() async => const [_phone];
  @override
  Future<void> save(List<PairedAgent> agents) async {}
  @override
  Future<String> clientId() async => 'c';
  @override
  Future<String?> clientName() async => null;
  @override
  Future<void> setClientName(String name) async {}
}

class _Discovery implements AgentDiscovery {
  @override
  Stream<List<DiscoveredAgent>> watch() => Stream.value(const []);
}

/// Yalnız Ekran sekmesinin kullandığı üyeleri olan Android oturumu; diğer çağrılar hata döner
/// (panelin diğer bölümleri hata metni gösterir).
class _AndroidSession implements AgentSession {
  final calls = <String>[];
  final _done = Completer<void>();
  final events = StreamController<ScreenEvent>.broadcast();

  @override
  DeviceInfo get info => const DeviceInfo(
    deviceId: 'phone-1',
    deviceName: 'Telefonum',
    platform: 'android',
    osVersion: 'Android 15 (API 35)',
    appVersion: '0.6.0',
  );
  @override
  Future<void> get done => _done.future;
  @override
  Future<Capabilities> capabilities() async => const Capabilities(
    states: {
      Cap.screenView: CapabilityState.available,
      Cap.screenControl: CapabilityState.available,
      Cap.androidGlobalAction: CapabilityState.available,
      Cap.powerLock: CapabilityState.available,
    },
    sessionActive: true,
  );
  @override
  Stream<Capabilities> get capabilityChanges => const Stream.empty();
  @override
  Future<List<MonitorInfo>> screenMonitors() async => const [
    MonitorInfo(
      index: 0,
      name: 'Telefon ekranı',
      x: 0,
      y: 0,
      width: 1080,
      height: 2400,
      primary: true,
    ),
  ];
  @override
  Future<ScreenOffer> screenStart({
    int monitor = 0,
    ScreenQuality quality = ScreenQuality.medium,
    bool hideIndicator = false,
  }) async {
    calls.add('start:$monitor:$hideIndicator');
    return const ScreenOffer(
      sdp: 'v=0 teklif',
      encoder: 'h264_hw',
      width: 864,
      height: 1920,
      fps: 30,
    );
  }

  @override
  Future<void> screenAnswer(String sdp) async => calls.add('answer');
  @override
  Future<void> screenStop() async => calls.add('stop');
  @override
  Stream<ScreenEvent> get screenEvents => events.stream;
  @override
  Future<void> globalAction(GlobalAction a) async => calls.add(a.name);
  @override
  Future<void> lock() async => calls.add('lock');
  @override
  Future<void> close() async {
    if (!_done.isCompleted) _done.complete();
  }

  @override
  dynamic noSuchMethod(Invocation i) => i.isGetter
      ? const Stream<Never>.empty()
      : Future<Never>.error(UnimplementedError('${i.memberName}'));
}

class _Gateway implements AgentGateway {
  @override
  Future<AgentSession> openBluetooth(PairedAgent a, int port) =>
      throw UnimplementedError();

  @override
  Future<bool> reachable(PairedAgent a) async => false;

  _Gateway(this.session);
  final _AndroidSession session;
  @override
  Future<AgentSession> open(PairedAgent a) async => session;
  @override
  Future<SasSession> beginSas({
    required String host,
    required int port,
    required String code,
  }) => throw UnimplementedError();
  @override
  Future<PairedAgent> pairWithQr(String uri) => throw UnimplementedError();
}

class _Peer implements ScreenPeer {
  final _state = StreamController<PeerState>.broadcast();
  @override
  Future<String> answer(String offerSdp) async {
    scheduleMicrotask(() => _state.add(PeerState.connected));
    return 'v=0 cevap';
  }

  @override
  Future<Uint8List?> captureFrame() async => null;
  @override
  Widget view() => const ColoredBox(key: Key('fakeVideo'), color: Colors.black);
  @override
  void send(InputEvent e) {}
  @override
  Stream<ScreenStats> get stats => const Stream.empty();
  @override
  Stream<PeerState> get state => _state.stream;
  @override
  Stream<Uint8List?> get recording => const Stream.empty();
  @override
  Future<void> close() async {}
}

void main() {
  testWidgets('Android cihaz: Ekran sekmesi ve yan çubuklu görünüm', (t) async {
    t.view.physicalSize = const Size(1280, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final session = _AndroidSession();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          pairedAgentStoreProvider.overrideWithValue(_Store()),
          agentDiscoveryProvider.overrideWithValue(_Discovery()),
          agentGatewayProvider.overrideWithValue(_Gateway(session)),
          screenPeerFactoryProvider.overrideWithValue(_Peer.new),
          adminGatewayProvider.overrideWith(
            (ref) => throw const RcUnreachableException('127.0.0.1', 47801),
          ),
        ],
        child: const RcDesktopApp(),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Telefonum').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Ekran').first);
    await t.pumpAndSettle();
    expect(find.text('Yönetici olarak bağlan'), findsNothing);
    await t.tap(find.text('Yayını başlat'));
    await t.pumpAndSettle();
    expect(session.calls, ['start:0:false', 'answer']);
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    expect(find.byType(AndroidSideBar), findsOneWidget);
    expect(find.byType(SpecialKeysBar), findsNothing);
    await t.tap(find.byTooltip('Ana ekran'));
    await t.pump();
    expect(session.calls.last, 'home');
  });
}
