import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../fakes.dart';
import 'golden_fonts.dart';
import 'tolerant_comparator.dart';

/// Yardım: ana sayfa ve bir anlatım (8.1.0).
void main() {
  setUpAll(() async {
    await loadRealFonts();
    final local = goldenFileComparator as LocalFileComparator;
    goldenFileComparator = TolerantComparator(
      local.basedir.resolve('help_golden_test.dart'),
    );
  });

  Future<void> shot(WidgetTester t, String name) async {
    await settle(t);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('images/help_$name.png'),
    );
  }

  for (final (phone, size) in const [
    (true, Size(390, 844)),
    (false, Size(1280, 800)),
  ]) {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      final tag = '${phone ? 'phone' : 'pc'}_${mode.name}';
      testWidgets('yardım $tag', (t) async {
        t.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(t.view.reset);
        for (final topic in [null, 'add-pc']) {
          await t.pumpWidget(const SizedBox());
          await t.pumpWidget(
            app(
              HelpPage(topic: topic),
              prefs: AppPrefs(mode: mode),
              android: phone,
            ),
          );
          await shot(t, '${topic == null ? 'home' : 'topic'}_$tag');
        }
      });
    }
  }
}
