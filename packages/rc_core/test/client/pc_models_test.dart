import 'dart:convert';
import 'dart:io';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

/// Ortak vektörün `message.result`'ı (test çalışma dizini paket kökü).
Object? vectorResult(String name) =>
    ((jsonDecode(
          File('../../protocol/vectors/valid/$name.json').readAsStringSync(),
        ) as Map)['message']
        as Map)['result'];

void main() {
  test('system_info_android_result', () {
    final s = SystemInfo.fromJson(vectorResult('system_info_android_result'));
    expect(s.cpu.percent, isNull);
    expect(s.cpu.cores, 9);
    expect(s.model, 'Google Pixel 8');
    expect(s.battery!.percent, 76);
    expect(s.battery!.temperatureC, 31.5);
    expect(s.battery!.health, 'good');
    expect(s.disks.single.mount, '/storage/emulated/0');
    expect(s.activeWindow, isNull);
  });

  test(
    'windows system_info: percent number, model null, no battery extras',
    () {
      final s = SystemInfo.fromJson(vectorResult('system_info_result'));
      expect(s.cpu.percent, isA<double>());
      expect(s.model, isNull);
    },
  );

  test('cpu percent null parses', () {
    final j = jsonDecode(
      jsonEncode(vectorResult('system_info_android_result')),
    ) as Map;
    (j['cpu'] as Map)['percent'] = null;
    (j['battery'] as Map)
      ..remove('temperatureC')
      ..remove('health');
    final s = SystemInfo.fromJson(j);
    expect(s.cpu.percent, isNull);
    expect(s.battery!.temperatureC, isNull);
    expect(s.battery!.health, isNull);
  });

  test('audio_streams_result', () {
    final l = StreamVolume.listFromJson(vectorResult('audio_streams_result'));
    expect(l.map((s) => (s.stream, s.volume)), [
      (AudioStream.media, 60),
      (AudioStream.ring, 80),
      (AudioStream.notification, 80),
      (AudioStream.alarm, 100),
      (AudioStream.call, 40),
    ]);
  });

  test('unknown stream → unsupported skipped', () {
    final l = StreamVolume.listFromJson({
      'streams': [
        {'stream': 'media', 'volume': 10},
        {'stream': 'gelecekte_eklenen', 'volume': 50},
      ],
    });
    expect(l.single.stream, AudioStream.media);
  });

  test('ringer_mode_result', () {
    expect(
      RingerMode.fromJson(vectorResult('ringer_mode_result')),
      RingerMode.vibrate,
    );
    expect(
      () => RingerMode.fromJson({'mode': 'loud'}),
      throwsA(isA<RcProtocolMismatchException>()),
    );
  });

  test('capabilities_android_result', () {
    final c = Capabilities.fromJson(
      vectorResult('capabilities_android_result'),
    );
    expect(c.of(Cap.powerLock), CapabilityState.noPermission);
    expect(c.of(Cap.androidGlobalAction), CapabilityState.noPermission);
    expect(c.of(Cap.audioStreams), CapabilityState.available);
    expect(c.of(Cap.fsRecycle), CapabilityState.unsupported);
    final p = c.permissions!;
    expect(p.accessibility, isFalse);
    expect(p.allFiles, isTrue);
    expect(p.notificationPolicy, isFalse);
    expect(p.batteryOptimization, isTrue);
    expect(p.notifications, isTrue);
  });

  test('windows capabilities have no permissions', () {
    final c = Capabilities.fromJson(vectorResult('capabilities_result'));
    expect(c.permissions, isNull);
  });

  test('screen capabilities parse', () {
    final c = Capabilities.fromJson({
      'capabilities': {
        'screen.view': 'available',
        'screen.control': 'unsupported',
      },
      'session': {'active': false, 'user': null},
    });
    expect(Cap.screenView, 'screen.view');
    expect(Cap.screenControl, 'screen.control');
    expect(c.of(Cap.screenView), CapabilityState.available);
    expect(c.of(Cap.screenControl), CapabilityState.unsupported);
  });

  test('pictures root kind', () {
    expect(FsRootKind.parse('pictures'), FsRootKind.pictures);
  });

  test('remote error reason', () {
    expect(
      const RcRemoteException('permission_denied', 'x', {
        'reason': 'notification_policy',
      }).reason,
      'notification_policy',
    );
    expect(
      const RcRemoteException('unavailable', 'x', {
        'reason': 'no_recycle',
      }).reason,
      'no_recycle',
    );
    expect(const RcRemoteException('internal', 'x').reason, isNull);
  });
}
