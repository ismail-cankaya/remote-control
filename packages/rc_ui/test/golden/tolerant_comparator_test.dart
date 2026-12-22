import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'tolerant_comparator.dart';

/// Karşılaştırma gerçek bozulmaları yakalamalı: referans resmin bozulmuş kopyaları sınırı
/// aşar.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Pixels edit(Pixels p, int Function(int x, int y, int c) value) {
    final out = Uint8List(p.rgba.length);
    for (var y = 0; y < p.height; y++) {
      for (var x = 0; x < p.width; x++) {
        for (var c = 0; c < 4; c++) {
          out[(y * p.width + x) * 4 + c] = value(x, y, c);
        }
      }
    }
    return Pixels(p.width, p.height, out);
  }

  for (final name in ['phone_overview_light', 'pc_devices_dark']) {
    testWidgets('$name: kayma, renk ve eksik yazı yakalanır', (t) async {
      final p = (await t.runAsync(
        () async => Pixels.decode(
          await File('test/golden/images/$name.png').readAsBytes(),
        ),
      ))!;
      int at(int x, int y, int c) =>
          p.rgba[(y.clamp(0, p.height - 1) * p.width +
                      x.clamp(0, p.width - 1)) *
                  4 +
              c];

      expect(visibleDiff(p, p), 0);
      const max = TolerantComparator.maxVisible;
      expect(
        visibleDiff(p, edit(p, (x, y, c) => at(x, y - 2, c))),
        greaterThan(max),
        reason: '2 nokta aşağı kayma',
      );
      expect(
        visibleDiff(p, edit(p, (x, y, c) => at(x - 3, y, c))),
        greaterThan(max),
        reason: '3 nokta sağa kayma',
      );
      expect(
        visibleDiff(
          p,
          edit(
            p,
            (x, y, c) => c == 2 ? (at(x, y, c) - 6).clamp(0, 255) : at(x, y, c),
          ),
        ),
        greaterThan(max),
        reason: 'renk tonu',
      );
      expect(
        visibleDiff(
          p,
          edit(p, (x, y, c) => y < p.height ~/ 4 ? at(2, 2, c) : at(x, y, c)),
        ),
        greaterThan(max),
        reason: 'üst bölüm boş',
      );
    });
  }
}
