import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../a11y_pages.dart';
import '../fakes.dart' show settle;
import 'golden_fonts.dart';
import 'tolerant_comparator.dart';

/// Yeniden üretmek için (yalnız Linux'ta; referanslar oranın yazı çizimiyle):
/// `flutter test --update-goldens test/golden`.
void main() {
  setUpAll(() async {
    await loadRealFonts();
    final local = goldenFileComparator as LocalFileComparator;
    goldenFileComparator = TolerantComparator(
      local.basedir.resolve('pages_golden_test.dart'),
    );
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    for (final phone in [true, false]) {
      final where = phone ? 'phone' : 'pc';
      testWidgets('$where ${mode.name}', (t) async {
        final nav = await pumpShell(
          t,
          phone: phone,
          size: phone ? const Size(390, 844) : const Size(1280, 800),
          prefs: AppPrefs(mode: mode),
          pendingPower: false,
        );
        Future<void> shot(String page) async {
          await settle(t);
          await expectLater(
            find.byType(RcApp),
            matchesGoldenFile('images/${where}_${page}_${mode.name}.png'),
          );
        }

        await shot('devices');
        nav.openDevice('pc');
        await shot('overview');
        if (phone) {
          nav.setMenu(true);
          await shot('menu');
          nav.setMenu(false);
        }
        nav.openSettings(phone ? null : SettingsSection.look);
        await shot('settings');
      });
    }
  }
}
