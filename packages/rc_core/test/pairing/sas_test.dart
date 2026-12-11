import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

Uint8List hex(String s) => Uint8List.fromList([
  for (var i = 0; i < s.length; i += 2)
    int.parse(s.substring(i, i + 2), radix: 16),
]);

String toHex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  final vectors = Directory('../../protocol/vectors/sas')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.json'))
      .map((f) => jsonDecode(f.readAsStringSync()) as Map<String, Object?>)
      .toList();

  test('3 SAS vektörü var', () => expect(vectors, hasLength(3)));

  for (final v in vectors) {
    test('${v['description']}', () {
      final na = hex(v['na'] as String);
      expect(toHex(computeCommitment(na)), v['commitment']);
      expect(
        computeSas(
          na: na,
          nc: hex(v['nc'] as String),
          fingerprint: hex(v['fingerprint'] as String),
          clientId: v['clientId'] as String,
        ),
        v['sas'],
      );
    });
  }
}
