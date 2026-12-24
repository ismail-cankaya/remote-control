import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_mobile/support_host.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('izin, bildirim ve Bitir', () async {
    const channel = MethodChannel('rc/call');
    final calls = <MethodCall>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c);
      return c.method == 'microphone' ? true : null;
    });
    final host = ChannelSupportHost();
    expect(await host.microphone(), isTrue);
    await host.start(name: 'PC', mic: true);
    final ended = host.endRequests.first;
    await binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('end')),
      (_) {},
    );
    await ended;
    await host.stop();
    expect(calls.map((c) => c.method), ['microphone', 'start', 'stop']);
    expect(calls[1].arguments, {'name': 'PC', 'mic': true});
  });
}
