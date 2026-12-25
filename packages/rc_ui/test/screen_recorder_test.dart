import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';
import 'h264_samples.dart';

/// Kare başına bir NAL dilimi olan örneği karelere böler.
List<({Uint8List au, bool key})> frames(Uint8List clip) {
  final out = <({Uint8List au, bool key})>[];
  final cur = BytesBuilder();
  for (final n in splitNals(clip)) {
    cur
      ..add([0, 0, 0, 1])
      ..add(n);
    final t = n[0] & 0x1f;
    if (t == 1 || t == 5) out.add((au: cur.takeBytes(), key: t == 5));
  }
  return out;
}

/// Ajanın yolladığı mesajlar; kareler [chunk] baytlık parçalara bölünür.
Iterable<Uint8List> messages(
  Uint8List au,
  int ms,
  bool key, {
  int chunk = 50,
}) sync* {
  for (var i = 0; i < au.length; i += chunk) {
    final end = i + chunk < au.length ? i + chunk : au.length;
    yield Uint8List.fromList([
      (i == 0 ? 1 : 0) | (end == au.length ? 2 : 0) | (key ? 4 : 0),
      ms >> 24 & 255, ms >> 16 & 255, ms >> 8 & 255, ms & 255, //
      ...au.sublist(i, end),
    ]);
  }
}

int find(Uint8List b, String type) {
  final t = type.codeUnits;
  for (var i = 0; i + 4 <= b.length; i++) {
    if (b[i] == t[0] &&
        b[i + 1] == t[1] &&
        b[i + 2] == t[2] &&
        b[i + 3] == t[3]) {
      return i;
    }
  }
  return -1;
}

void main() {
  late Directory dir;
  late FakeDownloadSink sink;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('kayit');
    sink = FakeDownloadSink(dir);
  });
  tearDown(() => dir.delete(recursive: true));

  test('SPS boyutu kırpmayla birlikte okunur; bozuk olan null', () {
    Uint8List sps(Uint8List clip) =>
        splitNals(clip).firstWhere((n) => n[0] & 0x1f == 7);
    expect(parseSps(sps(clip66x50)), (width: 66, height: 50));
    expect(parseSps(sps(clip98x64)), (width: 98, height: 64));
    expect(parseSps(Uint8List.fromList([0x67, 0x42, 0, 0])), isNull);
  });

  test(
    'kareler oynatılabilir MP4 olur; dizin kare sayısı ve süreyi taşır',
    () async {
      final r = ScreenRecorder(sink, 'd', 'Ekran kaydı');
      final f = frames(clip66x50);
      expect(f, hasLength(40));
      // Anahtar kareden önce gelen kare atlanır.
      messages(f[1].au, 0, false).forEach(r.add);
      for (final (i, x) in f.indexed) {
        messages(x.au, i * 33 + (i > 20 ? 1000 : 0), x.key).forEach(r.add);
      }
      final res = await r.finish();
      expect(res.error, isNull);
      expect(res.files, ['İndirilenler/Ekran kaydı.mp4']);
      final file = sink.finished.single.$1;
      if (Platform.environment['RC_KEEP_MP4'] case final keep?) {
        await file.copy('$keep/one.mp4');
      }
      final b = await file.readAsBytes();
      final d = ByteData.sublistView(b);
      final mdat = d.getUint64(40);
      expect(
        find(b, 'moov'),
        32 + mdat + 4,
        reason: 'moov mdat bitince başlar',
      );
      expect(d.getUint32(find(b, 'stsz') + 12), 40);
      expect(d.getUint32(find(b, 'stss') + 8), 2, reason: '1. ve 31. kare');
      final total = d.getUint32(find(b, 'mvhd') + 20);
      expect(total, inInclusiveRange(39 * 33 + 1000, 39 * 33 + 6000));
    },
  );

  test('boyut değişince yeni dosya açılır', () async {
    final r = ScreenRecorder(sink, 'd', 'K');
    var ms = 0;
    for (final x in [...frames(clip66x50), ...frames(clip98x64)]) {
      messages(x.au, ms += 33, x.key, chunk: 32768).forEach(r.add);
    }
    final res = await r.finish();
    expect(res.files, ['İndirilenler/K.mp4', 'İndirilenler/K (2).mp4']);
    if (Platform.environment['RC_KEEP_MP4'] case final keep?) {
      for (final (i, f) in sink.finished.indexed) {
        await f.$1.copy('$keep/part$i.mp4');
      }
    }
  });

  test(
    'hiç kare gelmezse dosya yok; ikinci bitirme aynı sonucu döner',
    () async {
      final r = ScreenRecorder(sink, 'd', 'K');
      r.add(Uint8List(3));
      expect((await r.finish()).files, isEmpty);
      expect((await r.finish()).error, isNull);
      expect(dir.listSync(), isEmpty);
    },
  );

  test('yazılamayan yer hata verir ve kaydın durmasını ister', () async {
    var failed = 0;
    final r = ScreenRecorder(
      FakeDownloadSink(Directory('${dir.path}/yok')),
      'd',
      'K',
      onFailed: () => failed++,
    );
    final f = frames(clip66x50);
    messages(f[0].au, 0, true).forEach(r.add);
    messages(f[1].au, 33, false).forEach(r.add);
    final res = await r.finish();
    expect(res.error, isA<FileSystemException>());
    expect(res.files, isEmpty);
    expect(failed, 1);
  });
}
