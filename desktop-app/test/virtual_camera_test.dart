import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_desktop/virtual_camera_windows.dart';
import 'package:rc_ui/rc_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('rc/virtual_camera');
  final calls = <String>[];
  PlatformException? error;

  setUp(() {
    calls.clear();
    error = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (c) async {
          calls.add('${c.method}:${(c.arguments as Map?)?['trackId'] ?? ''}');
          if (c.method == 'status') {
            return {'supported': true, 'installed': false};
          }
          if (error case final e? when c.method == 'start') throw e;
          return null;
        });
  });

  test('durum', () async {
    final s = await WindowsVirtualCamera().support();
    expect((s.supported, s.installed), (true, false));
  });

  test('yalnız gösterilen iz kapatılır', () async {
    final cam = WindowsVirtualCamera();
    await cam.start('a');
    await cam.start('b');
    await cam.stop('a');
    expect(calls, ['start:a', 'start:b']);
    await cam.stop('b');
    await cam.stop('b');
    expect(calls, ['start:a', 'start:b', 'stop:']);
  });

  test('gizlilik ayarı ayrı bildirilir', () async {
    error = PlatformException(code: 'denied', message: '0x80070005');
    final cam = WindowsVirtualCamera();
    await expectLater(
      cam.start('a'),
      throwsA(
        isA<VirtualCameraException>().having((e) => e.denied, 'denied', true),
      ),
    );
    await cam.stop('a');
    expect(calls, ['start:a']);
  });
}
