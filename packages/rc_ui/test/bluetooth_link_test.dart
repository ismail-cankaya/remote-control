import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

class _Tunnel implements BluetoothTunnel {
  final opened = <String>[];
  Object? error;
  @override
  Future<int> open(String address) async {
    opened.add(address);
    if (error case final e?) throw e;
    return 5000 + opened.length;
  }
}

const _bt = 'C0:FF:EE:00:00:01';
const _down = RcUnreachableException('192.168.1.5', 47800, 'yok');

void main() {
  late FakeGateway gateway;
  late _Tunnel tunnel;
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
    tunnel = _Tunnel();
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
}
