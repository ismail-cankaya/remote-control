import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../fakes.dart';
import 'golden_fonts.dart';
import 'tolerant_comparator.dart';

/// Parmak iziyle onay ayarı (7.6.0).
void main() {
  setUpAll(() async {
    await loadRealFonts();
    final local = goldenFileComparator as LocalFileComparator;
    goldenFileComparator = TolerantComparator(
      local.basedir.resolve('approval_golden_test.dart'),
    );
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('sayfa ${mode.name}', (t) async {
      t.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final s = FakeAgentSession(
        capabilities: caps(extra: {Cap.adminElevation}),
      );
      s.elevation
        ..key = false
        ..accountRequired = true;
      final a = agent('pc-1');
      await t.pumpWidget(
        app(
          const ApprovalPage(),
          store: FakeStore([a]),
          gateway: FakeGateway(sessions: [s]),
          approver: FakeApprover(),
          prefs: AppPrefs(mode: mode, approveBy: ApproveBy.any),
        ),
      );
      await settle(t);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('images/approval_${mode.name}.png'),
      );
      await t.tap(find.text('Aç'));
      await settle(t);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('images/approval_ask_${mode.name}.png'),
      );
    });
  }
}
