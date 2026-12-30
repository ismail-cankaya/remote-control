import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/widgets/motion.dart';

import 'fakes.dart';

/// Sistem bilgisi test izin verince gelir.
class _SlowInfo extends FakeAgentSession {
  final gate = Completer<void>();

  @override
  Future<SystemInfo> systemInfo() async {
    await gate.future;
    return super.systemInfo();
  }
}

const _frame = Duration(milliseconds: 1);

void main() {
  Future<ProviderContainer> open(
    WidgetTester t, {
    FakeAgentSession? session,
    List<PairedAgent>? agents,
  }) async {
    t.view.physicalSize = const Size(400, 850);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      app(
        const PhoneShell(settings: SettingsPage(wide: false)),
        store: FakeStore(agents ?? [agent('a'), agent('b', name: 'Salon PC')]),
        gateway: FakeGateway(sessions: [session ?? FakeAgentSession()]),
        prefs: const AppPrefs(clipboardOff: {'a', 'b'}),
      ),
    );
    await settle(t);
    return ProviderScope.containerOf(t.element(find.byType(PhoneShell)));
  }

  /// Süren geçişteki eski görüntü.
  final old = find.byKey(const ValueKey('old'));

  testWidgets('sistem bilgisi gelince kutular kaymaz', (t) async {
    final s = _SlowInfo();
    final c = await open(t, session: s);
    c.read(navProvider.notifier).openDevice('a');
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final box = find.descendant(
      of: find.byType(PhoneOverview),
      matching: find.text('Güç'),
    );
    expect(find.text('–'), findsNWidgets(2));
    final before = t.getTopLeft(box);
    s.gate.complete();
    await settle(t);
    expect(find.text('–'), findsNothing);
    expect(t.getTopLeft(box), before);
  });

  testWidgets('sayfaya dönünce ölçerler ilk karede yazılıdır', (t) async {
    final c = await open(t);
    final nav = c.read(navProvider.notifier)..openDevice('a');
    await settle(t);
    nav.openPage(RcPage.settings);
    await settle(t);
    nav.openDevice('a');
    await t.pump();
    expect(find.byType(OverviewMeters), findsOneWidget);
    expect(find.text('–'), findsNothing);
  });

  testWidgets('cihaz şeridi ilk karede seçili cihazdadır', (t) async {
    final agents = [
      for (var i = 0; i < 8; i++) agent('d$i', name: 'Bilgisayar $i'),
    ];
    for (final (id, name) in [
      ('d0', 'Bilgisayar 0'),
      ('d4', 'Bilgisayar 4'),
      ('d7', 'Bilgisayar 7'),
    ]) {
      await t.pumpWidget(const SizedBox());
      t.view.physicalSize = const Size(400, 850);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        app(
          Scaffold(
            body: DeviceChips(
              selected: id,
              agents: agents,
              onPick: (_) {},
              onAll: () {},
            ),
          ),
          store: FakeStore(agents),
        ),
      );
      final first = t.getRect(find.text(name));
      expect(first.left, greaterThanOrEqualTo(0), reason: name);
      expect(first.right, lessThanOrEqualTo(400), reason: name);
      if (id == 'd4') expect(first.center.dx, closeTo(200, 40));
      await t.pumpAndSettle();
      expect(t.getRect(find.text(name)), first, reason: '$name yerinde kalır');
    }
  });

  test('geçişin yönü sayfanın derinliğinden gelir', () {
    const list = NavState();
    const device = NavState(deviceId: 'a');
    const power = NavState(deviceId: 'a', section: DeviceSection.power);
    const files = NavState(deviceId: 'a', section: DeviceSection.files);
    expect(
      [
        for (final n in [list, device, power]) n.depth,
      ],
      [0, 1, 2],
    );
    expect(files.depth, 0);
    expect(motionPlace(files).tab, isNot(motionPlace(device).tab));
    expect(
      const NavState(
        page: RcPage.settings,
        settings: SettingsSection.devices,
        settingsDeviceId: 'a',
        settingsAddresses: true,
      ).depth,
      3,
    );
    // Menünün açılması sayfa geçişi değildir.
    expect(
      motionPlace(device).id,
      motionPlace(device.copyWith(menuOpen: true)).id,
    );
  });

  testWidgets('sekme 0,2, açılan sayfa 0,25 saniyede yerleşir', (t) async {
    final c = await open(t);
    final nav = c.read(navProvider.notifier)..openDevice('a');
    await settle(t);
    expect(old, findsNothing);

    final title = find.text('Güç').last;
    nav.openSection(DeviceSection.power);
    await t.pump();
    await t.pump(_frame);
    expect(old, findsOneWidget);
    final start = t.getTopLeft(title).dx;
    await t.pump(const Duration(milliseconds: 230));
    expect(old, findsOneWidget);
    await t.pump(const Duration(milliseconds: 30));
    await t.pump();
    expect(old, findsNothing);
    expect(start, greaterThan(t.getTopLeft(title).dx)); // sağdan geldi

    nav.openTab(RcTab.files);
    await t.pump();
    await t.pump(const Duration(milliseconds: 180));
    expect(old, findsOneWidget);
    await t.pump(const Duration(milliseconds: 30));
    await t.pump();
    expect(old, findsNothing);
    await settle(t);
  });

  testWidgets('sistemde animasyon kapalıysa geçiş yoktur', (t) async {
    final c = await open(t);
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await t.pump();
    final nav = c.read(navProvider.notifier)..openDevice('a');
    await t.pump();
    expect(old, findsNothing);
    nav.setMenu(true);
    await t.pump();
    await t.pump();
    expect(t.getTopLeft(find.byKey(const Key('phoneMenu'))), Offset.zero);
    await settle(t);
  });

  testWidgets('pencere telefonda alttan, geniş ekranda ortadan gelir', (
    t,
  ) async {
    for (final (width, slides) in [(400.0, true), (1200.0, false)]) {
      t.view.physicalSize = Size(width, 850);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(app(const Scaffold(), store: FakeStore([])));
      unawaited(
        showRcDialog<void>(
          context: t.element(find.byType(Scaffold)),
          builder: (_) => const AlertDialog(content: Text('Pencere')),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 20));
      final start = t.getCenter(find.text('Pencere'));
      await t.pump(const Duration(milliseconds: 190));
      final end = t.getCenter(find.text('Pencere'));
      expect(start.dy > end.dy + 5, slides);
      await t.pumpAndSettle();
      expect(t.getCenter(find.text('Pencere')), end);
      Navigator.of(t.element(find.text('Pencere'))).pop();
      await t.pumpAndSettle();
      expect(find.text('Pencere'), findsNothing);
    }
  });
}
