import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

const _bt = 'C0:FF:EE:00:00:01';
const _down = RcUnreachableException('192.168.1.5', 47800, 'yok');

void main() {
  late FakeGateway gateway;
  late FakeTunnel tunnel;
  late FakeStore store;

  ProviderContainer make({
    PairedAgent? a,
    List<BtHost> hosts = const [],
    Duration probe = const Duration(milliseconds: 20),
  }) {
    TestWidgetsFlutterBinding.ensureInitialized();
    store = FakeStore([a ?? agent('pc-1').copyWith(bluetoothAddress: _bt)]);
    final c = ProviderContainer(
      overrides: [
        initialAppPrefsProvider.overrideWithValue(const AppPrefs()),
        appPrefsStoreProvider.overrideWithValue(FakePrefsStore()),
        pairedAgentStoreProvider.overrideWithValue(store),
        agentDiscoveryProvider.overrideWithValue(FakeDiscovery()),
        agentGatewayProvider.overrideWithValue(gateway),
        bluetoothTunnelProvider.overrideWithValue(tunnel),
        btInputDeviceProvider.overrideWithValue(
          FakeBtInputDevice()..paired = hosts,
        ),
        networkProbeIntervalProvider.overrideWithValue(probe),
        reconnectDelayProvider.overrideWithValue(
          (_) => const Duration(milliseconds: 1),
        ),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<AgentSession> open(ProviderContainer c) {
    c.listen(agentSessionProvider('pc-1'), (_, _) {}, onError: (_, _) {});
    c.listen(linkPathProvider('pc-1'), (_, _) {});
    return c.read(agentSessionProvider('pc-1').future);
  }

  LinkPath path(ProviderContainer c) => c.read(linkPathProvider('pc-1'));

  setUp(() {
    gateway = FakeGateway()..up = false;
    tunnel = FakeTunnel();
  });

  test('ağ varken Bluetooth hiç denenmez', () async {
    final c = make();
    await open(c);
    expect(path(c), LinkPath.network);
    expect(tunnel.opened, isEmpty);
  });

  test('ağ yoksa kendiliğinden Bluetooth; ağ gelince geri döner', () async {
    gateway.openError = _down;
    final c = make();
    final bt = await open(c);
    expect(identical(bt, gateway.bluetoothSession), isTrue);
    expect(path(c), LinkPath.bluetooth);
    expect(tunnel.opened, [_bt]);
    expect(gateway.bluetoothPorts, [5001]);

    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(path(c), LinkPath.bluetooth, reason: 'ağ hâlâ yok');

    gateway
      ..openError = null
      ..up = true;
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(path(c), LinkPath.network);
    final now = c.read(agentSessionProvider('pc-1')).value;
    expect(identical(now, gateway.session), isTrue);
    expect(
      gateway.bluetoothSession!.closed,
      isFalse,
      reason: 'bekleyen istekler eski oturumda biter',
    );
    final calls = gateway.openCalls;
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(gateway.openCalls, calls, reason: 'ağdayken yoklanmaz');
    c.dispose();
    expect(gateway.bluetoothSession!.closed, isTrue);
  });

  test('ağ geldi sanılıp açılamazsa Bluetooth sürer', () async {
    gateway
      ..openError = _down
      ..up = true;
    final c = make();
    final bt = await open(c);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(identical(c.read(agentSessionProvider('pc-1')).value, bt), isTrue);
    expect(tunnel.opened, hasLength(1));
  });

  test('parmak izi ve iptal hatasında yol değiştirilmez', () async {
    for (final e in [
      const RcPinMismatchException('a', 'b'),
      const RcPairingException('revoked'),
    ]) {
      gateway.openError = e;
      await expectLater(open(make()), throwsA(same(e)));
    }
    expect(tunnel.opened, isEmpty);
  });

  test('Bluetooth’ta yanlış bilgisayar çıkarsa uyarı gizlenmez', () async {
    gateway
      ..openError = _down
      ..bluetoothError = const RcPinMismatchException('a', 'b');
    await expectLater(open(make()), throwsA(isA<RcPinMismatchException>()));
  });

  test('Bluetooth da yoksa ağın hatası gösterilir', () async {
    gateway.openError = _down;
    tunnel.error = const RcUnreachableException('Bluetooth', 0, 'off');
    await expectLater(open(make()), throwsA(same(_down)));
  });

  test('adres bilinmiyorsa aynı adlı eşli bilgisayar', () async {
    gateway.openError = _down;
    final a = agent('pc-1');
    final c = make(
      a: a,
      hosts: [
        BtHost('X', a.name, computer: true),
        const BtHost('Y', 'Kulaklık', computer: false),
      ],
    );
    await open(c);
    expect(tunnel.opened, ['X']);
  });

  test('telefona Bluetooth’tan bağlanılmaz', () async {
    gateway.openError = _down;
    final a = agent('pc-1')
        .copyWith(platform: 'android', bluetoothAddress: _bt);
    await expectLater(open(make(a: a)), throwsA(same(_down)));
    expect(tunnel.opened, isEmpty);
  });

  test('öteki yolun adresi öğrenilir', () async {
    gateway
      ..openError = _down
      ..bluetoothSession = FakeAgentSession(
        info: const DeviceInfo(
          deviceId: 'pc-1',
          deviceName: 'PC',
          platform: 'windows',
          osVersion: 'Windows 11',
          appVersion: '1.15.1',
          bluetoothAddress: 'C0:FF:EE:00:00:02',
          lanAddress: (host: '10.0.0.9', port: 47800),
        ),
      );
    final c = make();
    await open(c);
    await pumpEventQueue();
    final a = (await c.read(pairedAgentsProvider.future)).single;
    expect(a.bluetoothAddress, 'C0:FF:EE:00:00:02');
    expect(a.addresses, contains((host: '10.0.0.9', port: 47800)));
    expect(a.addresses.first, isNot((host: '10.0.0.9', port: 47800)));
  });

  const info = DeviceInfo(
    deviceId: 'pc-9',
    deviceName: 'OFIS',
    platform: 'windows',
    osVersion: 'Windows 11',
    appVersion: '1.15.1',
    bluetoothAddress: _bt,
    lanAddress: (host: '10.0.0.9', port: 47801),
  );

  Future<void> pairOver(WidgetTester t, FakeStore into) async {
    gateway = FakeGateway(
      sas: FakeSasSession(
        '042684',
        result: agent('pc-9', name: 'OFIS', host: '127.0.0.1'),
      ),
    )..bluetoothSession = FakeAgentSession(info: info);
    await t.pumpWidget(
      app(
        const DevicesScreen(),
        store: into,
        gateway: gateway,
        tunnel: tunnel,
        btInput: FakeBtInputDevice()
          ..paired = const [BtHost(_bt, 'OFIS', computer: true)],
      ),
    );
    await settle(t);
    await t.tap(find.text('OFIS'));
    await settle(t);
    expect(find.byKey(const Key('host')), findsNothing);
    await t.enterText(find.byKey(const Key('code')), '123456');
    await t.tap(find.text('Bağlan'));
    await settle(t);
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  }

  testWidgets(
    'ilk eşleşme Bluetooth’tan: kod onayı kalır, Wi-Fi adresi yazılır',
    (t) async {
      final s = FakeStore();
      await pairOver(t, s);
      expect(gateway.sasCalls, ['127.0.0.1:5001/123456']);
      expect(find.text('042 684'), findsOneWidget);
      expect(s.agents, isEmpty, reason: 'onaydan önce kaydedilmez');
      await t.tap(find.text('Kodlar aynı'));
      await settle(t);
      final a = s.agents.single;
      expect(a.addresses, [(host: '10.0.0.9', port: 47801)]);
      expect(a.bluetoothAddress, _bt);
      await end(t);
    },
  );

  testWidgets('Bluetooth’tan ulaşılamazsa ne yapılacağı yazar', (t) async {
    tunnel.error = const RcUnreachableException('Bluetooth', 0, 'off');
    await pairOver(t, FakeStore());
    expect(
      find.textContaining('Bluetooth’tan ulaşılamadı'.replaceAll('’', "'")),
      findsOne,
    );
    expect(gateway.sasCalls, isEmpty);
    await end(t);
  });

  testWidgets('Bluetooth’tayken durum yazar, Wi-Fi isteyenler soluktur', (
    t,
  ) async {
    t.view.physicalSize = const Size(1200, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final all = caps();
    gateway
      ..openError = _down
      ..bluetoothSession = FakeAgentSession(
        capabilities: Capabilities(
          states: {
            ...all.states,
            for (final c in [
              Cap.fsRead,
              Cap.screenView,
              Cap.gamepadControl,
              Cap.backupPhotos,
            ])
              c: CapabilityState.needsNetwork,
          },
          sessionActive: true,
          bluetooth: true,
        ),
      );
    final a = agent('pc-1')
        .copyWith(platform: 'windows', bluetoothAddress: _bt);
    await t.pumpWidget(
      app(
        DeviceHarness(a),
        store: FakeStore([a]),
        gateway: gateway,
        tunnel: tunnel,
        btInput: FakeBtInputDevice(),
      ),
    );
    await settle(t);
    expect(find.textContaining('Bluetooth ile bağlı'), findsOne);
    expect(find.text('Wi-Fi gerekir'), findsAtLeast(2));
    await t.tap(find.text('Oyun kolu'));
    await settle(t);
    expect(find.text('Bluetooth ile kullan'), findsOne);
    await end(t);
  });
}
