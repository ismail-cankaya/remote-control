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

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  }

  AgentSessionNotifier notifier(ProviderContainer c) =>
      c.read(agentSessionProvider('pc-1').notifier);
  LinkChoiceState choice(ProviderContainer c) =>
      c.read(linkChoiceProvider('pc-1'));

  test('elle Bluetooth: ağ varken de kalır, Otomatik ağa döndürür', () async {
    gateway.up = true;
    final c = make();
    final lan = await open(c) as FakeAgentSession;
    await notifier(c).choose(LinkChoice.bluetooth);
    expect(path(c), LinkPath.bluetooth);
    expect(
      identical(
        c.read(agentSessionProvider('pc-1')).value,
        gateway.bluetoothSession,
      ),
      isTrue,
    );
    expect(lan.closed, isFalse, reason: 'bekleyen istekler biter');
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(path(c), LinkPath.bluetooth, reason: 'kendiliğinden dönülmez');
    await notifier(c).choose(LinkChoice.auto);
    expect(path(c), LinkPath.network);
  });

  test('elle seçilen yol açılamazsa eski bağlantı ve seçim kalır', () async {
    for (final e in [
      const RcUnreachableException('Bluetooth', 0, 'off'),
      const RcPinMismatchException('a', 'b'),
    ]) {
      gateway.bluetoothError = e;
      final c = make();
      final s = await open(c);
      await expectLater(
        notifier(c).choose(LinkChoice.bluetooth),
        throwsA(same(e)),
      );
      expect(path(c), LinkPath.network);
      expect(choice(c).choice, LinkChoice.auto);
      expect(identical(c.read(agentSessionProvider('pc-1')).value, s), isTrue);
    }
  });

  test('seçilen yol koparsa Otomatik’e döner ve bildirir', () async {
    final c = make();
    await open(c);
    await notifier(c).choose(LinkChoice.bluetooth);
    gateway.bluetoothError = const RcUnreachableException('Bluetooth', 0, 'x');
    gateway.bluetoothSession!.drop();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(choice(c), (choice: LinkChoice.auto, fellBack: true));
    expect(path(c), LinkPath.network);
    expect(c.read(linkStatusProvider('pc-1')).reconnecting, isFalse);
  });

  test('Wi-Fi seçiliyken kopunca önce ağ, olmazsa Bluetooth', () async {
    final c = make();
    final s = await open(c) as FakeAgentSession;
    await notifier(c).choose(LinkChoice.network);
    gateway.openError = _down;
    s.drop();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(choice(c).fellBack, isTrue);
    expect(path(c), LinkPath.bluetooth);
  });

  test('arka arkaya seçimde sonuncusu geçerlidir', () async {
    final c = make();
    await open(c);
    await Future.wait([
      notifier(c).choose(LinkChoice.bluetooth),
      notifier(c).choose(LinkChoice.network),
    ]);
    expect(choice(c).choice, LinkChoice.network);
    expect(path(c), LinkPath.network);
    expect(gateway.bluetoothSession?.closed ?? true, isTrue);
  });

  testWidgets('bağlantı yolu düğmesi', (t) async {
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
    await t.tap(find.byTooltip('Bağlantı yolu'));
    await settle(t);
    expect(find.textContaining('Kullanılıyor'), findsOne);
    await t.tap(find.text('Bluetooth'));
    await settle(t);
    expect(find.textContaining('Bluetooth ile bağlı'), findsOne);
    gateway.openError = _down;
    await t.tap(find.byTooltip('Bağlantı yolu'));
    await settle(t);
    await t.tap(find.text('Wi-Fi / ağ'));
    await settle(t);
    expect(find.textContaining('Önceki bağlantı sürüyor'), findsOne);
    expect(find.textContaining('Bluetooth ile bağlı'), findsOne);
    await end(t);
  });

  group('bilgisayardan telefona', () {
    final phone = agent('pc-1').copyWith(platform: 'android');

    test('eşli telefonlar denenir, doğru çıkan adres saklanır', () async {
      gateway.openError = _down;
      tunnel = FakeTunnel(paired: ['T1', 'T2'])..dead.add('T1');
      final c = make(a: phone);
      await open(c);
      expect(path(c), LinkPath.bluetooth);
      expect(tunnel.opened, ['T1', 'T2']);
      await pumpEventQueue();
      final a = (await c.read(pairedAgentsProvider.future)).single;
      expect(a.bluetoothAddress, 'T2');
    });

    test('tahmin edilen adreste başka telefon çıkarsa ağın hatası', () async {
      gateway
        ..openError = _down
        ..bluetoothError = const RcPinMismatchException('a', 'b');
      tunnel = FakeTunnel(paired: ['T1']);
      await expectLater(open(make(a: phone)), throwsA(same(_down)));
      expect(store.agents.single.bluetoothAddress, isNull);
    });

    test('bilgisayara Bluetooth’tan bağlanılmaz', () async {
      gateway.openError = _down;
      tunnel = FakeTunnel(paired: ['T1']);
      await expectLater(open(make()), throwsA(same(_down)));
      expect(tunnel.opened, isEmpty);
    });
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
