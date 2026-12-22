import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('test/clipboard');
  const clipboard = ChannelLocalClipboard(channel, Duration(milliseconds: 20));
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
}
