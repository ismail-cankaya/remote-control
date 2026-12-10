import 'dart:convert';
import 'dart:io';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

/// Test kökü paket klasörüdür; vektörler depo kökündeki `protocol/` altında.
List<File> vectorFiles(String dir) {
  final files = Directory('../../protocol/vectors/$dir')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.json'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  return files;
}

String nameOf(File f) => f.uri.pathSegments.last;

Map<String, Object?> readVector(File f) =>
    jsonDecode(f.readAsStringSync()) as Map<String, Object?>;

String kindOf(RcMessage m) => switch (m) {
      RcRequest() => 'request',
      RcResponse() => 'response',
      RcErrorResponse() => 'error',
      RcEvent() => 'event',
    };

void main() {
  test('protokol sürümü 1', () {
    expect(kProtocolVersion, 1);
  });

  test('valid ve invalid klasörleri beklenen sayıda vektör içerir', () {
    expect(vectorFiles('valid'), hasLength(9));
    expect(vectorFiles('invalid'), hasLength(13));
  });

  group('valid vectors', () {
    for (final f in vectorFiles('valid')) {
      test(nameOf(f), () {
        final v = readVector(f);
        final m = decodeMessage(jsonEncode(v['message']));
        expect(kindOf(m), v['kind']);
        expect(jsonDecode(encodeMessage(m)), v['canonical'] ?? v['message']);
        expect(decodeMessage(encodeMessage(m)), m);
      });
    }
  });

  group('invalid vectors', () {
    for (final f in vectorFiles('invalid')) {
      test(nameOf(f), () {
        final v = readVector(f);
        expect(
          () => decodeMessage(v['raw'] as String),
          throwsA(isA<RcProtocolException>()),
        );
      });
    }
  });

  test('large_id 2^53-1 kayıpsız çözülür', () {
    final v = readVector(
        vectorFiles('valid').firstWhere((f) => nameOf(f) == 'large_id.json'));
    final m = decodeMessage(jsonEncode(v['message'])) as RcResponse;
    expect(m.id, 9007199254740991);
  });
}
