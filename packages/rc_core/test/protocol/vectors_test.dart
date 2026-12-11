import 'dart:convert';
import 'dart:io';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

/// Test kökü paket klasörüdür; vektörler depo kökündeki `protocol/` altında.
List<File> vectorFiles(String dir) {
  final files =
      Directory('../../protocol/vectors/$dir')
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
    expect(vectorFiles('valid'), hasLength(12));
    expect(vectorFiles('invalid'), hasLength(21));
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
      vectorFiles('valid').firstWhere((f) => nameOf(f) == 'large_id.json'),
    );
    final m = decodeMessage(jsonEncode(v['message'])) as RcResponse;
    expect(m.id, 9007199254740991);
  });

  group('kodlayıcı geçersiz mesajı reddeder', () {
    final cases = <String, RcMessage>{
      'negatif id': const RcRequest(-5, 'x'),
      'id 2^53': const RcRequest(9007199254740992, 'x'),
      'boş method': const RcRequest(1, ''),
      'JSON dışı params': RcRequest(1, 'x', {'t': DateTime(2026)}),
      'boş event': const RcEvent(''),
      'yanıt negatif id': const RcResponse(-1, null),
      'boş hata kodu': const RcErrorResponse(1, RcError('', 'x')),
      'JSON dışı result': RcResponse(1, Object()),
    };
    cases.forEach((name, m) {
      test(name, () {
        expect(() => encodeMessage(m), throwsA(isA<RcProtocolException>()));
      });
    });
  });

  test('error.data null kanonik biçimde yazılmaz', () {
    final m = decodeMessage(
      '{"id":1,"error":{"code":"internal","message":"x","data":null}}',
    );
    expect(jsonDecode(encodeMessage(m)), {
      'id': 1,
      'error': {'code': 'internal', 'message': 'x'},
    });
  });

  test('derinlik 5000 → RcProtocolException (yığın taşması değil)', () {
    final raw =
        '{"id":1,"method":"a","params":{"a":${'[' * 5000}${']' * 5000}}}';
    expect(() => decodeMessage(raw), throwsA(isA<RcProtocolException>()));
  });

  test('dize içindeki parantezler derinliğe sayılmaz', () {
    final raw = '{"id":1,"method":"a","params":{"s":"${'[{' * 100}\\"]"}}';
    expect(decodeMessage(raw), isA<RcRequest>());
  });

  test('çözülen params ve data değiştirilemez (eksik olsa da)', () {
    final withParams =
        decodeMessage('{"id":1,"method":"a","params":{"k":1}}') as RcRequest;
    final without = decodeMessage('{"id":1,"method":"a"}') as RcRequest;
    expect(() => withParams.params['x'] = 1, throwsUnsupportedError);
    expect(() => without.params['x'] = 1, throwsUnsupportedError);
  });

  test('sınır sabitleri', () {
    expect(kMaxMessageBytes, 1048576);
    expect(kMaxDepth, 64);
  });
}
