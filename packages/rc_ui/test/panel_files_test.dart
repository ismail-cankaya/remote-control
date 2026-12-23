import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

void main() {
  testWidgets('dosyaya dokununca açma sayfası gelir', (t) async {
    final a = agent('pc-1');
    await t.pumpWidget(
      app(
        DeviceHarness(a, section: DeviceSection.files),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [FakeAgentSession()]),
      ),
    );
    await settle(t);
    await t.tap(find.textContaining('C:').first);
    await settle(t);
    await t.tap(find.widgetWithText(ListTile, 'a.txt'));
    await t.pumpAndSettle();
    expect(t.widget<FileViewer>(find.byType(FileViewer)).path, r'C:\a.txt');
  });

  final a = agent('pc-1');

  Future<FakeAgentSession> openFiles(
    WidgetTester t, {
    FakeAgentSession? session,
    FakeFilePrefs? prefs,
    FakeTransferGateway? transfers,
    UploadSource? uploadSource,
  }) async {
    tall(t);
    final s = session ?? FakeAgentSession();
    await t.pumpWidget(
      app(
        DeviceHarness(a),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s]),
        filePrefs: prefs,
        transfers: transfers ?? FakeTransferGateway(),
        downloadSink: FakeDownloadSink(Directory.systemTemp),
        uploadSource: uploadSource,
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

  testWidgets('android DCIM root has pictures icon', (t) async {
    final s = FakeAgentSession()
      ..roots = const FsRoots('/', [
        FsRoot(
          path: '/storage/emulated/0/DCIM',
          label: 'DCIM',
          kind: FsRootKind.pictures,
        ),
      ]);
    await openFiles(t, session: s);
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'DCIM'),
        matching: find.byIcon(Icons.photo_library_outlined),
      ),
      findsOneWidget,
    );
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

    // Ayar yalnız Ayarlar → Cihazlar'dadır; açık liste değişikliği izler.
    expect(find.text('Gizli dosyaları göster'), findsNothing);
    await ProviderScope.containerOf(t.element(find.byTooltip('Yenile').last))
        .read(showHiddenProvider('pc-1').notifier)
        .set(true);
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

  testWidgets('delete without fs.recycle asks permanent directly', (t) async {
    // ADR-0026: geri dönüşüm yok → iki adımlı onay, geri dönüşüm denenmeden kalıcı silme.
    final s = FakeAgentSession(capabilities: caps(except: {Cap.fsRecycle}));
    await openFiles(t, session: s);
    await open(t, 'Yerel Disk (C:)');
    await itemMenu(t, 'b.txt', 'Sil');
    expect(find.text('“b.txt” silinsin mi?'), findsOneWidget);
    expect(find.textContaining('geri dönüşüm kutusu yok'), findsOneWidget);
    expect(find.textContaining("Geri Dönüşüm Kutusu'na taşınır"), findsNothing);
    await t.tap(find.widgetWithText(FilledButton, 'Sil'));
    await settle(t);
    expect(s.calls.where((c) => c.startsWith('delete')), isEmpty);
    expect(find.text('Kalıcı olarak silinecek'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Kalıcı olarak sil'));
    await settle(t);
    expect(s.calls.where((c) => c.startsWith('delete')), [
      r'delete:C:\b.txt:true',
    ]);
    expect(find.widgetWithText(ListTile, 'b.txt'), findsNothing);
  });

  testWidgets('delete without fs.recycle cancelled at second step', (t) async {
    final s = FakeAgentSession(capabilities: caps(except: {Cap.fsRecycle}));
    await openFiles(t, session: s);
    await open(t, 'Yerel Disk (C:)');
    await itemMenu(t, 'b.txt', 'Sil');
    await t.tap(find.widgetWithText(FilledButton, 'Sil'));
    await settle(t);
    await t.tap(find.text('İptal'));
    await settle(t);
    expect(s.calls.where((c) => c.startsWith('delete')), isEmpty);
    expect(find.widgetWithText(ListTile, 'b.txt'), findsOneWidget);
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
    expect(find.byTooltip('Yükle'), findsNothing);
    // Klasörde yalnız "Klasörü indir", dosyada yalnız "İndir".
    await t.tap(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Users'),
        matching: find.byIcon(Icons.more_vert),
      ),
    );
    await settle(t);
    expect(find.text('Klasörü indir'), findsOneWidget);
    expect(find.text('Sil'), findsNothing);
    await t.tapAt(Offset.zero);
    await settle(t);
    await t.tap(
      find.descendant(
        of: find.widgetWithText(ListTile, 'a.txt'),
        matching: find.byIcon(Icons.more_vert),
      ),
    );
    await settle(t);
    expect(find.text('İndir'), findsOneWidget);
    expect(find.text('Sil'), findsNothing);
  });

  testWidgets('download from menu shows in transfers sheet', (t) async {
    final gw = FakeTransferGateway();
    await openFiles(t, transfers: gw);
    await open(t, 'Yerel Disk (C:)');
    await itemMenu(t, 'b.txt', 'İndir');
    expect(find.text('b.txt aktarım listesine eklendi'), findsOneWidget);
    expect(gw.handles.single.remotePath, r'C:\b.txt');
    gw.handles.single.emit(2500, 5000);
    await settle(t);

    await t.tap(find.byTooltip('Aktarımlar'));
    await settle(t);
    expect(find.textContaining('Sürüyor'), findsOneWidget);
    expect(find.textContaining('2,4 KB / 4,9 KB'), findsOneWidget);
    await t.tap(find.widgetWithText(TextButton, 'İptal'));
    await settle(t);
    expect(gw.handles.single.cancelled, isTrue);
    expect(find.textContaining('Duraklatıldı'), findsOneWidget);
    await t.tap(find.text('Devam et'));
    await settle(t);
    expect(gw.handles, hasLength(2));
  });

  testWidgets('upload picks files into current folder', (t) async {
    final gw = FakeTransferGateway();
    final f = File('${Directory.systemTemp.path}/rc_ui_upload_test.bin')
      ..writeAsBytesSync([1, 2, 3]);
    addTearDown(() => f.existsSync() ? f.deleteSync() : null);
    await openFiles(
      t,
      transfers: gw,
      uploadSource: FakeUploadSource([PickedFile('u.bin', f)]),
    );
    await open(t, 'Yerel Disk (C:)');
    await open(t, 'Users');
    await t.tap(find.byTooltip('Yükle'));
    await settle(t);
    expect(gw.handles.single.kind, 'upload');
    expect(gw.handles.single.remotePath, r'C:\Users\u.bin');

    gw.handles.single.fail(const RcTransferConflict('Hedef zaten var'));
    await settle(t);
    await t.tap(find.byTooltip('Aktarımlar'));
    await settle(t);
    expect(find.textContaining('bu adla bir dosya var'), findsOneWidget);
    await t.tap(find.text('Üzerine yaz'));
    await settle(t);
    expect(gw.handles.last.overwrite, isTrue);
  });

  FakeAgentSession searchable(FsSearchResult r) =>
      FakeAgentSession()..onSearch = (_) async => r;
  FsEntry hit(String path, {bool dir = false}) => FsEntry(
    name: path.substring(path.lastIndexOf(r'\') + 1),
    type: dir ? FsEntryType.dir : FsEntryType.file,
    size: dir ? 0 : 10,
    modified: DateTime.utc(2026),
    hidden: false,
    readOnly: false,
    path: path,
  );
  Future<void> search(WidgetTester t, String q) async {
    await t.enterText(find.byType(TextField), q);
    await t.testTextInput.receiveAction(TextInputAction.search);
    await settle(t);
  }

  testWidgets('arama: açık klasörde arar, sonuçtaki klasöre gider', (t) async {
    final s = await openFiles(
      t,
      session: searchable(
        FsSearchResult([hit(r'C:\Users\ali', dir: true)], truncated: true),
      ),
    );
    await open(t, 'Yerel Disk (C:)');
    await t.tap(find.byTooltip('Ara'));
    await settle(t);
    await search(t, ' * ');
    expect(s.calls.where((c) => c.startsWith('search')), isEmpty);
    await search(t, 'ali');
    expect(s.calls, contains(r'search:ali:C:\:false'));
    expect(find.textContaining('Arama sınıra ulaştı'), findsOneWidget);
    await t.tap(find.widgetWithText(ListTile, 'ali'));
    await settle(t);
    expect(find.byType(FileSearchPage), findsNothing);
    expect(s.calls.last, r'list:C:\Users\ali:false');
  });

  testWidgets('arama: köklerde bütün bilgisayar; indirme ve klasörünü aç', (
    t,
  ) async {
    final gw = FakeTransferGateway();
    final s = await openFiles(
      t,
      transfers: gw,
      session: searchable(
        FsSearchResult([hit(r'C:\Users\Büyük\1.bin')], truncated: false),
      ),
    );
    await t.tap(find.byTooltip('Ara'));
    await settle(t);
    await search(t, '1');
    expect(s.calls, contains('search:1:null:false'));
    await itemMenu(t, '1.bin', 'İndir');
    expect(gw.handles.single.remotePath, r'C:\Users\Büyük\1.bin');
    await itemMenu(t, '1.bin', 'Klasörünü aç');
    expect(s.calls.last, r'list:C:\Users\Büyük:false');
  });

  testWidgets('arama: geç gelen eski yanıt yenisinin yerine geçmez', (t) async {
    final slow = Completer<FsSearchResult>();
    final s = FakeAgentSession()
      ..onSearch = (q) => q == 'eski'
          ? slow.future
          : Future.value(
              FsSearchResult([hit(r'C:\yeni.txt')], truncated: false),
            );
    await openFiles(t, session: s);
    await t.tap(find.byTooltip('Ara'));
    await settle(t);
    // Süren aramanın çubuğu durmaz: settle beklenmez.
    await t.enterText(find.byType(TextField), 'eski');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await search(t, 'yeni');
    slow.complete(FsSearchResult([hit(r'C:\eski.txt')], truncated: false));
    await settle(t);
    expect(find.text('yeni.txt'), findsOneWidget);
    expect(find.text('eski.txt'), findsNothing);
  });

  testWidgets('fs.search bildirmeyen ajanda arama yok, klasör indirme var', (
    t,
  ) async {
    final gw = FakeTransferGateway();
    await openFiles(
      t,
      transfers: gw,
      session: FakeAgentSession(capabilities: caps(except: {Cap.fsSearch}))
        ..tree[r'C:\']!.add(fsDir('Yeni'))
        ..tree[r'C:\Yeni'] = [fsFile('1.bin')],
    );
    expect(find.byTooltip('Ara'), findsNothing);
    await open(t, 'Yerel Disk (C:)');
    await itemMenu(t, 'Yeni', 'Klasörü indir');
    expect(gw.handles.single.remotePath, r'C:\Yeni\1.bin');
    await t.tap(find.byTooltip('Aktarımlar'));
    await settle(t);
    expect(find.textContaining('0 / 1 dosya'), findsOneWidget);

    // Listesi kesik gelen klasör eksik inmez.
    await t.tapAt(Offset.zero);
    await settle(t);
    await open(t, 'Users');
    await itemMenu(t, 'Büyük', 'Klasörü indir');
    expect(gw.handles, hasLength(1));
    await t.tap(find.byTooltip('Aktarımlar'));
    await settle(t);
    expect(find.textContaining('hiçbir şey indirilmedi'), findsOneWidget);
  });

  testWidgets('files tab hidden without fs.read', (t) async {
    tall(t);
    await t.pumpWidget(
      app(
        DeviceHarness(a),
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
    expect(find.text('Uygulamalar'), findsOneWidget);
  });

  testWidgets('ölçülü ağda indirme ve yükleme sorar; çoklu seçimde bir kez', (
    t,
  ) async {
    tall(t);
    final gw = FakeTransferGateway();
    final dir = Directory.systemTemp.createTempSync('rc_mob');
    addTearDown(() => dir.deleteSync(recursive: true));
    await t.pumpWidget(
      app(
        DeviceHarness(a),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [FakeAgentSession()]),
        transfers: gw,
        downloadSink: FakeDownloadSink(dir),
        uploadSource: FakeUploadSource([
          PickedFile('x.txt', File('x')),
          PickedFile('y.txt', File('y')),
        ]),
        metered: () async => true,
      ),
    );
    await settle(t);
    await t.tap(find.text('Dosyalar'));
    await settle(t);
    await open(t, 'Masaüstü');
    await t.tap(find.byTooltip('Yükle'));
    await settle(t);
    expect(find.text('Mobil veri kullanılsın mı?'), findsOneWidget);
    await t.tap(find.text('Vazgeç'));
    await settle(t);
    expect(gw.handles, isEmpty);
    final c = ProviderScope.containerOf(t.element(find.byType(DeviceHarness)));
    expect(c.read(transfersProvider), isEmpty);
    await t.tap(find.byTooltip('Yükle'));
    await settle(t);
    await t.tap(find.text('Kullan'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Mobil veri kullanılsın mı?'), findsNothing);
    expect(gw.handles, hasLength(2));
  });

  testWidgets('seçilen sıralamayla açılır', (t) async {
    tall(t);
    await t.pumpWidget(
      app(
        DeviceHarness(a, section: DeviceSection.files),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [FakeAgentSession()]),
        prefs: const AppPrefs(fileSort: FileSort.date),
      ),
    );
    await settle(t);
    await open(t, 'Yerel Disk (C:)');
    expect(
      t
          .widget<PopupMenuButton<FileSort>>(
            find.byType(PopupMenuButton<FileSort>),
          )
          .initialValue,
      FileSort.date,
    );
  });
}
