import 'dart:convert';
import 'dart:io';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

import 'fake_agent.dart';

List<int> unhex(String s) => [
  for (var i = 0; i < s.length; i += 2)
    int.parse(s.substring(i, i + 2), radix: 16),
];

void main() {
  test('ikili vektörler (Go ile ortak)', () {
    final v = jsonDecode(
      File('../../protocol/vectors/gamepad.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final reports = (v['reports']! as List).cast<Map<String, Object?>>();
    expect(reports, hasLength(3));
    for (final r in reports) {
      int n(String k) => r[k]! as int;
      final p = PadReport(
        buttons: n('buttons'),
        lt: n('lt'),
        rt: n('rt'),
        lx: n('lx'),
        ly: n('ly'),
        rx: n('rx'),
        ry: n('ry'),
      );
      expect(p.encode(n('seq')), unhex(r['hex']! as String));
    }
    final rumble = (v['rumble']! as List).cast<Map<String, Object?>>();
    expect(rumble, hasLength(2));
    for (final r in rumble) {
      final got = PadRumble.tryParse(unhex(r['hex']! as String));
      expect(got, PadRumble(r['large']! as int, r['small']! as int));
    }
    for (final r in (v['invalid']! as List).cast<Map<String, Object?>>()) {
      expect(PadRumble.tryParse(unhex(r['hex']! as String)), isNull);
    }
  });

  test('sıra numarası başa döner', () {
    expect(PadReport.neutral.encode(0x100000001), PadReport.neutral.encode(1));
  });

  test('durum: bilinmeyen sürücü hata sayılır, eksik alan reddedilir', () {
    final s = GamepadStatus.fromJson({
      'driver': 'yeni',
      'backend': null,
      'problem': 'exposed',
      'inUse': 1,
      'max': 4,
    });
    expect(s.driver, PadDriver.error);
    expect(s.problem, 'exposed');
    expect(
      () => GamepadStatus.fromJson({'driver': 'ready'}),
      throwsA(isA<RcProtocolMismatchException>()),
    );
    expect(
      () => GamepadOffer.fromJson({'gamepadId': '1'}),
      throwsA(isA<RcProtocolMismatchException>()),
    );
    expect(
      GamepadOffer.fromJson({'gamepadId': '1', 'sdp': 'v', 'player': 9}).player,
      isNull,
    );
  });

  test('istekler, olay ve hata nedeni', () async {
    final requests = <RcRequest>[];
    final agent = await FakeAgent.start((r, c) {
      requests.add(r);
      return switch (r.method) {
        'gamepad.start' => {'gamepadId': '3', 'player': 2, 'sdp': 'v=0'},
        'gamepad.status' => {
          'driver': 'ready',
          'backend': 'viiper',
          'problem': null,
          'inUse': 0,
          'max': 4,
        },
        _ => <String, Object?>{},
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
    final g = GamepadClient(conn);
    expect((await g.status()).driver, PadDriver.ready);
    final o = await g.start();
    expect(o.player, 2);
    await g.answer(o.id, 'cevap');
    await g.stop(o.id);
    expect(
      [for (final r in requests) r.method],
      ['gamepad.status', 'gamepad.start', 'gamepad.answer', 'gamepad.stop'],
    );
    expect(requests[2].params, {'gamepadId': '3', 'sdp': 'cevap'});
    expect(requests[3].params, {'gamepadId': '3'});
    expect(
      GamepadStopped.tryParse('gamepad.stopped', {'gamepadId': '3'})?.reason,
      'error',
    );
    expect(GamepadStopped.tryParse('screen.stopped', {}), isNull);
  });
}
