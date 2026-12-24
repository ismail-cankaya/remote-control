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
  late ProviderContainer c;
  late FakeStore store;
  final pc = agent('pc-1');

  setUp(() {
    dir = Directory.systemTemp.createTempSync('rc-ui-transfers');
    gw = FakeTransferGateway();
    sink = FakeDownloadSink(dir);
    store = FakeStore([pc]);
    c = ProviderContainer(
      overrides: [
        transferGatewayProvider.overrideWithValue(gw),
        downloadSinkProvider.overrideWithValue(sink),
        pairedAgentStoreProvider.overrideWithValue(store),
        agentDiscoveryProvider.overrideWithValue(FakeDiscovery()),
      ],
    );
    addTearDown(c.dispose);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  TransfersNotifier n() => c.read(transfersProvider.notifier);
  TransferItem item(int id) =>
      c.read(transfersProvider).firstWhere((t) => t.id == id);
  Future<void> flush() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  final entry = fsFile('a.txt', size: 100);

  test('download progresses and completes via sink', () async {
    final id = n().download(pc, r'C:\a.txt', entry);
    expect(item(id).status, TransferStatus.running); // boş yer var
    await flush();
    final h = gw.handles.single;
    expect(h.kind, 'download');
    expect(h.remotePath, r'C:\a.txt');
    expect(h.etag, isNull);
    h.emit(50, 100);
    await flush();
    expect(item(id).transferred, 50);
    expect(item(id).total, 100);
    h.finish(const TransferResult(completed: true, etag: '"e1"'));
    await flush();
    expect(item(id).status, TransferStatus.done);
    expect(item(id).savedPath, 'İndirilenler/a.txt');
    expect(sink.finished.single.$2, 'a.txt');
    expect(sink.finished.single.$1.path, h.local.path);
  });

  test('karşıdan gelen ad temizlenmeden kaydedilmez', () async {
    for (final (name, safe) in [
      (r'..\..\Startup\a.bat', '.._.._Startup_a.bat'),
      (r'x\..\..\Startup\a.bat', 'x_.._.._Startup_a.bat'),
      ('../../a.txt', '.._.._a.txt'),
      ('Not 12:30.txt', 'Not 12_30.txt'),
    ]) {
      n().download(pc, '/x/$name', fsFile(name, size: 3));
      await flush();
      gw.handles.last.finish(const TransferResult(completed: true));
      await flush();
      expect(sink.finished.last.$2, safe);
    }
  });

  test('connection loss pauses and resume continues from offset', () async {
    final id = n().download(pc, r'C:\a.txt', entry);
    await flush();
    final h1 = gw.handles.single..currentEtag = '"e1"';
    h1.emit(40, 100);
    h1.fail(const RcConnectionClosedException());
    await flush();
    expect(item(id).status, TransferStatus.paused);
    expect(item(id).transferred, 40);

    n().resume(id);
    await flush();
    final h2 = gw.handles.last;
    expect(gw.handles, hasLength(2));
    expect(h2.local.path, h1.local.path);
    expect(h2.etag, '"e1"');
    expect(item(id).status, TransferStatus.running);
  });

  test('reconnect resumes interrupted transfers once', () async {
    final other = agent('pc-2');
    final id = n().download(pc, r'C:\a.txt', entry);
    final idOther = n().download(other, r'C:\b.txt', entry);
    await flush();
    final h1 = gw.handles.first..currentEtag = '"e1"';
    gw.handles[1].fail(const RcConnectionClosedException());
    h1.fail(const RcConnectionClosedException());
    final idCancelled = n().download(pc, r'C:\c.txt', entry);
    await flush();
    n().cancel(idCancelled); // kullanıcı duraklattı: kendiliğinden sürmez
    await flush();
    expect(item(id).status, TransferStatus.paused);

    n().resumeInterrupted('pc-1');
    await flush();
    expect(item(id).status, TransferStatus.running);
    expect(gw.handles.last.etag, '"e1"');
    expect(item(idOther).status, TransferStatus.paused);
    expect(item(idCancelled).status, TransferStatus.paused);

    // Yine koparsa ikinci kez kendiliğinden sürmez ("Devam et" kalır).
    gw.handles.last.fail(const RcConnectionClosedException());
    await flush();
    final count = gw.handles.length;
    n().resumeInterrupted('pc-1');
    await flush();
    expect(gw.handles, hasLength(count));
    expect(item(id).status, TransferStatus.paused);

    // Elle sürdürülüp yeniden koparsa sonraki yeniden bağlanmada yine bir kez sürer.
    n().resume(id);
    await flush();
    gw.handles.last.fail(const RcConnectionClosedException());
    await flush();
    n().resumeInterrupted('pc-1');
    await flush();
    expect(item(id).status, TransferStatus.running);
  });

  test('unreachable agent also pauses', () async {
    final id = n().download(pc, r'C:\a.txt', entry);
    await flush();
    gw.handles.single.fail(RcUnreachableException('h', 1));
    await flush();
    expect(item(id).status, TransferStatus.paused);
  });

  test('upload conflict asks overwrite', () async {
    final f = File('${dir.path}/u.bin')..writeAsBytesSync([1, 2, 3]);
    final id = n().upload(pc, PickedFile('u.bin', f), r'C:\x\u.bin');
    await flush();
    final h1 = gw.handles.single;
    expect(h1.kind, 'upload');
    expect(h1.overwrite, isFalse);
    expect(item(id).total, 3);
    h1.fail(const RcTransferConflict('Hedef zaten var'));
    await flush();
    expect(item(id).status, TransferStatus.failed);
    expect(item(id).conflict, isTrue);

    n().overwrite(id);
    await flush();
    expect(gw.handles.last.overwrite, isTrue);
    expect(item(id).conflict, isFalse);
    gw.handles.last.finish(const TransferResult(completed: true));
    await flush();
    expect(item(id).status, TransferStatus.done);
  });

  test('skip removes conflicting upload', () async {
    final f = File('${dir.path}/u.bin')..writeAsBytesSync([1]);
    final id = n().upload(pc, PickedFile('u.bin', f), r'C:\u.bin');
    await flush();
    gw.handles.single.fail(const RcTransferConflict('var'));
    await flush();
    n().remove(id);
    expect(c.read(transfersProvider), isEmpty);
  });

  test('queue runs two at a time', () async {
    final ids = [
      for (final p in ['a', 'b', 'c'])
        n().download(pc, 'C:\\$p.txt', fsFile('$p.txt')),
    ];
    await flush();
    expect(gw.handles, hasLength(2));
    expect(item(ids[2]).status, TransferStatus.queued);
    gw.handles.first.finish(const TransferResult(completed: true));
    await flush();
    expect(gw.handles, hasLength(3));
    expect(item(ids[2]).status, TransferStatus.running);
  });

  test('cancel keeps partial and retry resumes', () async {
    final id = n().download(pc, r'C:\a.txt', entry);
    await flush();
    final h1 = gw.handles.single..currentEtag = '"e1"';
    h1.local.writeAsBytesSync(List.filled(30, 1));
    n().cancel(id);
    await flush();
    expect(h1.cancelled, isTrue);
    expect(item(id).status, TransferStatus.paused);
    expect(h1.local.existsSync(), isTrue);

    n().resume(id);
    await flush();
    expect(gw.handles.last.etag, '"e1"');
    expect(gw.handles.last.local.path, h1.local.path);
  });

  test('removing a paused download deletes its partial file', () async {
    final id = n().download(pc, r'C:\a.txt', entry);
    await flush();
    final h = gw.handles.single;
    h.local.writeAsBytesSync([1]);
    n().cancel(id);
    await flush();
    n().remove(id);
    expect(h.local.existsSync(), isFalse);
  });

  test(
    'removing running download deletes partial after handle completes',
    () async {
      gw.lingerOnCancel = true;
      final id = n().download(pc, r'C:\a.txt', entry);
      await flush();
      final h = gw.handles.single..currentEtag = '"e1"';
      h.emit(10, 100); // ETag yan dosyası yazılır
      await flush();
      h.local.writeAsBytesSync([1, 2]);
      n().remove(id);
      expect(c.read(transfersProvider), isEmpty);
      expect(h.cancelled, isTrue);
      // İstemci iptalden sonra son parçayı yazıp dosyayı kapatıyor.
      h.local.writeAsBytesSync([1, 2, 3], mode: FileMode.append);
      h.finish(const TransferResult(completed: false, etag: '"e1"'));
      await flush();
      expect(h.local.existsSync(), isFalse);
      expect(File('${h.local.path}.etag').existsSync(), isFalse);
    },
  );

  test('download resumes after app restart via etag next to partial', () async {
    final id = n().download(pc, r'C:\a.txt', entry);
    await flush();
    final h1 = gw.handles.single..currentEtag = '"e1"';
    h1.local.writeAsBytesSync(List.filled(30, 1));
    h1.emit(30, 100); // ETag yanıtla geldi; uygulama burada öldürülebilir
    await flush();
    expect(item(id).status, TransferStatus.running);

    // Uygulama yeniden açıldı: liste boş, yarım dosya ve ETag diskte.
    final c2 = ProviderContainer(
      overrides: [
        transferGatewayProvider.overrideWithValue(gw),
        downloadSinkProvider.overrideWithValue(sink),
        pairedAgentStoreProvider.overrideWithValue(store),
        agentDiscoveryProvider.overrideWithValue(FakeDiscovery()),
      ],
    );
    addTearDown(c2.dispose);
    c2.read(transfersProvider.notifier).download(pc, r'C:\a.txt', entry);
    await flush();
    final h2 = gw.handles.last;
    expect(h2.local.path, h1.local.path);
    expect(h2.etag, '"e1"');

    h2.finish(const TransferResult(completed: true, etag: '"e1"'));
    await flush();
    expect(File('${h1.local.path}.etag').existsSync(), isFalse);
  });

  test('changed remote file restarts with notice', () async {
    final id = n().download(pc, r'C:\a.txt', entry);
    await flush();
    gw.handles.single.finish(
      const TransferResult(completed: true, etag: '"e2"', restarted: true),
    );
    await flush();
    expect(item(id).status, TransferStatus.done);
    expect(item(id).restarted, isTrue);
  });

  test('other errors fail and retry starts again', () async {
    final id = n().download(pc, r'C:\a.txt', entry);
    await flush();
    gw.handles.single.fail(
      const RcRemoteException('permission_denied', 'Bu konuma erişim yasak'),
    );
    await flush();
    expect(item(id).status, TransferStatus.failed);
    expect(item(id).error, isA<RcRemoteException>());
    n().resume(id);
    await flush();
    expect(gw.handles, hasLength(2));
  });

  group('ad yardımcıları', () {
    test('uniqueFileName adds (n) before extension', () {
      final taken = {'rapor.pdf', 'rapor (1).pdf', 'README', 'a.tar.gz'};
      expect(uniqueFileName('yeni.pdf', taken.contains), 'yeni.pdf');
      expect(uniqueFileName('rapor.pdf', taken.contains), 'rapor (2).pdf');
      expect(uniqueFileName('README', taken.contains), 'README (1)');
      expect(uniqueFileName('a.tar.gz', taken.contains), 'a.tar (1).gz');
      expect(uniqueFileName('.gizli', {'.gizli'}.contains), '.gizli (1)');
    });

    test('partialFileName is stable and distinct', () {
      final m = DateTime.utc(2026, 1, 1);
      final a = partialFileName('pc-1', r'C:\a.txt', 10, m);
      expect(a, partialFileName('pc-1', r'C:\a.txt', 10, m));
      expect(a, endsWith('.rcdl'));
      expect(a, isNot(partialFileName('pc-1', r'C:\b.txt', 10, m)));
      expect(a, isNot(partialFileName('pc-1', r'C:\a.txt', 11, m)));
      expect(a, isNot(partialFileName('pc-2', r'C:\a.txt', 10, m)));
      expect(a, matches(RegExp(r'^[0-9a-f]{16}\.rcdl$')));
    });
  });

  test(
    'aktarım ajanın güncel adresine gider (panel adres değiştirdiyse)',
    () async {
      await c.read(pairedAgentsProvider.future);
      await c.read(pairedAgentsProvider.notifier).promote('pc-1', (
        host: '100.64.0.7',
        port: 47800,
      ));
      n().download(pc, r'C:\a.txt', entry);
      await flush();
      expect(gw.hosts, ['100.64.0.7:47800']);
    },
  );

  group('bağlantı ayaktayken geç kopan aktarım', () {
    late ProviderContainer c3;
    setUp(() {
      c3 = ProviderContainer(
        overrides: [
          transferGatewayProvider.overrideWithValue(gw),
          downloadSinkProvider.overrideWithValue(sink),
          pairedAgentStoreProvider.overrideWithValue(store),
          agentDiscoveryProvider.overrideWithValue(FakeDiscovery()),
          transferAutoResumeDelayProvider.overrideWithValue(
            const Duration(milliseconds: 20),
          ),
        ],
      );
      addTearDown(c3.dispose);
    });
    TransfersNotifier n3() => c3.read(transfersProvider.notifier);
    TransferItem item3(int id) =>
        c3.read(transfersProvider).firstWhere((t) => t.id == id);
    Future<void> wait() =>
        Future<void>.delayed(const Duration(milliseconds: 60));

    test('kısa beklemeyle bir kez sürer', () async {
      final id = n3().download(pc, r'C:\a.txt', entry);
      await flush();
      gw.handles.single.fail(const RcConnectionClosedException());
      await flush();
      expect(item3(id).status, TransferStatus.paused);
      await wait();
      expect(gw.handles, hasLength(2));
      expect(item3(id).status, TransferStatus.running);
      // Yine koparsa ikinci kez kendiliğinden sürmez.
      gw.handles.last.fail(const RcConnectionClosedException());
      await wait();
      expect(gw.handles, hasLength(2));
      expect(item3(id).status, TransferStatus.paused);
    });

    test(
      'yeniden bağlanma sürerken beklenir (resumeInterrupted sürdürür)',
      () async {
        // Panel açık ve bağlantı yeniden kuruluyor: şerit durumu dinleniyor.
        final sub = c3.listen(linkStatusProvider('pc-1'), (_, _) {});
        addTearDown(sub.close);
        c3.read(linkStatusProvider('pc-1').notifier).set(const LinkStatus(1));
        final id = n3().download(pc, r'C:\a.txt', entry);
        await flush();
        gw.handles.single.fail(const RcConnectionClosedException());
        await wait();
        expect(gw.handles, hasLength(1));
        expect(item3(id).status, TransferStatus.paused);
        n3().resumeInterrupted('pc-1');
        await flush();
        expect(gw.handles, hasLength(2));
      },
    );

    test('kullanıcı duraklattıysa ve diğer hatalarda sürmez', () async {
      final id = n3().download(pc, r'C:\a.txt', entry);
      await flush();
      n3().cancel(id);
      await wait();
      expect(gw.handles, hasLength(1));
      expect(item3(id).status, TransferStatus.paused);
    });
  });

  group('mobil veri', () {
    late ProviderContainer c4;
    Future<bool> Function() metered = () async => true;
    setUp(() {
      metered = () async => true;
      c4 = ProviderContainer(
        overrides: [
          transferGatewayProvider.overrideWithValue(gw),
          downloadSinkProvider.overrideWithValue(sink),
          pairedAgentStoreProvider.overrideWithValue(store),
          agentDiscoveryProvider.overrideWithValue(FakeDiscovery()),
          appPrefsStoreProvider.overrideWithValue(FakePrefsStore()),
          meteredProvider.overrideWithValue(() => metered()),
          transferAutoResumeDelayProvider.overrideWithValue(
            const Duration(milliseconds: 20),
          ),
          transferNetworkCheckProvider.overrideWithValue(
            const Duration(milliseconds: 10),
          ),
        ],
      );
      addTearDown(c4.dispose);
    });
    TransfersNotifier n4() => c4.read(transfersProvider.notifier);
    TransferItem item4(int id) =>
        c4.read(transfersProvider).firstWhere((t) => t.id == id);
    Future<void> wait() =>
        Future<void>.delayed(const Duration(milliseconds: 60));

    test(
      'ölçülü ağda kopan aktarım kendiliğinden sürmez; Wi-Fi\'de sürer',
      () async {
        metered = () async => false;
        final id = n4().download(pc, r'C:\a.txt', entry);
        await flush();
        metered = () async => true;
        gw.handles.single.fail(const RcConnectionClosedException());
        await wait();
        n4().resumeInterrupted('pc-1');
        await wait();
        expect(gw.handles, hasLength(1));
        expect(item4(id).status, TransferStatus.paused);
        metered = () async => false;
        n4().resumeInterrupted('pc-1');
        await flush();
        expect(gw.handles, hasLength(2));
        expect(item4(id).status, TransferStatus.running);
      },
    );

    test('süren aktarım mobil veriye geçince durur, Wi-Fi\'de sürer', () async {
      // VPN üzerinden bağlantı ağ değişince kopmayabilir.
      metered = () async => false;
      final id = n4().download(pc, r'C:\a.txt', entry);
      final ok = n4().download(pc, r'C:\b.txt', entry, mobileOk: true);
      await wait();
      expect(item4(id).status, TransferStatus.running);
      metered = () async => true;
      await wait();
      expect(item4(id).status, TransferStatus.paused);
      expect(item4(id).error, isA<MobileDataHold>());
      expect(item4(ok).status, TransferStatus.running);
      metered = () async => false;
      await wait();
      expect(item4(id).status, TransferStatus.running);
      expect(gw.handles, hasLength(3));
    });

    test('sıradakiler ağ değişince mobil veride başlamaz', () async {
      metered = () async => false;
      final ids = [
        for (final f in ['a', 'b', 'c']) n4().download(pc, 'C:\\$f.txt', entry),
      ];
      await flush();
      expect(gw.handles, hasLength(2));
      metered = () async => true;
      gw.handles.first.finish(const TransferResult(completed: true));
      await wait();
      expect(gw.handles, hasLength(2));
      expect(item4(ids[2]).status, TransferStatus.paused);
      expect(item4(ids[2]).error, isA<MobileDataHold>());
      n4().resume(ids[2], mobileOk: true);
      await flush();
      expect(item4(ids[2]).status, TransferStatus.running);
    });

    test(
      'onaylı aktarım başlar; ağ türü okunamazsa onaysız başlamaz',
      () async {
        metered = () async => throw StateError('kanal yok');
        final held = n4().download(pc, r'C:\a.txt', entry);
        final ok = n4().download(pc, r'C:\b.txt', entry, mobileOk: true);
        await flush();
        expect(item4(held).status, TransferStatus.paused);
        expect(item4(ok).status, TransferStatus.running);
      },
    );

    test('soru kapalıysa ağ türüne bakılmaz', () async {
      await c4
          .read(appPrefsProvider.notifier)
          .change((p) => p.copyWith(askOnMobileData: false));
      final id = n4().download(pc, r'C:\a.txt', entry);
      await flush();
      expect(item4(id).status, TransferStatus.running);
    });
  });
}
