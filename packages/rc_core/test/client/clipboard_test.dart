import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

import 'fake_agent.dart';

void main() {
  test('clipboard_get_result vektörü', () {
    final m = jsonDecode(
      File('../../protocol/vectors/valid/clipboard_get_result.json')
          .readAsStringSync(),
    );
    final c = ClipboardContent.fromJson((m as Map)['message']['result']);
    expect(c.text, contains('ığüşöç 🙂'));
    expect(c.sensitive, isFalse);
  });

  test('boş, hassas ve geçersiz yanıt', () {
    final empty = ClipboardContent.fromJson({'empty': true});
    expect(empty.text, isNull);
    expect(empty.needsConsent, isFalse);
    expect(ClipboardContent.fromJson({'sensitive': true}).needsConsent, isTrue);
    final s = ClipboardContent.fromJson({'text': 'gizli', 'sensitive': true});
    expect(s.needsConsent, isFalse);
    expect(s.sensitive, isTrue);
    for (final bad in [
      <String, Object?>{},
      {'text': 3},
      {'text': ''},
      {'text': 'a'},
      {'text': 'a', 'sensitive': 'evet'},
      {'sensitive': 'evet'},
      7,
    ]) {
      expect(
        () => ClipboardContent.fromJson(bad),
        throwsA(isA<RcProtocolMismatchException>()),
      );
    }
  });

  test('clipboard.watch yanıtı', () {
    final m = ClipboardMark.fromJson({'id': 'x', 'ageMs': 1500});
    expect(m!.id, 'x');
    expect(m.age, const Duration(milliseconds: 1500));
    expect(ClipboardMark.fromJson(<String, Object?>{}), isNull);
    for (final bad in [
      {'id': 'x'},
      {'id': 3, 'ageMs': 1},
      7,
    ]) {
      expect(
        () => ClipboardMark.fromJson(bad),
        throwsA(isA<RcProtocolMismatchException>()),
      );
    }
  });

  test('metin toString çıktısında yok', () {
    expect(
      const ClipboardContent(text: 'parola123').toString(),
      isNot(contains('parola123')),
    );
  });

  test('satır sonu ve sınır', () {
    expect(normalizeClipboardText('a\r\nb\rc\u0000\n'), 'a\nb\nc\n');
    expect(clipboardTextFits('a' * kMaxClipboardBytes), isTrue);
    expect(clipboardTextFits('${'a' * kMaxClipboardBytes}b'), isFalse);
    expect(clipboardTextFits('ş' * (kMaxClipboardBytes ~/ 2 + 1)), isFalse);
    // En kötü durumda bile (her karakter kaçışlı) tek mesaja sığar.
    expect(
      jsonEncode('\u0001' * kMaxClipboardBytes).length,
      lessThan((1 << 20) - 4096),
    );
  });

  test('metotlar; sınırı aşan ve boş metin gönderilmez', () async {
    final requests = <(String, Object?)>[];
    final agent = await FakeAgent.start((r, c) {
      requests.add((r.method, r.params));
      return r.method == 'clipboard.get'
          ? {'text': 'x', 'sensitive': false}
          : <String, Object?>{};
    });
    final conn = await RcConnection.connect(
      host: '127.0.0.1',
      port: agent.port,
      pinnedFingerprint: agent.fingerprint,
    );
    addTearDown(() async {
      await conn.close();
      await agent.close();
    });
    final pc = PcControl(conn);
    expect((await pc.clipboard()).text, 'x');
    await pc.clipboard(allowSensitive: true);
    await pc.setClipboard('a\r\nb 🙂');
    await pc.setClipboard('p', sensitive: true);
    await expectLater(pc.setClipboard('\u0000'), throwsArgumentError);
    await expectLater(
      pc.setClipboard('gizli${'a' * kMaxClipboardBytes}'),
      throwsA(
        isA<ArgumentError>().having(
          (e) => '$e',
          'ileti',
          isNot(contains('gizli')),
        ),
      ),
    );
    expect(requests.map((r) => r.$1), [
      'clipboard.get',
      'clipboard.get',
      'clipboard.set',
      'clipboard.set',
    ]);
    expect(requests[1].$2, {'allowSensitive': true});
    expect(requests[2].$2, {'text': 'a\nb 🙂'});
    expect(requests[3].$2, {'text': 'p', 'sensitive': true});
  });

  test('görsel parça parça gelir ve gider', () async {
    final image = Uint8List.fromList(
      List.generate(PcControl.imageChunk * 2 + 7, (i) => i % 251),
    );
    final got = BytesBuilder();
    final agent = await FakeAgent.start((r, c) {
      final p = r.params;
      if (r.method == 'clipboard.setImage') {
        expect((p['offset'], p['size']), (got.length, image.length));
        got.add(base64.decode(p['data']! as String));
        return <String, Object?>{};
      }
      final at = p['offset']! as int;
      expect(p['id'], at == 0 ? null : 9);
      final end = (at + PcControl.imageChunk).clamp(0, image.length);
      return {
        'id': 9,
        'size': image.length,
        'data': base64.encode(image.sublist(at, end)),
      };
    });
    final conn = await RcConnection.connect(
      host: '127.0.0.1',
      port: agent.port,
      pinnedFingerprint: agent.fingerprint,
    );
    addTearDown(() async {
      await conn.close();
      await agent.close();
    });
    final pc = PcControl(conn);
    expect((await pc.clipboardImage()).data, image);
    await pc.setClipboardImage(image);
    expect(got.takeBytes(), image);
    await expectLater(pc.setClipboardImage(Uint8List(0)), throwsArgumentError);
    expect(
      ClipboardMark.fromJson({'id': 'x', 'ageMs': 1, 'kind': 'image'})!.image,
      isTrue,
    );
  });
}
