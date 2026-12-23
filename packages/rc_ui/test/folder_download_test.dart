import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

void main() {
  late Directory dir;
  late FakeTransferGateway gw;
  late FakeDownloadSink sink;
  late FakeAgentSession session;
  late ProviderContainer c;
  var metered = false;
  final pc = agent('pc-1');

  setUp(() {
    metered = false;
    dir = Directory.systemTemp.createTempSync('rc-ui-folder');
    gw = FakeTransferGateway();
    sink = FakeDownloadSink(dir);
    session = FakeAgentSession()
      ..tree = {
        r'C:\Foto': [
          fsFile('a.jpg', size: 100),
          fsDir('2026'),
          fsDir('Yasak'),
          FsEntry(
            name: 'bag',
            type: FsEntryType.link,
            linkTarget: FsEntryType.dir,
            size: 0,
            modified: DateTime.utc(2026),
            hidden: false,
            readOnly: false,
          ),
          fsFile('gizli.db', size: 7, hidden: true),
        ],
        r'C:\Foto\2026': [fsFile('b.jpg', size: 50), fsFile('c.jpg', size: 0)],
      }
      ..fsErrors = {
        r'C:\Foto\Yasak': const RcRemoteException('permission_denied', 'yasak'),
      };
    c = ProviderContainer(
      overrides: [
        transferGatewayProvider.overrideWithValue(gw),
        downloadSinkProvider.overrideWithValue(sink),
        pairedAgentStoreProvider.overrideWithValue(FakeStore([pc])),
        agentDiscoveryProvider.overrideWithValue(FakeDiscovery()),
        agentGatewayProvider.overrideWithValue(
          FakeGateway(sessions: [session]),
        ),
        initialAppPrefsProvider.overrideWithValue(const AppPrefs()),
        meteredProvider.overrideWithValue(() async => metered),
        transferAutoResumeDelayProvider.overrideWithValue(
          const Duration(milliseconds: 5),
        ),
      ],
    );
    addTearDown(c.dispose);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  TransfersNotifier n() => c.read(transfersProvider.notifier);
  TransferItem item(int id) =>
      c.read(transfersProvider).firstWhere((t) => t.id == id);

  /// Kuyruğun disk işi bitip [ready] sağlanana kadar bekler; yüklü bilgisayarda
  /// sabit süre yetmez. Sağlanmazsa testin kendi beklentisi hatayı gösterir.
  Future<void> until(bool Function() ready) async {
    final limit = Stopwatch()..start();
    while (!ready() && limit.elapsed < const Duration(seconds: 10)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  Future<void> handles(int count) => until(() => gw.handles.length >= count);
  Future<void> status(int id, TransferStatus s) =>
      until(() => item(id).status == s);

  /// Bir şeyin *olmadığını* sınamadan önceki kısa bekleme.
  Future<void> flush() =>
      Future<void>.delayed(const Duration(milliseconds: 40));
  Future<int> start({bool showHidden = false}) async {
    final id = n().downloadFolder(
      pc,
      r'C:\Foto',
      'Foto',
      showHidden: showHidden,
    );
    // Dosya istendi ya da iş başlamadan durdu.
    await until(
      () =>
          gw.handles.isNotEmpty ||
          item(id).status == TransferStatus.failed ||
          item(id).status == TransferStatus.paused,
    );
    return id;
  }

  const ok = TransferResult(completed: true);

  test('alt klasörleriyle sırayla iner; okunamayan ve bağ atlanır', () async {
    final id = await start();
    expect(gw.handles.single.remotePath, r'C:\Foto\a.jpg');
    expect(item(id).total, 150);
    expect(item(id).folder!.files, hasLength(3));
    expect(item(id).folder!.skipped, 2);
    gw.handles.last.finish(ok);
    await handles(2);
    expect(gw.handles.last.remotePath, r'C:\Foto\2026\b.jpg');
    gw.handles.last.emit(20, 50);
    await until(() => item(id).transferred == 120);
    expect(item(id).transferred, 120);
    gw.handles.last.finish(ok);
    await handles(3);
    gw.handles.last.finish(ok);
    await status(id, TransferStatus.done);
    expect(item(id).status, TransferStatus.done);
    expect(item(id).transferred, 150);
    expect(item(id).savedPath, 'İndirilenler/Foto');
    expect(sink.inFolder, [
      'İndirilenler/Foto/a.jpg',
      'İndirilenler/Foto/2026/b.jpg',
      'İndirilenler/Foto/2026/c.jpg',
    ]);
  });

  test('gizliler yalnız istenince', () async {
    final id = await start(showHidden: true);
    expect(
      item(id).folder!.files!.map((f) => f.entry.name),
      contains('gizli.db'),
    );
  });

  test('duraklatınca aynı dosyanın kalanından sürer', () async {
    final id = await start();
    gw.handles.last.finish(ok);
    await handles(2);
    final h = gw.handles.last..currentEtag = '"e"';
    h.local.writeAsStringSync('yarım');
    h.emit(5, 50);
    await until(() => item(id).transferred == 105);
    n().cancel(id);
    await status(id, TransferStatus.paused);
    expect(item(id).status, TransferStatus.paused);
    n().resume(id);
    await handles(3);
    expect(gw.handles, hasLength(3));
    expect(gw.handles.last.remotePath, h.remotePath);
    expect(gw.handles.last.local.path, h.local.path);
    expect(gw.handles.last.etag, '"e"');
  });

  test('kopunca kendiliğinden sürer; ilerledikten sonra yine', () async {
    final id = await start();
    gw.handles.last.fail(const RcConnectionClosedException());
    await handles(2);
    expect(gw.handles, hasLength(2));
    expect(item(id).status, TransferStatus.running);
    gw.handles.last.finish(ok);
    await handles(3);
    gw.handles.last.fail(const RcConnectionClosedException());
    await handles(4);
    expect(item(id).status, TransferStatus.running);
    // İlerlemeden ikinci kez koparsa kullanıcı beklenir.
    gw.handles.last.fail(const RcConnectionClosedException());
    await status(id, TransferStatus.paused);
    expect(item(id).status, TransferStatus.paused);
  });

  test('arada silinen dosya atlanır, kalan sürer', () async {
    final id = await start();
    gw.handles.last.fail(const RcRemoteException('not_found', 'yok'));
    await handles(2);
    expect(gw.handles.last.remotePath, r'C:\Foto\2026\b.jpg');
    expect(item(id).folder!.skipped, 3);
  });

  test('kilitli dosya (eski ajan: internal) atlanır', () async {
    final id = await start();
    gw.handles.last.fail(const RcRemoteException('internal', 'x'));
    await handles(2);
    expect(gw.handles.last.remotePath, r'C:\Foto\2026\b.jpg');
    expect(item(id).status, TransferStatus.running);
  });

  test('kaynak klasör yok olursa kalan atlanmaz, hata olur', () async {
    final id = await start();
    session.fsErrors[r'C:\Foto'] = const RcRemoteException('not_found', 'yok');
    gw.handles.last.fail(const RcRemoteException('not_found', 'yok'));
    await status(id, TransferStatus.failed);
    expect(item(id).status, TransferStatus.failed);
    expect(item(id).folder!.next, 0);
    session.fsErrors.remove(r'C:\Foto');
    n().resume(id);
    await handles(2);
    expect(gw.handles.last.remotePath, r'C:\Foto\a.jpg');
  });

  test('dosya biterken gelen duraklatma sonraki dosyada uygulanır', () async {
    gw.lingerOnCancel = true;
    final id = await start();
    n().cancel(id);
    gw.handles.last.finish(ok); // son bayt gelmişti: iptal etkisiz
    await status(id, TransferStatus.paused);
    expect(item(id).status, TransferStatus.paused);
    expect(gw.handles, hasLength(1));
    n().resume(id);
    await handles(2);
    expect(gw.handles.last.remotePath, r'C:\Foto\2026\b.jpg');
  });

  test(
    'aynı klasör iki kez istenirse aynı yarım dosyaya birlikte yazılmaz',
    () async {
      await start();
      final second = await start();
      expect(gw.handles, hasLength(1));
      n().cancel(second);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(item(second).status, TransferStatus.paused);
      n().remove(second);
      n().resume(second);
      expect(gw.handles.single.cancelled, isFalse);
    },
  );

  test('kaydetme hatasında durur; yeniden dene aynı dosyadan', () async {
    final id = await start();
    sink.finishError = const FileSystemException('disk dolu');
    gw.handles.last.finish(ok);
    await status(id, TransferStatus.failed);
    expect(item(id).status, TransferStatus.failed);
    sink.finishError = null;
    n().resume(id);
    await handles(2);
    expect(gw.handles.last.remotePath, r'C:\Foto\a.jpg');
  });

  test('klasörün kendisi okunamazsa hata', () async {
    session.fsErrors[r'C:\Foto'] = const RcRemoteException('not_found', 'yok');
    final id = await start();
    expect(item(id).status, TransferStatus.failed);
    expect(gw.handles, isEmpty);
  });

  test('liste alınırken iptal ve kaldırma', () async {
    final id = n().downloadFolder(pc, r'C:\Foto', 'Foto', showHidden: false);
    n().cancel(id);
    await flush();
    expect(item(id).status, TransferStatus.paused);
    expect(gw.handles, isEmpty);
    n().resume(id);
    n().remove(id);
    await flush();
    expect(c.read(transfersProvider), isEmpty);
    expect(gw.handles, isEmpty);
  });

  test('ölçülü ağda onaysız başlamaz', () async {
    metered = true;
    final id = await start();
    expect(item(id).error, isA<MobileDataHold>());
    expect(gw.handles, isEmpty);
  });

  group('listFolder', () {
    Future<({List<FolderFile> files, int skipped})?> run(
      List<FsEntry> entries, {
      int max = 10,
    }) => listFolder(
      list: (p) async => FsListing(p, entries, truncated: false),
      join: (d, n) => '$d/$n',
      root: '/r',
      cancelled: () => false,
      maxFiles: max,
    );

    test('sınır aşılınca hata', () async {
      final three = [fsFile('1'), fsFile('2'), fsFile('3')];
      expect((await run(three, max: 3))!.files, hasLength(3));
      await expectLater(run(three, max: 2), throwsA(isA<FolderTooBig>()));
    });

    test('kötü klasör adı dışarı çıkamaz', () async {
      final r = await listFolder(
        list: (p) async => p == '/r'
            ? FsListing(p, [fsDir('..'), fsDir(r'a\..\..\b')], truncated: false)
            : FsListing(p, [fsFile('x')], truncated: false),
        join: (d, n) => '$d/$n',
        root: '/r',
        cancelled: () => false,
      );
      expect(
        [for (final f in r!.files) f.subfolders.single],
        ['_', 'a_.._.._b'],
      );
    });
  });
}
