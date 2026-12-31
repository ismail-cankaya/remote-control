import 'package:digital_balance_ui/src/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart' hide ActionRow, SoftButton;

import '../fakes.dart';
import 'golden_fonts.dart';
import 'tolerant_comparator.dart';

/// Kullanım saatleri sayfası (7.7.0).
void main() {
  setUpAll(() async {
    await loadRealFonts();
    final local = goldenFileComparator as LocalFileComparator;
    goldenFileComparator = TolerantComparator(
      local.basedir.resolve('hours_golden_test.dart'),
    );
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('sayfa ${mode.name}', (t) async {
      t.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Future<void> shot(String name) async {
        await settle(t);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('images/hours_${name}_${mode.name}.png'),
        );
      }

      final b = FakeBalance()
        ..hoursMax = 60
        ..set(
          's-cocuk',
          now: const BalanceNow(reason: BalanceReason.none),
          hours: () => const BalanceRule(
            id: 50,
            minutes: 0,
            action: BalanceAction.lock,
            windows: [
              BalanceWindow(days: [1, 2, 3, 4], from: '07:00', to: '08:00'),
              BalanceWindow(days: [1, 2, 3, 4], from: '16:00', to: '20:30'),
              BalanceWindow(days: [5, 6], from: '10:00', to: '01:00'),
              BalanceWindow(days: [6], from: '10:00', to: '12:00'),
            ],
            closed: [7],
          ),
          homework: const BalanceHomework(
            windows: [
              BalanceWindow(days: [1, 2, 3, 4], from: '17:00', to: '18:00'),
            ],
          ),
        );
      final s = FakeAgentSession(
        capabilities: caps(extra: {Cap.balanceLimit, Cap.adminElevation}),
      )..balance = b;
      final a = agent('pc-1');
      await t.pumpWidget(
        app(
          DeviceHarness(a, section: DeviceSection.balance),
          store: FakeStore([a]),
          gateway: FakeGateway(sessions: [s]),
          prefs: AppPrefs(mode: mode),
        ),
      );
      await settle(t);
      await t.tap(find.text('cocuk'));
      await settle(t);
      await t.ensureVisible(find.text('Kullanım saatleri'));
      await settle(t);
      await t.tap(find.text('Kullanım saatleri'));
      await shot('week');
      await t.tap(find.text('Paz'));
      await settle(t);
      await t.tap(find.text('Saatli'));
      await shot('day');
      await t.tap(find.text('Başka günlere kopyala'));
      await settle(t);
      await t.tap(find.text('Hafta sonu'));
      await shot('copy');
      await t.tap(find.text('Kopyala'));
      await settle(t);
      await t.tap(find.byType(BackButton).last);
      await shot('changed');
      await t.tap(find.byType(BackButton).last);
      await settle(t);
      await t.tap(find.text('Çık'));
      await settle(t);
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await settle(t);
        await t.tap(f);
        await settle(t);
      }

      await tap(find.text('Diğer ayarlar'));
      await tap(find.text('Süre ve saatler'));
      await tap(
        find.descendant(
          of: find.widgetWithText(ActionRow, 'Ödev saati'),
          matching: find.byType(SoftButton),
        ),
      );
      await shot('homework');
    });
  }
}
