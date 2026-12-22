import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const methods = MethodChannel('rc/gamepad');
  const events = EventChannel('rc/gamepad/motion');

  test('kanal çağrıları ve hareket akışı', () async {
    final calls = <String>[];
    m.setMockMethodCallHandler(methods, (c) async {
      calls.add('${c.method}:${c.arguments}');
      return c.method == 'hasMotion' ? true : null;
    });
    Object? listened;
    m.setMockStreamHandler(
      events,
      MockStreamHandler.inline(
        onListen: (args, sink) {
          listened = args;
          sink
            ..success('bozuk')
            ..success([1, 0.5, 0.0, 0.0, 0])
            ..endOfStream();
        },
      ),
    );
    addTearDown(() {
      m.setMockMethodCallHandler(methods, null);
      m.setMockStreamHandler(events, null);
    });
    const d = ChannelPadDevice();
    expect(await d.hasMotion(gyro: true), isTrue);
    await d.vibrate(const PadRumble(9, 4));
    await d.keepScreenOn(true);
    expect(calls, [
      'hasMotion:{gyro: true}',
      'vibrate:{large: 9, small: 4}',
      'keepScreenOn:{on: true}',
    ]);
    final got = await d.motion(gyro: true).toList();
    expect(got.single, isA<GyroSample>().having((s) => s.x, 'x', 0.5));
    expect(listened, {'gyro': true});
  });

  test('kanal yoksa (PC) hata çıkmaz', () async {
    const d = ChannelPadDevice();
    expect(await d.hasMotion(gyro: false), isFalse);
    await d.vibrate(PadRumble.off);
  });
}
