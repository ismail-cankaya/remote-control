import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../fake_admin.dart';
import '../fakes.dart';
import 'golden_fonts.dart';
import 'tolerant_comparator.dart';

/// Ayar kilidi (7.4.0): yöneten cihazın sayfası ve bilgisayardaki onay.
void main() {
  setUpAll(() async {
    await loadRealFonts();
    final local = goldenFileComparator as LocalFileComparator;
    goldenFileComparator = TolerantComparator(
      local.basedir.resolve('lock_golden_test.dart'),
    );
  });

  void size(WidgetTester t, Size s) {
    t.view
      ..physicalSize = s
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Future<void> shot(WidgetTester t, String name) async {
    await settle(t);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('images/lock_$name.png'),
    );
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('yöneten ${mode.name}', (t) async {
      size(t, const Size(390, 844));
      final s = FakeAgentSession(capabilities: caps(extra: {Cap.lockSettings}));
      final a = agent('pc-1');
      await t.pumpWidget(
        app(
          LockPage(a),
          store: FakeStore([a]),
          gateway: FakeGateway(sessions: [s]),
          prefs: AppPrefs(mode: mode),
        ),
      );
      await shot(t, 'ask_${mode.name}');
      final l = s.lockApi;
      l.push(l.on(LockPhase.pending));
      await shot(t, 'pending_${mode.name}');
      l.push(l.on(LockPhase.on));
      await shot(t, 'on_${mode.name}');
      l.push(l.managed(asking: true));
      await shot(t, 'asking_${mode.name}');
      await t.ensureVisible(find.text('Kodu al', skipOffstage: false));
      await settle(t);
      await t.tap(find.text('Kodu al'));
      await shot(t, 'code_${mode.name}');
    });

    testWidgets('telefon ${mode.name}', (t) async {
      size(t, const Size(390, 844));
      final s = FakeAgentSession(capabilities: caps(extra: {Cap.lockSettings}));
      final a = agent('tel-1', name: 'Yedek Telefon');
      s.lockApi.now = s.lockApi.phone(LockPhase.on);
      await t.pumpWidget(
        app(
          LockPage(a),
          store: FakeStore([a]),
          gateway: FakeGateway(sessions: [s]),
          prefs: AppPrefs(mode: mode),
        ),
      );
      await shot(t, 'phone_${mode.name}');
    });

    testWidgets('telefonda onay ${mode.name}', (t) async {
      size(t, const Size(390, 844));
      final admin = PhoneFakeAdmin();
      admin.lock.now = admin.lock.phone(LockPhase.pending);
      await t.pumpWidget(
        app(
          const PairingHost(
            child: Scaffold(
              body: SingleChildScrollView(child: AccessSettings()),
            ),
          ),
          admin: admin,
          prefs: AppPrefs(mode: mode),
        ),
      );
      await shot(t, 'phone_ask_${mode.name}');
      admin.lock.push(
        admin.lock.phone(LockPhase.on, mine: false, recovery: true),
      );
      await settle(t);
      await t.tap(find.text('Aç'));
      await shot(t, 'phone_locked_${mode.name}');
    });

    testWidgets('kilitli bölüm ${mode.name}', (t) async {
      size(t, const Size(1000, 760));
      final admin = ElevatedFakeAdmin();
      admin.elevation
        ..accountRequired = true
        ..parentPassword = 'x'
        ..lockedBy = 'Telefonum';
      admin.lock.now = admin.lock.managed(recovery: true);
      await t.pumpWidget(
        app(
          const Scaffold(body: SingleChildScrollView(child: AccessSettings())),
          admin: admin,
          prefs: AppPrefs(mode: mode),
        ),
      );
      await settle(t);
      await t.tap(find.widgetWithText(SwitchRow, 'Yönetici Modu'));
      await shot(t, 'locked_${mode.name}');
    });

    testWidgets('kilitli işlev ${mode.name}', (t) async {
      size(t, const Size(390, 844));
      final admin = PhoneFakeAdmin();
      admin.lock
        ..functions = {LockFunction.power, LockFunction.screen}
        ..now = admin.lock.phone(LockPhase.on, mine: false);
      final a = agent('pc-1');
      await t.pumpWidget(
        app(
          DeviceHarness(a),
          admin: admin,
          store: FakeStore([a]),
          gateway: FakeGateway(sessions: [FakeAgentSession()]),
          prefs: AppPrefs(mode: mode),
        ),
      );
      await shot(t, 'function_home_${mode.name}');
      await t.tap(find.widgetWithText(RcBox, 'Güç'));
      await shot(t, 'function_${mode.name}');
    });

    testWidgets('uygulama kilitli ${mode.name}', (t) async {
      size(t, const Size(390, 844));
      final admin = PhoneFakeAdmin();
      admin.lock
        ..functions = {LockFunction.app}
        ..now = admin.lock.phone(LockPhase.on, mine: false, recovery: true);
      await t.pumpWidget(
        app(
          const Scaffold(),
          admin: admin,
          prefs: AppPrefs(mode: mode),
        ),
      );
      await shot(t, 'app_${mode.name}');
    });

    testWidgets('onay ${mode.name}', (t) async {
      size(t, const Size(1000, 760));
      final admin = ElevatedFakeAdmin();
      admin.lock.now = admin.lock.on(LockPhase.pending);
      await t.pumpWidget(
        app(
          const PairingHost(child: Scaffold()),
          admin: admin,
          prefs: AppPrefs(mode: mode),
        ),
      );
      await shot(t, 'approve_${mode.name}');
    });
  }
}
