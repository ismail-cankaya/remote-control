import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../fakes.dart';
import 'golden_fonts.dart';
import 'tolerant_comparator.dart';

/// İlk açılış rehberi ve boş Cihazlar kartı (8.0.0).
void main() {
  setUpAll(() async {
    await loadRealFonts();
    final local = goldenFileComparator as LocalFileComparator;
    goldenFileComparator = TolerantComparator(
      local.basedir.resolve('guide_golden_test.dart'),
    );
  });

  Future<void> shot(WidgetTester t, String name) async {
    await settle(t);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('images/guide_$name.png'),
    );
  }

  for (final (phone, size) in const [
    (true, Size(390, 844)),
    (false, Size(1280, 800)),
  ]) {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      final tag = '${phone ? 'phone' : 'pc'}_${mode.name}';
      testWidgets('rehber $tag', (t) async {
        t.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(
          app(
            GuidePage(firstOpen: true, onEnd: (_) {}),
            prefs: AppPrefs(mode: mode),
            android: phone,
          ),
        );
        await shot(t, '1_$tag');
        await t.tap(find.text('Başla'));
        await shot(t, '2_$tag');
        await t.tap(find.text('Devam'));
        await shot(t, '3_$tag');
        await t.tap(find.text('Devam'));
        await shot(t, '4_$tag');
      });

      testWidgets('boş cihazlar $tag', (t) async {
        t.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(
          app(
            const Scaffold(body: DevicesScreen()),
            prefs: AppPrefs(mode: mode),
            android: phone,
          ),
        );
        await shot(t, 'empty_$tag');
      });
    }
  }
}
