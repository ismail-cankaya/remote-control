import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

import 'fake_agent.dart';

const settings = {
  'width': 1280,
  'height': 720,
  'fps': 30,
  'facing': 'front',
  'resolution': '720p',
  'rotation': 0,
};

void main() {
  late FakeAgent agent;
  late RcConnection conn;
  late CameraClient camera;
  final requests = <RcRequest>[];
  Object? Function(RcRequest) reply = (_) => <String, Object?>{};

  setUp(() async {
    requests.clear();
    agent = await FakeAgent.start((r, c) {
      requests.add(r);
      return reply(r);
    });
    conn = await RcConnection.connect(
      host: '127.0.0.1',
      port: agent.port,
      pinnedFingerprint: agent.fingerprint,
    );
    camera = CameraClient(conn);
  });
  tearDown(() async {
    await conn.close();
    await agent.close();
  });

  test('start, answer, configure, stop', () async {
    reply = (_) => {'sdp': 'v=0', 'encoder': 'h264_hw', ...settings};
    final o = await camera.start();
    expect((o.sdp, o.encoder, o.settings.width), ('v=0', 'h264_hw', 1280));
    expect(o.settings.facing, CameraFacing.front);
    expect(requests.last.params, isEmpty);

    reply = (_) => {...settings, 'facing': 'back', 'resolution': '1080p'};
    final s = await camera.configure(
      facing: CameraFacing.back,
      resolution: CameraResolution.fullHd,
      rotation: 90,
    );
    expect(requests.last.params, {
      'facing': 'back',
      'resolution': '1080p',
      'rotation': 90,
    });
    expect(s.resolution, CameraResolution.fullHd);
    await camera.configure(rotation: 180);
    expect(requests.last.params, {'rotation': 180});

    reply = (_) => <String, Object?>{};
    await camera.answer('cevap');
    expect(requests.last.params, {'sdp': 'cevap'});
    await camera.stop();
    expect(requests.last.method, 'camera.stop');
  });

  test('eksik ya da bilinmeyen alan protokol hatasıdır', () async {
    reply = (_) => {'sdp': 'v=0', 'encoder': 'x'};
    await expectLater(
      camera.start(),
      throwsA(isA<RcProtocolMismatchException>()),
    );
    reply = (_) => {...settings, 'resolution': '4k'};
    await expectLater(
      camera.configure(rotation: 0),
      throwsA(isA<RcProtocolMismatchException>()),
    );
  });

  test('olaylar', () {
    expect(
      CameraEvent.tryParse('camera.stopped', {'reason': 'phone'}),
      isA<CameraStopped>().having((e) => e.reason, 'reason', 'phone'),
    );
    expect(
      CameraEvent.tryParse('camera.changed', {...settings, 'rotation': 270}),
      isA<CameraChanged>().having((e) => e.settings.rotation, 'rotation', 270),
    );
    expect(CameraEvent.tryParse('camera.changed', {'rotation': 1}), isNull);
    expect(CameraEvent.tryParse('screen.stopped', {}), isNull);
  });
}
