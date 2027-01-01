import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

import 'fake_agent.dart';

Map<String, Object?> vector(String name) =>
    (jsonDecode(
          File('../../protocol/vectors/valid/$name.json').readAsStringSync(),
        ) as Map<String, Object?>)['message']
        as Map<String, Object?>;

void main() {
  late FakeAgent agent;
  late RcConnection conn;
  late ScreenClient screen;
  final requests = <RcRequest>[];
  var responses = <String, Object? Function(RcRequest)>{};

  setUp(() async {
    requests.clear();
    responses = {};
    agent = await FakeAgent.start((r, c) {
      requests.add(r);
      final f = responses[r.method];
      if (f == null) return <String, Object?>{};
      return f(r);
    });
    conn = await RcConnection.connect(
      host: '127.0.0.1',
      port: agent.port,
      pinnedFingerprint: agent.fingerprint,
    );
    screen = ScreenClient(conn);
  });
  tearDown(() async {
    await conn.close();
    await agent.close();
  });

  test('monitors: vektör yanıtı, negatif koordinat', () async {
    responses['screen.monitors'] = (_) =>
        vector('screen_monitors_result')['result'];
    final m = await screen.monitors();
    expect(m, hasLength(2));
    expect(m[0].primary, isTrue);
    expect(m[0].width, 2560);
    expect(m[1].x, -1920);
    expect(m[1].name, r'\\.\DISPLAY2');
    expect(requests.single.params, isEmpty);
  });

  test('start: parametreler vektörle aynı, teklif ayrışır', () async {
    responses['screen.start'] = (_) => vector('screen_start_result')['result'];
    final o = await screen.start(monitor: 0, quality: ScreenQuality.medium);
    expect(requests.single.params, vector('screen_start_request')['params']);
    expect(o.sdp, contains('H264/90000'));
    expect(o.encoder, 'h264_nvenc');
    expect((o.width, o.height, o.fps), (2560, 1440, 30));
  });

  test('answer, configure, stop parametreleri', () async {
    await screen.answer('v=0');
    expect(requests.last.params, {'sdp': 'v=0'});
    responses['screen.configure'] = (_) => {
      'encoder': 'h264_qsv',
      'width': 1920,
      'height': 1080,
    };
    final c = await screen.configure(quality: ScreenQuality.high);
    expect(requests.last.params, {'quality': 'high'});
    expect(c.encoder, 'h264_qsv');
    await screen.configure(monitor: 1);
    expect(requests.last.params, {'monitor': 1});
    await screen.cursor(true);
    expect(requests.last.method, 'screen.cursor');
    expect(requests.last.params, {'active': true});
    await screen.stop();
    expect(requests.last.method, 'screen.stop');
    expect(requests.last.params, isEmpty);
  });

  test('elevate: parola vektörle aynı; prompt parolasız', () async {
    await screen.elevate(password: 'örnek-parola');
    expect(requests.last.params, vector('screen_elevate_request')['params']);
    await screen.elevate();
    expect(requests.last.params, isEmpty);
  });

  test('sendSas: istek adı ve izinsiz hata nedeni', () async {
    await screen.sendSas();
    expect(requests.last.method, 'screen.sendSas');
    expect(requests.last.params, isEmpty);
    responses['screen.sendSas'] = (_) => throw FakeError(
      'permission_denied',
      'izin yok',
      {'reason': 'sas_not_allowed'},
    );
    await expectLater(
      screen.sendSas(),
      throwsA(
        isA<RcRemoteException>().having(
          (e) => e.reason,
          'reason',
          'sas_not_allowed',
        ),
      ),
    );
  });

  test('elevate: bad_password kalan deneme, locked_out retryAfter', () async {
    var n = 0;
    responses['screen.elevate'] = (_) {
      n++;
      if (n == 1) {
        throw FakeError('permission_denied', 'Parola yanlış', {
          'reason': 'bad_password',
          'remainingAttempts': 3,
        });
      }
      throw FakeError('unavailable', 'kilitli', {
        'reason': 'locked_out',
        'retryAfter': 280,
      });
    };
    await expectLater(
      screen.elevate(password: 'x'),
      throwsA(
        isA<RcRemoteException>()
            .having((e) => e.reason, 'reason', 'bad_password')
            .having((e) => e.remainingAttempts, 'remaining', 3),
      ),
    );
    await expectLater(
      screen.elevate(password: 'x'),
      throwsA(
        isA<RcRemoteException>()
            .having((e) => e.reason, 'reason', 'locked_out')
            .having((e) => e.retryAfter, 'retryAfter', 280),
      ),
    );
  });

  test('olaylar: vektörler ve bilinmeyen değerler', () async {
    final got = <ScreenEvent>[];
    final sub = screen.events.listen(got.add);
    final c = agent.conns.single;
    for (final name in [
      'screen_stopped_event',
      'screen_desktop_changed_event',
      'screen_elevation_required_event',
    ]) {
      final v = vector(name);
      c.event(v['event']! as String, v['data']! as Map<String, Object?>);
    }
    c.event('screen.elevated', {});
    c.event('screen.elevationRequired', {
      'reason': 'gelecek',
      'method': 'gelecek',
    });
    c.event('device.capabilitiesChanged', {}); // ekran olayı değil
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await sub.cancel();
    final stop = vector('screen_stopped_event')['data']! as Map;
    expect(got, hasLength(5));
    expect((got[0] as ScreenStopped).reason, stop['reason']);
    expect((got[1] as ScreenDesktopChanged).secure, isTrue);
    final er = got[2] as ScreenElevationRequired;
    expect(er.reason, ElevationReason.secureDesktop);
    expect(er.method, ElevationMethod.password);
    expect(got[3], isA<ScreenElevated>());
    final unk = got[4] as ScreenElevationRequired;
    expect(unk.reason, ElevationReason.other);
    expect(unk.method, ElevationMethod.password);
  });

  test('imleç olayı; eksik alan yok sayılır', () {
    final e = ScreenEvent.tryParse('screen.cursor', {
      'monitor': 1,
      'x': 0.5,
      'y': 1,
    });
    expect(e, isA<ScreenCursor>());
    e as ScreenCursor;
    expect((e.monitor, e.x, e.y), (1, 0.5, 1.0));
    expect(ScreenEvent.tryParse('screen.cursor', {'x': 0.5}), isNull);
  });

  test('ScreenQuality ve ElevationMethod adları', () {
    expect(ScreenQuality.values.map((q) => q.name), ['low', 'medium', 'high']);
    expect(ElevationMethod.parse('prompt'), ElevationMethod.prompt);
    expect(ElevationMethod.parse('bilinmeyen'), ElevationMethod.password);
  });

  test('start: hideIndicator yalnız istenince gönderilir', () async {
    responses['screen.start'] = (_) => vector('screen_start_result')['result'];
    await screen.start(hideIndicator: true);
    expect(requests.last.params, {
      'monitor': 0,
      'quality': 'medium',
      'hideIndicator': true,
    });
    await screen.start();
    expect(requests.last.params, {'monitor': 0, 'quality': 'medium'});
  });

  test('admin_session onay nedeni', () async {
    final got = <ScreenEvent>[];
    final sub = screen.events.listen(got.add);
    agent.conns.single.event('screen.elevationRequired', {
      'reason': 'admin_session',
      'method': 'prompt',
    });
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await sub.cancel();
    final er = got.single as ScreenElevationRequired;
    expect(er.reason, ElevationReason.adminSession);
    expect(er.method, ElevationMethod.prompt);
  });

  test(
    'Android olayları: onay bekleniyor, döndürme; 75 sn başlatma sınırı',
    () async {
      final got = <ScreenEvent>[];
      final sub = screen.events.listen(got.add);
      final c = agent.conns.single;
      for (final name in [
        'screen_consent_pending_event',
        'screen_resized_event',
      ]) {
        final v = vector(name);
        c.event(v['event']! as String, v['data']! as Map<String, Object?>);
      }
      c.event('screen.consentPending', {});
      c.event('screen.resized', {'width': 'x'}); // bozuk: yok sayılır
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await sub.cancel();
      expect(got, hasLength(3));
      expect((got[0] as ScreenConsentPending).auto, isTrue);
      final r = got[1] as ScreenResized;
      expect([r.width, r.height], [1920, 864]);
      expect((got[2] as ScreenConsentPending).auto, isFalse);
      expect(ScreenClient.startTimeout, const Duration(seconds: 75));
    },
  );
}
