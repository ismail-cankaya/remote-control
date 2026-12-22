import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

/// Referans resimler Linux'ta üretilir. Windows harf kenarlarını başka yumuşatır; bu yüzden
/// oradaki ham fark %1'i aşar ama yerleşim ve renkler aynıdır.
///
/// Her işletim sisteminde [visibleDiff] en çok %0,4 olabilir. Linux'ta ayrıca ham fark %1'i
/// geçemez.
class TolerantComparator extends LocalFileComparator {
  TolerantComparator(super.testFile);

  static const maxVisible = 0.004;
  static const maxRawOnLinux = 0.01;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final want = Uint8List.fromList(await getGoldenBytes(golden));
    final r = await GoldenFileComparator.compareLists(imageBytes, want);
    try {
      if (r.passed) return true;
      final visible = visibleDiff(
        await Pixels.decode(imageBytes),
        await Pixels.decode(want),
      );
      if (visible <= maxVisible &&
          (!Platform.isLinux || r.diffPercent <= maxRawOnLinux)) {
        return true;
      }
      final percent = (visible * 100).toStringAsFixed(2);
      fail(
        '${await generateFailureOutput(r, golden, basedir)}\n'
        'Yazı kenarları dışındaki fark: %$percent',
      );
    } finally {
      r.dispose();
    }
  }
}

/// Çözülmüş resim (RGBA).
class Pixels {
  const Pixels(this.width, this.height, this.rgba);
  final int width;
  final int height;
  final Uint8List rgba;

  static Future<Pixels> decode(Uint8List png) async {
    final codec = await ui.instantiateImageCodec(png);
    final image = (await codec.getNextFrame()).image;
    final data = await image.toByteData();
    final p = Pixels(image.width, image.height, data!.buffer.asUint8List());
    image.dispose();
    codec.dispose();
    return p;
  }
}

/// Yazı kenarı yumuşatmasıyla açıklanamayan noktaların oranı (0–1). Bir nokta şu durumda
/// sayılır:
/// - rengi, öbür resimdeki 3×3 komşuluğun renk aralığından 32'den fazla taşıyorsa (kayan,
///   eksik ya da fazla öğe), ya da
/// - iki resimde de düz bir alandaysa ve rengi 2'den fazla değişmişse (tema rengi).
double visibleDiff(Pixels a, Pixels b) {
  if (a.width != b.width || a.height != b.height) return 1;
  final w = a.width, h = a.height;
  var bad = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var flat = true;
      var change = 0, outside = 0;
      for (var c = 0; c < 4; c++) {
        final i = (y * w + x) * 4 + c;
        var minA = 255, maxA = 0, minB = 255, maxB = 0;
        for (var ny = math.max(0, y - 1); ny <= math.min(h - 1, y + 1); ny++) {
          for (
            var nx = math.max(0, x - 1);
            nx <= math.min(w - 1, x + 1);
            nx++
          ) {
            final n = (ny * w + nx) * 4 + c;
            final va = a.rgba[n], vb = b.rgba[n];
            if (va < minA) minA = va;
            if (va > maxA) maxA = va;
            if (vb < minB) minB = vb;
            if (vb > maxB) maxB = vb;
          }
        }
        final va = a.rgba[i], vb = b.rgba[i];
        if (minA != maxA || minB != maxB) flat = false;
        change = math.max(change, (va - vb).abs());
        outside = [
          outside,
          minB - va,
          va - maxB,
          minA - vb,
          vb - maxA,
        ].reduce(math.max);
      }
      if (outside > 32 || (flat && change > 2)) bad++;
    }
  }
  return bad / (w * h);
}
