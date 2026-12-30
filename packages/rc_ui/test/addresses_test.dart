import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

/// Eşleşmiş cihazın birden çok adresi: evde yerel IP, dışarıda Tailscale.
void main() {
  const lan = (host: '192.168.1.20', port: 47800);
  const vpn = (host: '100.64.0.7', port: 47800);
  final both = agent('pc-1').mergeAddresses([vpn]); // birincil: lan

  Future<FakeGateway> open(
    WidgetTester t,
    FakeStore store,
    FakeGateway gw,
  ) async {
    tall(t);
    await t.pumpWidget(
      app(DeviceHarness(store.agents.single), store: store, gateway: gw),
    );
    await settle(t);
    return gw;
  }

  testWidgets('bütün adresler denenir; açılan birincil olur ve gösterilir', (
    t,
  ) async {
    final store = FakeStore([both]);
    final gw = FakeGateway()
      ..hostErrors['192.168.1.20:47800'] = const RcUnreachableException(
        '192.168.1.20',
        47800,
      );
    await open(t, store, gw);
    expect(gw.openedHosts, ['192.168.1.20:47800', '100.64.0.7:47800']);
    expect(find.byType(PhoneOverview), findsOneWidget);
    expect(store.agents.single.host, vpn.host);
    expect(store.agents.single.altAddresses, [lan]);
    await openDetails(t);
    expect(find.text('100.64.0.7:47800'), findsOneWidget);
  });

  testWidgets('adlandırılmış adres cihaz sayfasında adıyla görünür', (t) async {
    final store = FakeStore([both.withAddressName(lan, 'Ev')]);
    final gw = FakeGateway()
      ..hostErrors['100.64.0.7:47800'] = const RcUnreachableException(
        '100.64.0.7',
        47800,
      );
    await open(t, store, gw);
    await openDetails(t);
    expect(find.text('Ev'), findsOneWidget);
    expect(find.text('192.168.1.20:47800'), findsNothing);
  });

  testWidgets('hepsi başarısızsa birincilin hatası gösterilir', (t) async {
    final store = FakeStore([both]);
    final gw = FakeGateway()
      ..hostErrors['192.168.1.20:47800'] = const RcUnreachableException(
        '192.168.1.20',
        47800,
      )
      // Eski ek adreste artık başka bir cihaz var: "kimlik değişti" yanıltıcı olurdu.
      ..hostErrors['100.64.0.7:47800'] = const RcPinMismatchException('a', 'b');
    await open(t, store, gw);
    expect(find.textContaining('Cihaza ulaşılamadı'), findsOneWidget);
    expect(find.textContaining('kimliği değişti'), findsNothing);
    expect(store.agents.single.host, lan.host);
  });

  testWidgets('birincil açılırsa kayıt değişmez', (t) async {
    final store = FakeStore([both]);
    final gw = FakeGateway()
      ..hostErrors['100.64.0.7:47800'] = const RcUnreachableException(
        '100.64.0.7',
        47800,
      );
    await open(t, store, gw);
    expect(find.byType(PhoneOverview), findsOneWidget);
    expect(store.agents.single.addresses, [lan, vpn]);
  });

  test('aynı kimlikle yeniden eşleştirme eski adresleri korur', () async {
    final store = FakeStore([agent('pc-1')]);
    final c = ProviderContainer(
      overrides: [
        pairedAgentStoreProvider.overrideWithValue(store),
        agentDiscoveryProvider.overrideWithValue(FakeDiscovery()),
      ],
    );
    addTearDown(c.dispose);
    await c.read(pairedAgentsProvider.future);
    await c
        .read(pairedAgentsProvider.notifier)
        .add(agent('pc-1', host: vpn.host));
    expect(store.agents.single.addresses, [vpn, lan]);

    // Başka kimlik (yeniden kurulmuş cihaz): eski adresler taşınmaz.
    await c
        .read(pairedAgentsProvider.notifier)
        .add(
          PairedAgent(
            deviceId: 'pc-1',
            name: 'PC',
            host: '10.0.0.5',
            port: 47800,
            fingerprint: 'cd' * 32,
            token: 'yeni',
          ),
        );
    expect(store.agents.single.addresses, [(host: '10.0.0.5', port: 47800)]);
  });
}
