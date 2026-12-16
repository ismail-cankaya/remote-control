import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

import 'fake_agent.dart';

typedef Handler = FutureOr<void> Function(HttpRequest req);

/// Sabit sertifikalı, betiklenebilir HTTPS sunucusu (`/files`).
class FakeFiles {
  FakeFiles._(this.server);
  final HttpServer server;
  final requests = <HttpRequest>[];
  final bodies = <List<int>>[];
  Handler handler = (r) => r.response.close();

  static Future<FakeFiles> start() async {
    final ctx = SecurityContext()
      ..useCertificateChain(fixturePath('test_cert.pem'))
      ..usePrivateKey(fixturePath('test_key.pem'));
    final s = await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, ctx);
    final f = FakeFiles._(s);
    s.listen((req) async {
      f.requests.add(req);
      try {
        await f.handler(req);
      } catch (_) {
        // istemci kopardı
      }
    });
    return f;
  }

  Future<void> close() => server.close(force: true);
}

Uint8List bytes(int n, [int seed = 0]) =>
    Uint8List.fromList([for (var i = 0; i < n; i++) (i * 31 + seed) & 0xff]);

void main() {
  late FakeFiles srv;
  late Directory dir;
  late TransferClient tc;

  setUp(() async {
    srv = await FakeFiles.start();
    dir = await Directory.systemTemp.createTemp('rc-transfer');
    tc = TransferClient(
      PairedAgent(
        deviceId: 'pc',
        name: 'PC',
        host: '127.0.0.1',
        port: srv.server.port,
        fingerprint: fingerprintOf('test'),
        token: 'gizli-token',
      ),
    );
  });
  tearDown(() async {
    tc.close();
    await srv.close();
    await dir.delete(recursive: true);
  });

  group('indirme', () {
    final data = bytes(300000);

    Future<void> serve(HttpRequest r, {String etag = '"e1"'}) async {
      final range = r.headers.value('range');
      final ifRange = r.headers.value('if-range');
      r.response.headers.set('etag', etag);
      if (range != null && (ifRange == null || ifRange == etag)) {
        final start = int.parse(
          RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!,
        );
        r.response.statusCode = 206;
        r.response.headers.set(
          'content-range',
          'bytes $start-${data.length - 1}/${data.length}',
        );
        r.response.contentLength = data.length - start;
        r.response.add(data.sublist(start));
      } else {
        r.response.contentLength = data.length;
        r.response.add(data);
      }
      await r.response.close();
    }

    test('baştan: token, yol ve ETag', () async {
      srv.handler = serve;
      final f = File('${dir.path}/a.part');
      final t = tc.download(r'C:\x\a.bin', f);
      final progress = <TransferProgress>[];
      t.progress.listen(progress.add);
      final r = await t.done;
      expect(r.completed, isTrue);
      expect(r.restarted, isFalse);
      expect(r.etag, '"e1"');
      expect(await f.readAsBytes(), data);
      final req = srv.requests.single;
      expect(req.method, 'GET');
      expect(req.uri.path, '/files/download');
      expect(req.uri.queryParameters['path'], r'C:\x\a.bin');
      expect(req.headers.value('authorization'), 'Bearer gizli-token');
      expect(req.headers.value('range'), isNull);
      expect(progress, isNotEmpty);
      for (var i = 1; i < progress.length; i++) {
        expect(
          progress[i].transferred,
          greaterThanOrEqualTo(progress[i - 1].transferred),
        );
      }
      expect(progress.last.transferred, data.length);
      expect(progress.last.total, data.length);
    });

    test('devam: Range + If-Range, sona eklenir', () async {
      srv.handler = serve;
      final f = File('${dir.path}/a.part')
        ..writeAsBytesSync(data.sublist(0, 1000));
      final r = await tc.download(r'C:\a', f, etag: '"e1"').done;
      expect(r.completed, isTrue);
      expect(r.restarted, isFalse);
      expect(srv.requests.single.headers.value('range'), 'bytes=1000-');
      expect(srv.requests.single.headers.value('if-range'), '"e1"');
      expect(await f.readAsBytes(), data);
    });

    test('dosya değişti: 200 gelir, yarım dosya baştan yazılır', () async {
      srv.handler = (r) => serve(r, etag: '"e2"');
      final f = File('${dir.path}/a.part')
        ..writeAsBytesSync(List.filled(5000, 7));
      final r = await tc.download(r'C:\a', f, etag: '"e1"').done;
      expect(r.completed, isTrue);
      expect(r.restarted, isTrue);
      expect(r.etag, '"e2"');
      expect(await f.readAsBytes(), data);
    });

    test('ETag bilinmiyorsa yarım dosya güvenilmez, baştan alınır', () async {
      srv.handler = serve;
      final f = File('${dir.path}/a.part')
        ..writeAsBytesSync(List.filled(10, 1));
      final r = await tc.download(r'C:\a', f).done;
      expect(srv.requests.single.headers.value('range'), isNull);
      expect(r.restarted, isTrue);
      expect(await f.readAsBytes(), data);
    });

    test('iptal: akış durur, yarım dosya kalır', () async {
      final gate = Completer<void>();
      srv.handler = (r) async {
        r.response.headers.set('etag', '"e1"');
        r.response.contentLength = data.length;
        r.response.add(data.sublist(0, 100000));
        await r.response.flush();
        await gate.future;
        r.response.add(data.sublist(100000));
        await r.response.close();
      };
      final f = File('${dir.path}/a.part');
      final t = tc.download(r'C:\a', f);
      await t.progress.firstWhere((p) => p.transferred >= 100000);
      t.cancel();
      final r = await t.done;
      gate.complete();
      expect(r.completed, isFalse);
      expect(r.etag, '"e1"');
      expect(f.lengthSync(), 100000);
    });

    test(
      'yarıda kopma: hata, ama ETag ve yarım dosya devam için kalır',
      () async {
        srv.handler = (r) async {
          r.response.headers.set('etag', '"e1"');
          r.response.contentLength = data.length;
          r.response.add(data.sublist(0, 50000));
          await r.response.flush();
          await srv.server.close(force: true); // bağlantıyı yarıda kes
        };
        final f = File('${dir.path}/a.part');
        final t = tc.download(r'C:\a', f);
        await expectLater(t.done, throwsA(isA<RcConnectionClosedException>()));
        expect(t.etag, '"e1"');
        expect(f.lengthSync(), greaterThan(0));
      },
    );

    test('veri gelmezse boşta kalma süresiyle kopar', () async {
      final gate = Completer<void>();
      addTearDown(() => gate.isCompleted ? null : gate.complete());
      srv.handler = (r) async {
        r.response.headers.set('etag', '"e1"');
        r.response.contentLength = data.length;
        r.response.add(data.sublist(0, 1000));
        await r.response.flush();
        await gate.future; // ağ sessizce düştü
      };
      final quick = TransferClient(
        tc.agent,
        idleTimeout: const Duration(milliseconds: 300),
      );
      addTearDown(quick.close);
      final t = quick.download(r'C:\a', File('${dir.path}/a.part'));
      await expectLater(
        t.done.timeout(const Duration(seconds: 5)),
        throwsA(isA<RcConnectionClosedException>()),
      );
    });

    test('hata gövdesi RcRemoteException olur', () async {
      srv.handler = (r) {
        r.response.statusCode = 403;
        r.response.headers.contentType = ContentType.json;
        r.response.write(
          jsonEncode({
            'code': 'permission_denied',
            'message': 'Bu konuma erişim yasak',
          }),
        );
        return r.response.close();
      };
      await expectLater(
        tc.download(r'C:\a', File('${dir.path}/a.part')).done,
        throwsA(
          isA<RcRemoteException>()
              .having((e) => e.code, 'code', 'permission_denied')
              .having((e) => e.message, 'message', 'Bu konuma erişim yasak'),
        ),
      );
    });

    test('yanlış parmak izi: RcPinMismatchException, istek gitmez', () async {
      srv.handler = serve;
      final bad = TransferClient(
        PairedAgent(
          deviceId: 'pc',
          name: 'PC',
          host: '127.0.0.1',
          port: srv.server.port,
          fingerprint: 'ab' * 32,
          token: 'gizli-token',
        ),
      );
      addTearDown(bad.close);
      await expectLater(
        bad.download(r'C:\a', File('${dir.path}/a.part')).done,
        throwsA(isA<RcPinMismatchException>()),
      );
      expect(srv.requests, isEmpty);
    });
  });

  group('yükleme', () {
    final data = bytes(250000, 3);

    /// Basit ajan: HEAD ofseti verir, PUT parçaları biriktirir.
    void agentLike({int offset = 0, int? cutAt}) {
      final got = <int>[...data.sublist(0, offset)];
      srv.handler = (r) async {
        if (r.method == 'HEAD') {
          r.response.headers.set('upload-offset', '${got.length}');
          return r.response.close();
        }
        final cr = r.headers.value('content-range');
        final start = cr == null
            ? 0
            : int.parse(RegExp(r'bytes (\d+)-').firstMatch(cr)!.group(1)!);
        if (start != got.length) {
          r.response.statusCode = 409;
          r.response.headers.set('upload-offset', '${got.length}');
          return r.response.close();
        }
        await for (final c in r) {
          got.addAll(c);
          srv.bodies.add(c);
          if (cutAt != null && got.length >= cutAt) {
            got.removeRange(cutAt, got.length);
            await r.response.detachSocket().then((s) => s.destroy());
            return;
          }
        }
        r.response.statusCode = got.length == data.length ? 201 : 204;
        r.response.headers.set('upload-offset', '${got.length}');
        await r.response.close();
      };
    }

    test('baştan: HEAD sonra PUT, sorgu ve başlıklar', () async {
      agentLike();
      final f = File('${dir.path}/u.bin')..writeAsBytesSync(data);
      final progress = <TransferProgress>[];
      final t = tc.upload(f, r'C:\hedef\u.bin', overwrite: true);
      t.progress.listen(progress.add);
      final r = await t.done;
      expect(r.completed, isTrue);
      expect(srv.requests.map((e) => e.method), ['HEAD', 'PUT']);
      final put = srv.requests[1];
      expect(put.uri.path, '/files/upload');
      expect(put.uri.queryParameters, {
        'path': r'C:\hedef\u.bin',
        'size': '${data.length}',
        'overwrite': '1',
      });
      expect(put.headers.value('authorization'), 'Bearer gizli-token');
      expect(put.headers.value('content-range'), isNull);
      expect(progress.last.transferred, data.length);
    });

    test('devam: HEAD ofsetinden Content-Range ile', () async {
      agentLike(offset: 100000);
      final f = File('${dir.path}/u.bin')..writeAsBytesSync(data);
      final r = await tc.upload(f, r'C:\u.bin').done;
      expect(r.completed, isTrue);
      final put = srv.requests[1];
      expect(put.uri.queryParameters['overwrite'], '0');
      expect(
        put.headers.value('content-range'),
        'bytes 100000-${data.length - 1}/${data.length}',
      );
      expect(put.headers.contentLength, data.length - 100000);
    });

    test(
      '409 + Upload-Offset: ajanın ofsetiyle bir kez yeniden dener',
      () async {
        var first = true;
        agentLike(offset: 50000);
        final inner = srv.handler;
        srv.handler = (r) async {
          if (r.method == 'HEAD' && first) {
            first = false;
            r.response.headers.set('upload-offset', '0'); // eski bilgi
            return r.response.close();
          }
          return inner(r);
        };
        final f = File('${dir.path}/u.bin')..writeAsBytesSync(data);
        final r = await tc.upload(f, r'C:\u.bin').done;
        expect(r.completed, isTrue);
        expect(srv.requests.map((e) => e.method), ['HEAD', 'PUT', 'PUT']);
        expect(
          srv.requests[2].headers.value('content-range'),
          startsWith('bytes 50000-'),
        );
      },
    );

    test('409 (hedef var) → RcTransferConflict', () async {
      srv.handler = (r) {
        if (r.method == 'PUT') {
          r.response.statusCode = 409;
          r.response.headers.contentType = ContentType.json;
          r.response.write(
            jsonEncode({'code': 'conflict', 'message': 'Hedef zaten var'}),
          );
        } else {
          r.response.headers.set('upload-offset', '0');
        }
        return r.response.close();
      };
      final f = File('${dir.path}/u.bin')..writeAsBytesSync(data);
      await expectLater(
        tc.upload(f, r'C:\u.bin').done,
        throwsA(
          isA<RcTransferConflict>().having((e) => e.code, 'code', 'conflict'),
        ),
      );
    });

    test('hedef var: HEAD 409, gövde gönderilmez', () async {
      srv.handler = (r) {
        expect(r.method, 'HEAD');
        expect(r.uri.queryParameters['overwrite'], '0');
        r.response.statusCode = 409;
        return r.response.close();
      };
      final f = File('${dir.path}/u.bin')..writeAsBytesSync(data);
      await expectLater(
        tc.upload(f, r'C:\u.bin').done,
        throwsA(isA<RcTransferConflict>()),
      );
      expect(srv.requests.map((e) => e.method), ['HEAD']);
    });

    test('bağlantı koparsa RcConnectionClosedException', () async {
      agentLike(cutAt: 60000);
      final f = File('${dir.path}/u.bin')..writeAsBytesSync(data);
      await expectLater(
        tc.upload(f, r'C:\u.bin').done,
        throwsA(isA<RcConnectionClosedException>()),
      );
    });

    test('iptal: istek kesilir, completed false', () async {
      final started = Completer<void>();
      srv.handler = (r) async {
        if (r.method == 'HEAD') {
          r.response.headers.set('upload-offset', '0');
          return r.response.close();
        }
        await for (final _ in r) {
          if (!started.isCompleted) started.complete();
        }
        await r.response.close();
      };
      final big = File('${dir.path}/big.bin')
        ..writeAsBytesSync(Uint8List(32 << 20));
      final t = tc.upload(big, r'C:\big.bin');
      await started.future;
      t.cancel();
      final r = await t.done;
      expect(r.completed, isFalse);
    });

    test('upload idles out after idleTimeout', () async {
      // Ajan gövdeyi okumayı bırakır (ağ sessizce düştü): yazma beklemede kalır.
      final gate = Completer<void>();
      addTearDown(() => gate.isCompleted ? null : gate.complete());
      srv.handler = (r) async {
        if (r.method == 'HEAD') {
          r.response.headers.set('upload-offset', '0');
          return r.response.close();
        }
        final sub = r.listen(null);
        sub.pause();
        await gate.future;
        await sub.cancel();
      };
      final quick = TransferClient(
        tc.agent,
        idleTimeout: const Duration(milliseconds: 300),
      );
      addTearDown(quick.close);
      final big = File('${dir.path}/big.bin')
        ..writeAsBytesSync(Uint8List(64 << 20));
      await expectLater(
        quick
            .upload(big, r'C:\big.bin')
            .done
            .timeout(const Duration(seconds: 10)),
        throwsA(isA<RcConnectionClosedException>()),
      );
    });

    test('boş dosya: size=0, gövdesiz PUT', () async {
      srv.handler = (r) {
        if (r.method == 'HEAD') r.response.headers.set('upload-offset', '0');
        if (r.method == 'PUT') r.response.statusCode = 201;
        return r.response.close();
      };
      final f = File('${dir.path}/bos.txt')..writeAsBytesSync([]);
      final r = await tc.upload(f, r'C:\bos.txt').done;
      expect(r.completed, isTrue);
      expect(srv.requests.last.uri.queryParameters['size'], '0');
    });
  });
}
