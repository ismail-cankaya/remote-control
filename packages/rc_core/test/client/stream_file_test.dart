import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

/// Ajan: dosyanın aralığını 32 KB'lık parçalarla verir.
class _Agent {
  _Agent(this.data);
  Uint8List data;
  var etag = 'a';
  final asked = <(int, int)>[];

  /// Dolu ise veri bu dolana dek beklenir.
  Completer<void>? hold;

  /// Sıradaki isteklerin hatası.
  final errors = <RcClientException>[];

  /// Bu kadar bayttan sonra bağlantı kopar.
  int? cutAfter;
  var sent = 0;

  /// Bu kadar bayttan sonra veri gelmez.
  int? stallAt;

  Future<RemoteRange> range(int start, int end, String? tag) async {
    asked.add((start, end));
    if (errors.isNotEmpty) throw errors.removeAt(0);
    if (tag != null && tag != etag) start = 0;
    final out = StreamController<List<int>>();
    var stop = false;
    unawaited(() async {
      for (var at = start; at < end && !stop; at += 32 << 10) {
        await hold?.future;
        while (!stop && stallAt != null && sent >= stallAt!) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        await Future<void>.delayed(Duration.zero);
        if (stop) break;
        if (cutAfter case final c? when sent >= c) {
          cutAfter = null;
          out.addError(const RcConnectionClosedException());
          break;
        }
        final c = data.sublist(
          at,
          at + (32 << 10) > end ? end : at + (32 << 10),
        );
        sent += c.length;
        out.add(c);
      }
      if (!out.isClosed) await out.close();
    }());
    return RemoteRange(start, data.length, etag, out.stream, () {
      stop = true;
      if (!out.isClosed) unawaited(out.close());
    });
  }
}

void main() {
  late Directory dir;
  late File file;
  late _Agent agent;
  final open = <StreamFile>[];

  Uint8List bytes(int n) => Uint8List.fromList([
    for (var i = 0; i < n; i++) (i * 7 + i ~/ 251) & 255,
  ]);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('rc-stream');
    file = File('${dir.path}/tatil videosu.mp4');
    agent = _Agent(bytes(3 << 20));
  });
  tearDown(() async {
    for (final f in open) {
      await f.close();
    }
    open.clear();
    dir.deleteSync(recursive: true);
  });

  Future<StreamFile> start() async {
    final f = (await StreamFile.open(file, agent.data.length, agent.range))!;
    open.add(f);
    return f;
  }

  Future<(int, HttpHeaders, List<int>)> get(Uri u, [String? range]) async {
    final c = HttpClient();
    try {
      final q = await c.getUrl(u);
      if (range != null) q.headers.set('range', range);
      final r = await q.close();
      final b = BytesBuilder();
      await r.forEach(b.add);
      return (r.statusCode, r.headers, b.takeBytes());
    } finally {
      c.close(force: true);
    }
  }

  Future<void> until(bool Function() ok) async {
    for (var i = 0; i < 1000 && !ok(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(ok(), isTrue);
  }

  test('aralıklar birleşir, boşluk bulunur', () {
    final r = ByteRanges([(10, 20), (30, 40)]);
    expect(r.gapFrom(0, 50), (0, 10));
    expect(r.gapFrom(12, 50), (20, 30));
    expect(r.endFrom(12), 20);
    expect(r.endFrom(20), 20);
    r.add(20, 30);
    expect(r.list, [(10, 40)]);
    expect(r.gapFrom(10, 40), isNull);
    r.add(5, 5);
    expect(r.bytes, 30);
  });

  test('inerken okunur, bitince asıl adını alır', () async {
    final f = await start();
    final (code, h, got) = await get(f.url);
    expect(code, 200);
    expect(h.value('accept-ranges'), 'bytes');
    expect(h.value('content-type'), 'video/mp4');
    expect(got, agent.data);
    await until(() => f.complete);
    expect(await f.close(), isTrue);
    expect(file.readAsBytesSync(), agent.data);
    expect(dir.listSync(), hasLength(1));
  });

  test('inmemiş yer hemen istenir, gerisi arkada iner', () async {
    agent.hold = Completer();
    final f = await start();
    final far = (2 << 20) + 5;
    final reading = get(f.url, 'bytes=$far-${far + 99}');
    await until(() => agent.asked.any((r) => r.$1 == far));
    agent.hold!.complete();
    final (code, h, got) = await reading;
    expect(code, 206);
    expect(h.value('content-range'), 'bytes $far-${far + 99}/${3 << 20}');
    expect(got, agent.data.sublist(far, far + 100));
    await until(() => f.complete);
    expect(await f.close(), isTrue);
    expect(file.readAsBytesSync(), agent.data);
  });

  test('kapanınca kalan parçadan sürer', () async {
    agent.stallAt = 1 << 20;
    final f = await start();
    await until(() => f.bytes >= 1 << 20);
    expect(await f.close(), isFalse);
    expect(file.existsSync(), isFalse);
    final had = f.bytes;
    agent
      ..stallAt = null
      ..asked.clear();
    final again = await start();
    expect(again.bytes, had);
    await until(() => again.complete);
    expect(agent.asked.first.$1, had);
    expect(await again.close(), isTrue);
    expect(file.readAsBytesSync(), agent.data);
  });

  test('bağlantı kopunca kendiliğinden sürer', () async {
    agent.cutAfter = 1 << 20;
    final f = await start();
    final seen = <RcClientException?>[];
    f.changes.listen((_) => seen.add(f.error));
    expect((await get(f.url)).$3, agent.data);
    expect(seen, contains(isA<RcConnectionClosedException>()));
    expect(f.error, isNull);
  });

  test('dosya değiştiyse parçalar atılır', () async {
    agent.stallAt = 1 << 20;
    var f = await start();
    await until(() => f.bytes >= 1 << 20);
    await f.close();
    agent
      ..stallAt = null
      ..etag = 'b';
    f = await start();
    await until(() => f.fatal != null);
    expect(f.changed, isTrue);
    expect(await f.close(), isFalse);
    expect(dir.listSync(), isEmpty);
  });

  test('ajan reddederse yinelenmez, okuyan beklemez', () async {
    agent.errors.add(const RcRemoteException('not_found', 'yok'));
    final f = await start();
    await expectLater(get(f.url), throwsA(isA<HttpException>()));
    expect(f.fatal, isA<RcRemoteException>());
    expect(agent.asked, hasLength(1));
  });

  test('yazılamıyorsa saklanmadan verilir', () async {
    // Yarım dosyanın yerinde klasör var: açılamaz.
    Directory('${file.path}.stream').createSync();
    final f = await start();
    expect(f.unsaved, isTrue);
    expect((await get(f.url, 'bytes=100-')).$3, agent.data.sublist(100));
    expect(f.complete, isFalse);
    expect(await f.close(), isFalse);
  });

  test('anahtarsız istek ve bozuk aralık reddedilir', () async {
    final f = await start();
    final bad = f.url.replace(pathSegments: ['x', f.url.pathSegments.last]);
    expect((await get(bad)).$1, 404);
    expect((await get(f.url, 'bytes=${9 << 20}-')).$1, 416);
    expect(
      (await get(f.url, 'bytes=-10')).$3,
      agent.data.sublist((3 << 20) - 10),
    );
  });

  test('aynı dosya ikinci kez açılmaz', () async {
    await start();
    expect(await StreamFile.open(file, 5, agent.range), isNull);
  });
}
