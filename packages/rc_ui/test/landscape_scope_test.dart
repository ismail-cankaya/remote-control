import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/gamepad/landscape_scope.dart';

void main() {
  testWidgets('kapanınca önce dik istenir, ekran dikleşince yön bırakılır', (
    t,
  ) async {
    final asked = <int>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (c) async {
        if (c.method == 'SystemChrome.setPreferredOrientations') {
          asked.add((c.arguments as List).length);
        }
        return null;
      },
    );
    t.view.physicalSize = const Size(2340, 1080);
    addTearDown(t.view.reset);
    await t.pumpWidget(const LandscapeScope(child: SizedBox()));
    await t.pumpWidget(const SizedBox());
    expect(asked, [2, 1]);
    t.view.physicalSize = const Size(1080, 2340);
    await t.pump();
    expect(asked, [2, 1, 3]);
    t.view.physicalSize = const Size(2340, 1080);
    await t.pump();
    expect(asked, [2, 1, 3]);
  });
}
