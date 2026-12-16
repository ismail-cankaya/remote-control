import 'dart:io';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

void main() {
  // README §3'teki hata kodu tablosu ile RcErrorCode.all birebir aynı olmalı.
  test('error codes match protocol README', () {
    final s = File('../../protocol/README.md').readAsStringSync();
    final start = s.indexOf('## 3. Hata Kodları');
    final end = s.indexOf('## 4.');
    expect(start, greaterThanOrEqualTo(0));
    final want =
        RegExp(
            r'^\| `([a-z_]+)` \|',
            multiLine: true,
          ).allMatches(s.substring(start, end)).map((m) => m.group(1)!).toList()
          ..sort();
    final got = [...RcErrorCode.all]..sort();
    expect(got, want);
    expect(RcErrorCode.notFound, 'not_found');
    expect(RcErrorCode.conflict, 'conflict');
  });
}
