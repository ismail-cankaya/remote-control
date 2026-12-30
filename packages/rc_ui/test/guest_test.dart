import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/screens/settings/controllers_settings.dart';

import 'fake_admin.dart';
import 'fakes.dart';

PairedAgent guestAgent(Duration left) => PairedAgent(
  deviceId: 'pc-1',
  name: 'Salon PC',
  host: '192.168.1.20',
  port: 47800,
  fingerprint: fp,
  token: 't',
  guestUntil: DateTime.now().add(left),
);

const guestCaps = Capabilities(
  states: {Cap.screenView: CapabilityState.available},
  sessionActive: true,
  user: null,
  guest: true,
);

void main() {
  group('misafir olarak', () {
    late FakeAgentSession session;
    late FakeScreenPeer peer;
    Future<void> open(WidgetTester t, {bool desktop = false}) async {
      t.view.physicalSize = const Size(1000, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final a = guestAgent(const Duration(minutes: 30));
      session = FakeAgentSession(capabilities: guestCaps);
      peer = FakeScreenPeer();
      await t.pumpWidget(
        app(
          DeviceHarness(a),
          store: FakeStore([a]),
          gateway: FakeGateway(sessions: [session]),
          screenPeer: () => peer,
          tray: desktop ? FakeTray() : null,
        ),
      );
      await settle(t);
    }

    testWidgets('yalnız kalan süre ve ekran izleme görünür', (t) async {
      await open(t);
      expect(find.textContaining('Misafir · 30 dk kaldı'), findsOneWidget);
      expect(find.text('Yayını başlat'), findsOneWidget);
      expect(find.text('Yönetici olarak bağlan'), findsNothing);
      expect(find.text('Dosyalar'), findsNothing);
      expect(find.text('Güç'), findsNothing);
    });

    for (final desktop in [false, true]) {
      testWidgets('dokunma ve düğmeler yok (masaüstü: $desktop)', (t) async {
        await open(t, desktop: desktop);
        await t.tap(find.text('Yayını başlat'));
        await settle(t);
        expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
        expect(find.text('Yalnız izleme'), findsOneWidget);
        for (final tip in [
          'Klavye',
          'Ekranı kaydet',
          'Bilgisayarı kilitle',
          'Ctrl+Alt+Del gönder',
        ]) {
          expect(find.byTooltip(tip), findsNothing, reason: tip);
        }
        final at = t.getCenter(find.byKey(const Key('fakeVideo')));
        await t.tapAt(at);
        await t.tapAt(at, kind: PointerDeviceKind.mouse);
        await settle(t);
        expect(peer.sent, isEmpty);
      });
    }

    test('kendi başına bağlanan işler misafir cihazı atlar', () {
      final own = agent('pc-2');
      expect(ownAgents([guestAgent(const Duration(hours: 1)), own]), [own]);
    });
  });

  group('misafir alırken', () {
    Future<(FakeAdmin, ProviderContainer)> open(
      WidgetTester t,
      Widget child, {
      FakeAdmin? admin,
    }) async {
      t.view.physicalSize = const Size(1000, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final fake = admin ?? FakeAdmin();
      await t.pumpWidget(app(PairingHost(child: child), admin: fake));
      await settle(t);
      return (
        fake,
        ProviderScope.containerOf(t.element(find.byType(PairingHost))),
      );
    }

    testWidgets('süre seçilir, kod misafir için olduğunu söyler', (t) async {
      final (fake, c) = await open(
        t,
        const SingleChildScrollView(child: ThisDeviceScreen()),
      );
      await t.tap(find.text('Misafir kodu'));
      await settle(t);
      expect(find.text('Misafir ne kadar izlesin?'), findsOneWidget);
      expect(fake.calls, isNot(contains('start')));
      await t.tap(find.text('1 sa'));
      await settle(t);
      expect(fake.calls, contains('start:60'));
      expect(c.read(pairingOfferProvider)?.guest, const Duration(hours: 1));
      expect(
        find.textContaining('Bu kod misafir içindir: 1 sa'),
        findsOneWidget,
      );
    });

    testWidgets('onay penceresi misafir olduğunu yazar', (t) async {
      final (fake, _) = await open(t, const Scaffold());
      fake.events_.add(
        const RcEvent('admin.pairing.sasPending', {
          'sas': '625120',
          'clientName': 'Ali',
          'platform': 'android',
          'guest': true,
        }),
      );
      await t.pumpAndSettle();
      expect(
        find.textContaining('Ali misafir olarak yalnız ekranı'),
        findsOneWidget,
      );
    });

    testWidgets('kumanda listesinde kalan süre; bitince kendiliğinden düşer', (
      t,
    ) async {
      final fake = FakeAdmin();
      final old = fake.clients.first;
      fake.clients = [
        PairedClient(
          clientId: 'g',
          name: 'Ali',
          platform: 'android',
          pairedAt: old.pairedAt,
          lastSeenAt: old.lastSeenAt,
          guestUntil: DateTime.now().add(const Duration(minutes: 5)),
        ),
      ];
      final (_, c) = await open(
        t,
        const Scaffold(body: PairedControllers()),
        admin: fake,
      );
      expect(find.textContaining('Misafir · 5 dk kaldı'), findsOneWidget);
      fake.clients = [];
      await t.pump(const Duration(minutes: 5, seconds: 2));
      await settle(t);
      expect(find.text('Ali'), findsNothing);
      expect(c.read(pairedClientsProvider).value, isEmpty);
    });
  });
}
