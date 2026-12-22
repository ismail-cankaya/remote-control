import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('test/clipboard');
  final clipboard = ChannelLocalClipboard(channel, Duration(milliseconds: 20));
  final calls = <MethodCall>[];

  void handle(Future<Object?>? Function(MethodCall c)? f) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            f == null
                ? null
                : (c) {
                    calls.add(c);
                    return f(c);
                  },
          );
  setUp(calls.clear);
  tearDown(() => handle(null));

  test(
    'mark: kimlik ve yaş; bizim yazdığımız ya da kanal yoksa null',
    () async {
      handle((c) async => {'id': '17', 'ageMs': 2000});
      final m = await clipboard.mark();
      expect((m!.id, m.age), ('17', const Duration(seconds: 2)));
      handle((c) async => <String, Object?>{});
      expect(await clipboard.mark(), isNull);
      handle(null);
      expect(await clipboard.mark(), isNull);
    },
  );

  test('platformun changed çağrısı changes akışına düşer', () async {
    final got = expectLater(clipboard.changes, emits(null));
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          'test/clipboard',
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('changed'),
          ),
          (_) {},
        );
    await got;
  });

  Matcher failsWith(String reason) => throwsA(
    isA<LocalClipboardException>().having((e) => e.reason, 'reason', reason),
  );

  test('okuma: metin, hassas, boş', () async {
    handle((_) async => {'text': 'a\nğ🙂', 'sensitive': false});
    final c = await clipboard.read();
    expect((c.text, c.sensitive), ('a\nğ🙂', false));
    expect(calls.single.arguments, {'allowSensitive': false});
    handle((_) async => {'sensitive': true});
    expect((await clipboard.read()).needsConsent, isTrue);
    handle((_) async => {'text': 'p', 'sensitive': true});
    expect((await clipboard.read(allowSensitive: true)).sensitive, isTrue);
    expect(calls.last.arguments, {'allowSensitive': true});
    handle((_) async => {'empty': true});
    final e = await clipboard.read();
    expect((e.text, e.needsConsent), (null, false));
  });

  test('yazma işareti taşır; sistem bildirimi', () async {
    handle((_) async => {'notified': true});
    expect(await clipboard.write('p', sensitive: true), isTrue);
    expect(calls.single.arguments, {'text': 'p', 'sensitive': true});
    // Windows `write` metinsiz sonuç döner.
    handle((_) async => {'text': '', 'sensitive': false});
    expect(await clipboard.write('p'), isFalse);
  });

  test('hatalar', () async {
    for (final code in ['busy', 'too_large', 'failed']) {
      handle((_) async => throw PlatformException(code: code));
      await expectLater(clipboard.read(), failsWith(code));
    }
    handle((_) async => throw PlatformException(code: 'bad_args'));
    await expectLater(clipboard.write('p'), failsWith('failed'));
    // Metin olmayan içerik yerel tarafta "boş"tur; biçimsiz yanıt hata sayılır.
    handle((_) async => {'text': 'a'});
    await expectLater(clipboard.read(), failsWith('failed'));
    handle((_) async => <String, Object?>{});
    await expectLater(clipboard.read(), failsWith('failed'));
    handle(null);
    await expectLater(clipboard.read(), failsWith('failed'));
    handle((_) => Completer<Object?>().future);
    await expectLater(clipboard.read(), failsWith('busy'));
  });

  test('görsel: PNG olduğu gibi, BMP çevrilerek okunur', () async {
    final png = Uint8List.fromList([1, 2, 3]);
    handle((c) async => {'png': png});
    expect((await clipboard.readImage()).data, png);
    handle((c) async => {'sensitive': true});
    expect((await clipboard.readImage()).sensitive, isTrue);
    handle((c) async => {'empty': true});
    expect((await clipboard.readImage()).data, isNull);

    // 1×1, 32 bit, dördüncü baytı 0: Windows'ta saydam değil, kırmızıdır.
    final b = ByteData(58)
      ..setUint16(0, 0x4D42, Endian.little)
      ..setUint32(2, 58, Endian.little)
      ..setUint32(10, 54, Endian.little)
      ..setUint32(14, 40, Endian.little)
      ..setInt32(18, 1, Endian.little)
      ..setInt32(22, 1, Endian.little)
      ..setUint16(26, 1, Endian.little)
      ..setUint16(28, 32, Endian.little)
      ..setUint8(56, 0xFF);
    handle((c) async => {'bmp': b.buffer.asUint8List()});
    final data = (await clipboard.readImage()).data!;
    final image = (await (await ui.instantiateImageCodec(
      data,
    )).getNextFrame()).image;
    final px = await image.toByteData();
    expect(px!.buffer.asUint8List(), [0xFF, 0, 0, 0xFF]);

    handle((c) async => {'bmp': png});
    await expectLater(
      clipboard.readImage(),
      throwsA(isA<LocalClipboardException>()),
    );
  });
}
