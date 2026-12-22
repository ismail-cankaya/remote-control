import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fake_admin.dart';
import 'fakes.dart';

/// Faz 9 bağımsız incelemesinde bulunan hataların testleri.

/// Bağlantı kurulması testin elinde olan uç.
class _ManualPeer extends FakeScreenPeer {
  @override
  Future<String> answer(String offer) async => 'v=0';
}

class _FailingFilePrefs extends FakeFilePrefs {
  @override
  Future<void> setShowHidden(String deviceId, bool value) async =>
      throw StateError('depo');
}

Future<void> _pumps(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

const _sasPending = RcEvent('admin.pairing.sasPending', {
  'sas': '625120',
  'clientName': 'Telefon',
});

void main() {
  Future<(FakeAgentSession, FakeAdmin)> openScreen(
    WidgetTester t,
    FakeScreenPeer peer, {
    AppPrefs prefs = const AppPrefs(),
  }) async {
    t.view.physicalSize = const Size(1000, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final s = FakeAgentSession(
      info: sampleInfo,
      capabilities: Capabilities(
        states: {
          ...caps().states,
          Cap.screenView: CapabilityState.available,
          Cap.screenControl: CapabilityState.available,
        },
        sessionActive: true,
        user: 'x',
      ),
    );
    final admin = FakeAdmin();
    await t.pumpWidget(
      app(
        PairingHost(
          child: DeviceHarness(agent('pc-1'), section: DeviceSection.screen),
        ),
        store: FakeStore([agent('pc-1')]),
        gateway: FakeGateway(sessions: [s]),
        screenPeer: () => peer,
        desktopShell: FakeDesktopShell(),
        admin: admin,
        prefs: prefs,
      ),
    );
    await settle(t);
    await t.tap(find.text('Yayını başlat'));
    await _pumps(t);
    expect(find.byType(ScreenViewScreen), findsOneWidget);
    return (s, admin);
  }

  for (final sas in [false, true]) {
    testWidgets('tam ekran başlarken açık pencerenin tuşları karşıya gitmez '
        '(${sas ? 'eşleştirme' : 'parola'})', (t) async {
      final peer = _ManualPeer();
      final (s, admin) = await openScreen(
        t,
        peer,
        prefs: const AppPrefs(startFullscreen: true),
      );
      if (sas) {
        admin.events_.add(_sasPending);
      } else {
        s.screenEventsCtl.add(
          const ScreenElevationRequired(
            ElevationReason.adminSession,
            ElevationMethod.password,
          ),
        );
      }
      await _pumps(t);
      expect(find.byType(AlertDialog), findsOneWidget);
      peer.stateCtl.add(PeerState.connected);
      await _pumps(t);
      peer.sent.clear();
      await t.sendKeyEvent(LogicalKeyboardKey.keyP);
      await t.pump();
      expect(peer.sentJson.where((e) => '$e'.contains('KeyP')), isEmpty);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    });
  }

  testWidgets(
    'eşleştirme sorusu açıkken yayın biterse yalnız görünüm kapanır',
    (t) async {
      final (s, admin) = await openScreen(t, FakeScreenPeer());
      admin.events_.add(_sasPending);
      await _pumps(t);
      s.screenEventsCtl.add(const ScreenStopped('session_change'));
      await _pumps(t);
      expect(t.takeException(), isNull);
      expect(find.byType(ScreenViewScreen), findsNothing);
      expect(find.text('Onayla'), findsOneWidget);
      await t.tap(find.text('Onayla'));
      await _pumps(t);
      expect(admin.calls, contains('decide true'));
    },
  );

  testWidgets('yayın biterse parola penceresi de kapanır', (t) async {
    final (s, _) = await openScreen(t, FakeScreenPeer());
    s.screenEventsCtl.add(
      const ScreenElevationRequired(
        ElevationReason.adminSession,
        ElevationMethod.password,
      ),
    );
    await _pumps(t);
    expect(find.byType(AlertDialog), findsOneWidget);
    s.screenEventsCtl.add(const ScreenStopped('session_change'));
    await _pumps(t);
    expect(t.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(ScreenViewScreen), findsNothing);
  });

  testWidgets(
    'hizmet sonradan durursa "çalışıyor" yazmaz, yeniden denenebilir',
    (t) async {
      var up = true;
      final c = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          adminGatewayProvider.overrideWith((ref) async {
            if (!up) throw StateError('hizmet yok');
            return FakeAdmin();
          }),
        ],
      );
      addTearDown(c.dispose);
      for (final page in const [
        ThisDeviceScreen(),
        SingleChildScrollView(child: AccessSettings()),
      ]) {
        up = true;
        c.invalidate(adminGatewayProvider);
        await t.pumpWidget(
          UncontrolledProviderScope(
            container: c,
            child: RcApp(home: Scaffold(body: page)),
          ),
        );
        await settle(t);
        expect(find.byType(ServiceError), findsNothing);
        up = false;
        c.invalidate(adminGatewayProvider);
        await settle(t);
        expect(find.byType(ServiceError), findsOneWidget, reason: '$page');
      }
    },
  );

  testWidgets('ses değişince Genel bakış ve kaydırıcı yeni değeri gösterir', (
    t,
  ) async {
    tall(t);
    final s = FakeAgentSession();
    await t.pumpWidget(
      app(
        DeviceHarness(agent('a')),
        store: FakeStore([agent('a')]),
        gateway: FakeGateway(sessions: [s]),
      ),
    );
    await settle(t);
    await openSection(t, DeviceSection.audio);
    final slider = find.byType(Slider);
    await t.tapAt(
      t.getTopLeft(slider) +
          Offset(t.getSize(slider).width * .9, t.getSize(slider).height / 2),
    );
    await settle(t);
    final now = (await s.audio()).volume;
    expect(now, greaterThan(80));
    await openSection(t, DeviceSection.overview);
    expect(find.text('%$now'), findsOneWidget);
    await openSection(t, DeviceSection.audio);
    expect(t.widget<Slider>(slider).value, now);
  });

  testWidgets('kapanan menü yakalanıp sağa sürüklenirse açık kalır', (t) async {
    t.view.physicalSize = const Size(400, 850);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      app(
        const PhoneShell(
          thisDevice: SizedBox(),
          settings: SettingsPage(wide: false),
        ),
        store: FakeStore([agent('a')]),
        gateway: FakeGateway(sessions: [FakeAgentSession()]),
      ),
    );
    await settle(t);
    final c = ProviderScope.containerOf(t.element(find.byType(PhoneShell)));
    c.read(navProvider.notifier).openDevice('a');
    await settle(t);
    c.read(navProvider.notifier).setMenu(true);
    await t.pumpAndSettle();
    c.read(navProvider.notifier).setMenu(false);
    await t.pump();
    await t.pump(const Duration(milliseconds: 30));
    final g = await t.startGesture(const Offset(20, 600));
    await g.moveBy(const Offset(30, 0));
    await t.pump();
    await g.moveBy(const Offset(250, 0));
    await t.pump(const Duration(milliseconds: 100));
    await g.up();
    await t.pumpAndSettle();
    expect(find.byKey(const Key('phoneMenu')), findsOneWidget);
    expect(c.read(navProvider).menuOpen, isTrue);
  });

  testWidgets('PC Genel bakış: işlemler kutusu canlı', (t) async {
    t.view.physicalSize = const Size(1280, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final s = FakeAgentSession();
    await t.pumpWidget(
      app(
        const PcShell(
          thisDevice: SizedBox(),
          settings: SettingsPage(wide: true),
        ),
        store: FakeStore([agent('a')]),
        gateway: FakeGateway(sessions: [s]),
      ),
    );
    await settle(t);
    final c = ProviderScope.containerOf(t.element(find.byType(PcShell)));
    c.read(navProvider.notifier).openDevice('a');
    await settle(t);
    Future<int> fetchedIn7s() async {
      final before = s.procCalls;
      for (var i = 0; i < 7; i++) {
        s.sys = sampleSys(); // ajan her sorguda yeni bilgi döner
        await t.pump(const Duration(seconds: 1));
      }
      return s.procCalls - before;
    }

    expect(await fetchedIn7s(), inInclusiveRange(1, 3));
    // Başka sayfadayken yenilenmez.
    c.read(navProvider.notifier).openPage(RcPage.transfers);
    await settle(t);
    expect(await fetchedIn7s(), 0);
  });

  test('gizli dosya tercihi kaydedilemezse eski değere döner', () async {
    final c = ProviderContainer(
      overrides: [
        filePrefsStoreProvider.overrideWithValue(_FailingFilePrefs()),
      ],
    );
    addTearDown(c.dispose);
    await c.read(showHiddenProvider('a').future);
    await expectLater(
      c.read(showHiddenProvider('a').notifier).set(true),
      throwsStateError,
    );
    expect(c.read(showHiddenProvider('a')).value, isFalse);
  });

  test('elle eklenen adres sonraki yeni adreste düşmez', () async {
    var a = agent('a');
    for (final h in ['10.0.0.2', '10.0.0.3', '10.0.0.4']) {
      a = a.withPrimary((host: h, port: 47800));
    }
    final store = FakeStore([a]);
    final c = ProviderContainer(
      overrides: [
        pairedAgentStoreProvider.overrideWithValue(store),
        agentDiscoveryProvider.overrideWithValue(FakeDiscovery()),
      ],
    );
    addTearDown(c.dispose);
    await c.read(pairedAgentsProvider.future);
    const vpn = (host: '100.64.0.9', port: 47800);
    await c.read(pairedAgentsProvider.notifier).addAddress('a', vpn);
    final saved = c.read(pairedAgentsProvider).value!.single;
    expect(saved.addresses.first, a.addresses.first);
    final next = saved.withPrimary((host: '10.0.0.7', port: 47800));
    expect(next.addresses, contains(vpn));
  });
}
