import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_mobile/support_host.dart';
import 'package:rc_ui/rc_ui.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('izin, bildirim ve Bitir', () async {
    const channel = MethodChannel('rc/call');
    final calls = <MethodCall>[];
    var permit = 'granted';
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c);
      return c.method == 'permit' ? permit : null;
    });
    final host = ChannelSupportHost();
    for (final (wire, want) in [
      ('mic', SupportPermit.micDenied),
      ('camera', SupportPermit.cameraDenied),
      ('cameraBusy', SupportPermit.cameraBusy),
      ('granted', SupportPermit.granted),
    ]) {
      permit = wire;
      expect(await host.permit(mic: true, camera: true), want);
    }
    calls.clear();
    await host.start(name: 'PC', mic: true, camera: false, video: true);
    final ended = host.endRequests.first;
    await binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('end')),
      (_) {},
    );
    await ended;
    await host.stop();
    expect(calls.map((c) => c.method), ['start', 'stop']);
    expect(calls[0].arguments, {
      'name': 'PC',
      'mic': true,
      'camera': false,
      'video': true,
    });
  });
}
