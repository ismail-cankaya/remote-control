import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

void main() {
  final pc = agent('a', name: 'Çalışma PC');
  final salon = agent('b', name: 'Salon PC').copyWith(customName: () => 'Oda');
  late FakeTransferGateway gw;

  Future<TransfersNotifier> open(WidgetTester t) async {
    final dir = Directory.systemTemp.createTempSync('rc_tp');
    addTearDown(() => dir.deleteSync(recursive: true));
    gw = FakeTransferGateway();
    await t.pumpWidget(
      app(
        const Scaffold(body: TransfersPage()),
        store: FakeStore([pc, salon]),
        transfers: gw,
        downloadSink: FakeDownloadSink(dir),
      ),
    );
    await settle(t);
    return ProviderScope.containerOf(t.element(find.byType(TransfersPage)))
        .read(transfersProvider.notifier);
  }

  testWidgets('boşken Aktarım yok', (t) async {
    await open(t);
    expect(find.text('Aktarım yok'), findsOneWidget);
  });

  testWidgets('iki cihaz tek listede, adlarıyla', (t) async {
    final n = await open(t);
    n.download(pc, r'C:\a.txt', fsFile('a.txt'));
    n.download(salon, r'C:\b.txt', fsFile('b.txt'));
    await t.pump();
    expect(find.text('a.txt'), findsOneWidget);
    expect(find.text('b.txt'), findsOneWidget);
    expect(find.textContaining('Çalışma PC'), findsOneWidget);
    expect(find.textContaining('Oda'), findsOneWidget); // görünen ad
  });

  testWidgets('sürdür, üzerine yaz, kaldır', (t) async {
    final n = await open(t);
    n.download(pc, r'C:\a.txt', fsFile('a.txt'));
    await t.pump();
    gw.handles.last.fail(const RcConnectionClosedException());
    await t.pump();
    await t.pump();
    await t.tap(find.text('Devam et'));
    await t.pump();
    expect(gw.handles, hasLength(2));
    gw.handles.last.finish(const TransferResult(completed: false));
    await t.pump();
    await t.pump();
    await t.tap(find.text('Kaldır'));
    await t.pump();
    expect(find.text('Aktarım yok'), findsOneWidget);

    n.upload(salon, PickedFile('c.txt', File('yok')), r'C:\c.txt');
    await t.pump();
    gw.handles.last.fail(const RcTransferConflict('var'));
    await t.pump();
    await t.pump();
    await t.tap(find.text('Üzerine yaz'));
    await t.pump();
    expect(gw.handles.last.overwrite, isTrue);
  });
}
