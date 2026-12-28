import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'a11y_pages.dart';

const _phone = Size(360, 640);
const _pc = Size(1280, 800);

void main() {
  for (final phone in [true, false]) {
    final where = phone ? 'telefon' : 'PC';
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('$where ${mode.name}: karşıtlık, dokunma alanı, etiket', (
        t,
      ) async {
        final handle = t.ensureSemantics();
        final nav = await pumpShell(
          t,
          phone: phone,
          size: phone ? _phone : _pc,
          guard: true,
          prefs: AppPrefs(mode: mode, pinnedApps: samplePins),
        );
        final problems = <String>[];
        await visitPages(
          t,
          nav,
          phone: phone,
          visit: (page) async {
            for (final g in [
              textContrastGuideline,
              if (phone)
                const MinimumTapTargetGuideline(
                  size: Size(kTouchTarget, kTouchTarget),
                  link: 'tasarım §6',
                ),
              labeledTapTargetGuideline,
            ]) {
              final r = await g.evaluate(t);
              if (!r.passed) {
                problems.add('[$page] ${r.reason?.replaceAll('\n', ' ')}');
              }
            }
          },
        );
        handle.dispose();
        if (problems.isNotEmpty) {
          fail(problems.join('\n'));
        }
      });
    }
  }
}
