import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_desktop/tray_windows.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('rc/tray');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<(String, Object?)> calls;
  late WindowsTray tray;

  setUp(() {
    calls = [];
    messenger.setMockMethodCallHandler(channel, (c) async {
      calls.add((c.method, c.arguments));
      return c.method == 'autoStart' ? true : null;
    });
    tray = WindowsTray();
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> fromNative(String method, [Object? args]) =>
      messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );

  test('çağrılar kanala gider', () async {
    await tray.setActive(true);
    await tray.notify(title: 'Sohbet', body: 'Selam', tag: 'tel-1');
    await tray.clear('tel-1');
    expect(await tray.autoStart(), isTrue);
    await tray.setAutoStart(false);
    expect(calls.map((c) => c.$1), [
      'setActive',
      'notify',
      'clear',
      'autoStart',
      'setAutoStart',
    ]);
    expect(calls[0].$2, {'on': true});
    expect(calls[1].$2, {'title': 'Sohbet', 'body': 'Selam', 'tag': 'tel-1'});
    expect(calls[2].$2, {'tag': 'tel-1'});
    expect(calls[4].$2, {'on': false});
  });

  test('tıklama ve gizlenme akışları', () async {
    final click = tray.clicks.first;
    final hidden = tray.hidden.first;
    await fromNative('clicked', 'tel-1');
    await fromNative('hidden', '');
    expect(await click, 'tel-1');
    await hidden;
  });
}
