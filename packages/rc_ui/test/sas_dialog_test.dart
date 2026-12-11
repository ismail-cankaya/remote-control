import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

Widget host(SasSession s, void Function(PairedAgent?) onResult) => app(
  Builder(
    builder: (c) => TextButton(
      onPressed: () async => onResult(await showSasDialog(c, s)),
      child: const Text('aç'),
    ),
  ),
);

void main() {
  testWidgets('sas dialog shows code and confirm returns agent', (t) async {
    final s = FakeSasSession(
      '625120',
      result: agent('pc-1'),
      delay: const Duration(milliseconds: 300),
    );
    PairedAgent? got;
    await t.pumpWidget(host(s, (a) => got = a));
    await settle(t);
    await t.tap(find.text('aç'));
    await settle(t);
    expect(find.text('625 120'), findsOneWidget);
    await t.tap(find.text('Kodlar aynı'));
    await t.pump(const Duration(milliseconds: 50));
    expect(find.text("PC'de onay bekleniyor…"), findsOneWidget);
    await settle(t);
    expect(got?.deviceId, 'pc-1');
  });

  testWidgets('sas dialog cancel calls session.cancel', (t) async {
    final s = FakeSasSession('625120');
    PairedAgent? got = agent('x');
    await t.pumpWidget(host(s, (a) => got = a));
    await settle(t);
    await t.tap(find.text('aç'));
    await settle(t);
    await t.tap(find.text('İptal'));
    await settle(t);
    expect(s.cancelled, isTrue);
    expect(got, isNull);
  });
}
