import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

class _Opener implements LocalFileOpener {
  _Opener(this.root);
  final Directory root;
  final opened = <String>[];
  var hasApp = true;
  @override
  late final cache = ViewCache(() async => root);
  @override
  Future<bool> open(File f) async {
    opened.add(f.uri.pathSegments.last);
    return hasApp;
  }
}

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  late FakeTransferGateway gw;
  late _Opener opener;
  var downloads = 0;

  setUp(() {
    downloads = 0;
    gw = FakeTransferGateway();
    final dir = Directory.systemTemp.createTempSync('rc-open');
    addTearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        // Windows'ta motor resmi hâlâ açık tutuyor olabilir
      }
    });
    opener = _Opener(dir);
  });

  /// Gerçek dosya işlemlerinin bitmesini bekler.
  Future<void> io(WidgetTester t) async {
    for (var i = 0; i < 25; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump();
    }
  }

  Future<void> show(WidgetTester t, String name, int size) async {
    await t.pumpWidget(
      app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => FileViewer(
                  agent: agent('pc'),
                  path: 'C:\\$name',
                  entry: fsFile(name, size: size),
                  onDownload: () => downloads++,
                ),
              ),
            ),
            child: const Text('liste'),
          ),
        ),
        transfers: gw,
        fileOpener: opener,
      ),
    );
    await t.pump();
    await t.tap(find.text('liste'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await io(t);
  }

  Future<void> finish(WidgetTester t, List<int> data) async {
    // Yük altında aktarımın başlaması gecikebilir.
    for (var i = 0; i < 20 && gw.handles.isEmpty; i++) {
      await io(t);
    }
    final h = gw.handles.last;
    await t.runAsync(() => h.local.writeAsBytes(data));
    h.finish(const TransferResult(completed: true));
    await io(t);
    await t.pump(const Duration(seconds: 1));
  }

  testWidgets('belge iner, varsayılan uygulamada açılır, sayfa kapanır', (
    t,
  ) async {
    await show(t, 'ödev.docx', 4);
    expect(find.text('Dosya açılıyor…', findRichText: true), findsNothing);
    expect(find.textContaining('Dosya açılıyor…'), findsOneWidget);
    expect(opener.opened, isEmpty);
    await finish(t, [1, 2, 3, 4]);
    expect(opener.opened, ['ödev.docx']);
    expect(find.byType(FileViewer), findsNothing);

    // İkinci açılış önbellekten: yeniden inmez.
    await t.tap(find.text('liste'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await io(t);
    expect(gw.handles, hasLength(1));
    expect(opener.opened, hasLength(2));
  });

  testWidgets('fotoğraf uygulamanın içinde gösterilir', (t) async {
    await show(t, 'a.png', _png.length);
    await finish(t, _png);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(opener.opened, isEmpty);
    await t.tap(find.byTooltip('İndir'));
    expect(downloads, 1);
  });

  testWidgets('büyük fotoğrafın önce küçük hali, inince aslı görünür', (
    t,
  ) async {
    final big = [..._png, ...List.filled(300 << 10, 0)];
    gw.onPreview = () async => RemotePreview(_png, 4000, 3000);
    await show(t, 'a.png', big.length);
    expect(gw.previewed, [r'C:\a.png']);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.textContaining('Dosya açılıyor'), findsNothing);
    final viewer = t.state(find.byType(InteractiveViewer));
    final small = t.getRect(find.byType(Image));
    await finish(t, big);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(t.getRect(find.byType(Image).last), small);
    expect(t.state(find.byType(InteractiveViewer)), viewer);
  });

  testWidgets('küçük hali verilmiyorsa eskisi gibi beklenir', (t) async {
    await show(t, 'a.png', 300 << 10);
    expect(gw.previewed, hasLength(1));
    expect(find.textContaining('Dosya açılıyor'), findsOneWidget);
    // Küçük dosya için istenmez.
    await t.tap(find.text('İptal').first);
    await t.pump(const Duration(seconds: 1));
    await show(t, 'b.png', 100);
    expect(gw.previewed, hasLength(1));
    await finish(t, _png);
  });

  testWidgets('gösterilemeyen fotoğraf varsayılan uygulamaya gider', (t) async {
    await show(t, 'bozuk.jpg', 3);
    await finish(t, [1, 2, 3]);
    expect(opener.opened, ['bozuk.jpg']);
  });

  testWidgets('İptal aktarımı durdurur, yarım dosya kalmaz', (t) async {
    await show(t, 'büyük.zip', 1000);
    final h = gw.handles.single;
    await t.runAsync(() => h.local.writeAsBytes([1]));
    h.emit(500, 1000);
    await t.pump();
    expect(
      t
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0.5,
    );
    await t.tap(find.text('İptal'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await io(t);
    expect(h.cancelled, isTrue);
    expect(h.local.existsSync(), isFalse);
    expect(opener.opened, isEmpty);
  });

  testWidgets('hata yazılır, yeniden denenir', (t) async {
    await show(t, 'a.pdf', 1);
    gw.handles.single.fail(
      const RcRemoteException('permission_denied', 'Erişim yasak'),
    );
    await io(t);
    expect(find.text('Erişim yasak'), findsOneWidget);
    await t.tap(find.text('Tekrar dene'));
    await io(t);
    expect(gw.handles, hasLength(2));
  });

  testWidgets('açacak uygulama yoksa yazılır', (t) async {
    opener.hasApp = false;
    await show(t, 'a.dwg', 1);
    await finish(t, [1]);
    expect(find.textContaining('uygulama bulunamadı'), findsOneWidget);
  });

  testWidgets('program inmez ve açılmaz', (t) async {
    await show(t, 'kur.exe', 3);
    expect(find.textContaining('burada açılmaz'), findsOneWidget);
    expect(gw.handles, isEmpty);
  });

  testWidgets('oynatıcı denetimleri: süre, duraklat, konum', (t) async {
    var toggled = 0;
    Duration? sought;
    await t.pumpWidget(
      app(
        Scaffold(
          body: MediaControls(
            position: const Duration(seconds: 65),
            duration: const Duration(hours: 1, minutes: 2, seconds: 3),
            playing: true,
            onToggle: () => toggled++,
            onSeek: (d) => sought = d,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('01:05'), findsOneWidget);
    expect(find.text('1:02:03'), findsOneWidget);
    await t.tap(find.byTooltip('Duraklat'));
    expect(toggled, 1);
    await t.tap(find.byType(Slider));
    expect(sought!.inMinutes, closeTo(31, 2));
  });
}
