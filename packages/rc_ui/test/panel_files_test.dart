import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

void main() {
  final a = agent('pc-1');

  Future<FakeAgentSession> openFiles(
    WidgetTester t, {
    FakeAgentSession? session,
    FakeFilePrefs? prefs,
  }) async {
    tall(t);
    final s = session ?? FakeAgentSession();
    await t.pumpWidget(
      app(
        DevicePanelScreen(agent: a),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s]),
        filePrefs: prefs,
      ),
    );
    await settle(t);
    await t.tap(find.text('Dosyalar'));
    await settle(t);
    return s;
  }

  Future<void> open(WidgetTester t, String name) async {
    await t.tap(find.widgetWithText(ListTile, name));
    await settle(t);
  }

  List<String> names(WidgetTester t) => [
    for (final w in t.widgetList<ListTile>(find.byType(ListTile)))
      if (w.title case Text(:final data?)) data,
  ];

  Future<void> itemMenu(WidgetTester t, String name, String action) async {
    await t.tap(
      find.descendant(
        of: find.widgetWithText(ListTile, name),
        matching: find.byIcon(Icons.more_vert),
      ),
    );
    await settle(t);
    await t.tap(find.text(action).last);
    await settle(t);
  }

  testWidgets('roots then navigate into folder and back', (t) async {
    await openFiles(t);
    expect(find.text('Yerel Disk (C:)'), findsOneWidget);
    expect(find.text('Masaüstü'), findsOneWidget);

    await open(t, 'Yerel Disk (C:)');
    expect(find.widgetWithText(ListTile, 'a.txt'), findsOneWidget);
    await open(t, 'Users');
    expect(find.widgetWithText(ListTile, 'ali'), findsOneWidget);

    await t.tap(find.byTooltip('Üst klasör'));
    await settle(t);
    expect(find.widgetWithText(ListTile, 'a.txt'), findsOneWidget);
    await t.tap(find.byTooltip('Üst klasör'));
    await settle(t);
    expect(find.text('Masaüstü'), findsOneWidget);

    // Yol çubuğu: köke doğrudan dönüş.
    await open(t, 'Yerel Disk (C:)');
    await open(t, 'Users');
    await t.tap(find.text('C:'));
    await settle(t);
    expect(find.widgetWithText(ListTile, 'a.txt'), findsOneWidget);
  });

  testWidgets('sort by size keeps folders first', (t) async {
    await openFiles(t);
    await open(t, 'Yerel Disk (C:)');
    expect(names(t), ['Gizli', 'Users', 'Zeta', 'a.txt', 'b.txt']);

    await t.tap(find.byTooltip('Sırala'));
    await settle(t);
    await t.tap(find.text('Boyuta göre'));
    await settle(t);
    expect(names(t), ['Gizli', 'Users', 'Zeta', 'b.txt', 'a.txt']);

    await t.tap(find.byTooltip('Sırala'));
    await settle(t);
    await t.tap(find.text('Tarihe göre'));
    await settle(t);
    expect(names(t).sublist(3), ['a.txt', 'b.txt']);
  });

  testWidgets('hidden files toggle', (t) async {
    final prefs = FakeFilePrefs();
    final s = await openFiles(t, prefs: prefs);
    await open(t, 'Yerel Disk (C:)');
    expect(find.text('pagefile.sys'), findsNothing);
    expect(s.calls.last, r'list:C:\:false');

    await t.tap(find.byTooltip('Seçenekler'));
    await settle(t);
    await t.tap(find.text('Gizli dosyaları göster'));
    await settle(t);
    expect(find.text('pagefile.sys'), findsOneWidget);
    expect(prefs.hidden['pc-1'], isTrue);
  });

  testWidgets('hidden preference is remembered per device', (t) async {
    final prefs = FakeFilePrefs()..hidden['pc-1'] = true;
    await openFiles(t, prefs: prefs);
    await open(t, 'Yerel Disk (C:)');
    expect(find.text('pagefile.sys'), findsOneWidget);
  });

  testWidgets('mkdir validates name and refreshes', (t) async {
    final s = await openFiles(t);
    await open(t, 'Yerel Disk (C:)');
    await t.tap(find.byTooltip('Yeni klasör'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'a/b');
    await t.tap(find.text('Oluştur'));
    await settle(t);
    expect(find.textContaining('içeremez'), findsOneWidget);
    expect(s.calls.where((c) => c.startsWith('mkdir')), isEmpty);

    await t.enterText(find.byType(TextField), 'Yeni');
    await t.tap(find.text('Oluştur'));
    await settle(t);
    expect(s.calls, contains(r'mkdir:C:\Yeni'));
    expect(find.widgetWithText(ListTile, 'Yeni'), findsOneWidget);
  });

  testWidgets('rename rejects separators', (t) async {
    final s = await openFiles(t);
    await open(t, 'Yerel Disk (C:)');
    await itemMenu(t, 'a.txt', 'Yeniden adlandır');
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      'a.txt',
    );
    await t.enterText(find.byType(TextField), r'x\y');
    await t.tap(find.text('Kaydet'));
    await settle(t);
    expect(find.textContaining('içeremez'), findsOneWidget);

    await t.enterText(find.byType(TextField), 'c.txt');
    await t.tap(find.text('Kaydet'));
    await settle(t);
    expect(s.calls, contains(r'rename:C:\a.txt:c.txt'));
    expect(find.widgetWithText(ListTile, 'c.txt'), findsOneWidget);
  });

  testWidgets('delete asks confirmation and recycles', (t) async {
    final s = await openFiles(t);
    await open(t, 'Yerel Disk (C:)');
    await itemMenu(t, 'b.txt', 'Sil');
    expect(find.text('“b.txt” silinsin mi?'), findsOneWidget);
    expect(find.textContaining('Geri Dönüşüm Kutusu'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Sil'));
    await settle(t);
    expect(s.calls, contains(r'delete:C:\b.txt:false'));
    expect(find.widgetWithText(ListTile, 'b.txt'), findsNothing);
    expect(find.text('Silindi'), findsOneWidget);
  });

  testWidgets('delete cancelled does nothing', (t) async {
    final s = await openFiles(t);
    await open(t, 'Yerel Disk (C:)');
    await itemMenu(t, 'b.txt', 'Sil');
    await t.tap(find.text('İptal'));
    await settle(t);
    expect(s.calls.where((c) => c.startsWith('delete')), isEmpty);
  });

  testWidgets('delete without session offers permanent delete', (t) async {
    final s = FakeAgentSession()..recycleNoSession = true;
    await openFiles(t, session: s);
    await open(t, 'Yerel Disk (C:)');
    await itemMenu(t, 'b.txt', 'Sil');
    await t.tap(find.widgetWithText(FilledButton, 'Sil'));
    await settle(t);
    expect(find.text('Kalıcı olarak silinecek'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Kalıcı olarak sil'));
    await settle(t);
    expect(s.calls, contains(r'delete:C:\b.txt:true'));
    expect(find.widgetWithText(ListTile, 'b.txt'), findsNothing);
  });

  testWidgets('partial delete failures listed', (t) async {
    final s = FakeAgentSession()
      ..deleteFailures = {r'C:\b.txt': 'permission_denied'};
    await openFiles(t, session: s);
    await open(t, 'Yerel Disk (C:)');
    await t.longPress(find.widgetWithText(ListTile, 'a.txt'));
    await settle(t);
    await t.tap(find.widgetWithText(ListTile, 'b.txt'));
    await settle(t);
    expect(find.text('2 seçili'), findsOneWidget);
    await t.tap(find.byTooltip('Seçilenleri sil'));
    await settle(t);
    expect(find.text('2 öğe silinsin mi?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Sil'));
    await settle(t);
    expect(s.calls, contains(r'delete:C:\a.txt|C:\b.txt:false'));
    expect(find.text('Bazı öğeler silinemedi'), findsOneWidget);
    expect(find.textContaining('Erişim izni yok'), findsOneWidget);
    await t.tap(find.text('Tamam'));
    await settle(t);
    expect(find.widgetWithText(ListTile, 'a.txt'), findsNothing);
    expect(find.widgetWithText(ListTile, 'b.txt'), findsOneWidget);
    expect(find.text('2 seçili'), findsNothing);
  });

  testWidgets('forbidden folder shows permission message', (t) async {
    await openFiles(t);
    await open(t, 'Yerel Disk (C:)');
    await open(t, 'Gizli');
    expect(find.text('Bu klasöre erişim izni yok'), findsOneWidget);
  });

  testWidgets('truncated listing shows warning', (t) async {
    await openFiles(t);
    await open(t, 'Yerel Disk (C:)');
    await open(t, 'Users');
    await open(t, 'Büyük');
    expect(find.textContaining('ilk 10.000 öğe'), findsOneWidget);
  });

  testWidgets('write actions hidden without fs.write', (t) async {
    await openFiles(
      t,
      session: FakeAgentSession(capabilities: caps(except: {Cap.fsWrite})),
    );
    await open(t, 'Yerel Disk (C:)');
    expect(find.byTooltip('Yeni klasör'), findsNothing);
    expect(find.byIcon(Icons.more_vert), findsNothing);
  });

  testWidgets('files tab hidden without fs.read', (t) async {
    tall(t);
    await t.pumpWidget(
      app(
        DevicePanelScreen(agent: a),
        store: FakeStore([a]),
        gateway: FakeGateway(
          sessions: [
            FakeAgentSession(
              capabilities: caps(
                except: {Cap.fsRead, Cap.fsWrite, Cap.fsRecycle},
              ),
            ),
          ],
        ),
      ),
    );
    await settle(t);
    expect(find.text('Dosyalar'), findsNothing);
    expect(find.text('İşlemler'), findsOneWidget);
  });
}
