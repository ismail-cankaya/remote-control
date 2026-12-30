import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../fakes.dart';
import 'golden_fonts.dart';
import 'tolerant_comparator.dart';

/// Telefonda günlük süre (7.5.0).
void main() {
  setUpAll(() async {
    await loadRealFonts();
    final local = goldenFileComparator as LocalFileComparator;
    goldenFileComparator = TolerantComparator(
      local.basedir.resolve('phone_time_golden_test.dart'),
    );
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('telefonun süresi ${mode.name}', (t) async {
      t.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final a = agent('tel-1', name: 'Telefonum');
      await t.pumpWidget(
        app(
          DeviceHarness(a, section: DeviceSection.balance),
          store: FakeStore([a, agent('pc-1', name: 'Salon')]),
          gateway: FakeGateway(
            sessions: [
              FakeAgentSession(
                capabilities: caps(
                  except: {Cap.balanceLimit},
                  extra: {Cap.balancePhone},
                ),
              ),
            ],
          ),
          prefs: AppPrefs(mode: mode),
        ),
      );
      await settle(t);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('images/phone_time_${mode.name}.png'),
      );
    });
  }
}
