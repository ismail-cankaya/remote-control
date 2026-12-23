import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

import 'fake_agent.dart';

const capsJson = {
  'capabilities': {
    'power.shutdown': 'available',
    'power.hibernate': 'unsupported',
    'power.lock': 'no_session',
    'audio.volume': 'gelecekte_eklenen',
  },
  'session': {'active': false, 'user': null},
};

const sysJson = {
  'hostname': 'MASAUSTU',
  'osVersion': 'Windows 11 Pro (26200)',
  'uptimeSeconds': 5400,
  'cpu': {'model': 'AMD Ryzen 7', 'cores': 16, 'percent': 12.5},
  'memory': {'totalBytes': 34359738368, 'usedBytes': 12884901888},
  'disks': [
    {'mount': 'C:', 'label': 'Sistem', 'totalBytes': 1000, 'freeBytes': 400},
  ],
  'network': [
    {
      'name': 'Wi-Fi',
      'ipv4': ['192.168.1.20'],
      'rxBytesPerSec': 1200,
      'txBytesPerSec': 0,
    },
  ],
  'battery': null,
  'activeWindow': null,
};

void main() {
  late FakeAgent agent;
  late PcControl pc;
  late RcConnection conn;
  final requests = <RcRequest>[];
  var responses = <String, Object? Function(RcRequest)>{};

  setUp(() async {
    requests.clear();
    responses = {};
    agent = await FakeAgent.start((r, c) {
      requests.add(r);
      if (r.method == 'emit') {
        c.event('device.capabilitiesChanged', {
          'capabilities': {'power.lock': 'available'},
          'session': {'active': true, 'user': 'İsmail'},
        });
        return {};
      }
      final f = responses[r.method];
      if (f == null) return <String, Object?>{};
      return f(r);
    });
    conn = await RcConnection.connect(
      host: '127.0.0.1',
      port: agent.port,
      pinnedFingerprint: agent.fingerprint,
    );
    pc = PcControl(conn);
  });
  tearDown(() async {
    await conn.close();
    await agent.close();
  });

  test('capabilities: bilinmeyen durum ve eksik ad unsupported', () async {
    responses['device.capabilities'] = (_) => capsJson;
    final c = await pc.capabilities();
    expect(c.of(Cap.powerShutdown), CapabilityState.available);
    expect(c.of(Cap.powerHibernate), CapabilityState.unsupported);
    expect(c.of(Cap.powerLock), CapabilityState.noSession);
    expect(c.of(Cap.audioVolume), CapabilityState.unsupported);
    expect(c.of(Cap.processKill), CapabilityState.unsupported);
    expect(c.sessionActive, isFalse);
    expect(c.user, isNull);
  });

  test('no_permission durumu ve Android yetenek adları', () {
    expect(
      CapabilityState.parse('no_permission'),
      CapabilityState.noPermission,
    );
    expect(Cap.androidGlobalAction, 'android.globalAction');
    expect(Cap.audioStreams, 'audio.streams');
    expect(Cap.audioRinger, 'audio.ringer');
  });

  test('capabilityChanges olay akışı', () async {
    final next = pc.capabilityChanges.first;
    await conn.request('emit');
    final c = await next.timeout(const Duration(seconds: 2));
    expect(c.of(Cap.powerLock), CapabilityState.available);
    expect(c.sessionActive, isTrue);
    expect(c.user, 'İsmail');
  });

  test('shutdown ve restart parametreleri, scheduledAt', () async {
    responses['power.shutdown'] = (_) => {
      'scheduledAt': '2026-12-11T10:05:30Z',
    };
    responses['power.restart'] = (_) => {'scheduledAt': '2026-12-11T10:00:00Z'};
    final at = await pc.shutdown(delaySeconds: 30);
    expect(at, DateTime.utc(2026, 12, 11, 10, 5, 30));
    expect(requests.last.params, {'delaySeconds': 30, 'force': false});
    await pc.restart(force: true);
    expect(requests.last.method, 'power.restart');
    expect(requests.last.params, {'delaySeconds': 0, 'force': true});
    expect(() => pc.shutdown(delaySeconds: 601), throwsArgumentError);
    expect(() => pc.restart(delaySeconds: -1), throwsArgumentError);
  });

  test('cancelPower ve powerState', () async {
    responses['power.cancel'] = (_) => {'cancelled': true};
    expect(await pc.cancelPower(), isTrue);
    responses['power.state'] = (_) => {'pending': null};
    expect(await pc.powerState(), isNull);
    responses['power.state'] = (_) => {
      'pending': {'action': 'restart', 'at': '2026-12-11T10:05:30Z'},
    };
    final p = await pc.powerState();
    expect(p!.action, PowerAction.restart);
    expect(p.at, DateTime.utc(2026, 12, 11, 10, 5, 30));
  });

  test('uyku, hazırda beklet, oturumu kapat, kilitle', () async {
    await pc.sleep();
    await pc.hibernate();
    await pc.logoff(force: true);
    await pc.lock();
    expect(requests.map((r) => r.method), [
      'power.sleep',
      'power.hibernate',
      'power.logoff',
      'power.lock',
    ]);
    expect(requests[2].params, {'force': true});
  });

  test('systemInfo ayrıştırma', () async {
    responses['system.info'] = (_) => sysJson;
    final s = await pc.systemInfo();
    expect(s.hostname, 'MASAUSTU');
    expect(s.uptime, const Duration(seconds: 5400));
    expect(s.cpu.cores, 16);
    expect(s.cpu.percent, 12.5);
    expect(s.memory.totalBytes, 34359738368);
    expect(s.disks.single.label, 'Sistem');
    expect(s.disks.single.freeBytes, 400);
    expect(s.network.single.ipv4, ['192.168.1.20']);
    expect(s.network.single.txBytesPerSec, 0);
    expect(s.battery, isNull);
    expect(s.activeWindow, isNull);

    responses['system.info'] = (_) => {
      ...sysJson,
      'cpu': {'model': '', 'cores': 4, 'percent': 0},
      'battery': {'percent': 80, 'charging': true},
      'activeWindow': 'Belge1 - Word',
    };
    final s2 = await pc.systemInfo();
    expect(s2.cpu.percent, 0.0);
    expect(s2.battery!.percent, 80);
    expect(s2.battery!.charging, isTrue);
    expect(s2.activeWindow, 'Belge1 - Word');
  });

  test('processes ve killProcess', () async {
    responses['process.list'] = (_) => {
      'processes': [
        {
          'pid': 4242,
          'name': 'notepad.exe',
          'cpuPercent': 0.4,
          'memoryBytes': 15728640,
          'sessionId': 1,
        },
      ],
    };
    final list = await pc.processes();
    expect(list.single.pid, 4242);
    expect(list.single.name, 'notepad.exe');
    expect(list.single.cpuPercent, 0.4);
    await pc.killProcess(4242);
    expect(requests.last.method, 'process.kill');
    expect(requests.last.params, {'pid': 4242});
    // Listede görülen ad gönderilir: PID başka işleme geçtiyse ajan reddeder.
    await pc.killProcess(4242, name: 'notepad.exe');
    expect(requests.last.params, {'pid': 4242, 'name': 'notepad.exe'});
  });

  test('ses ve medya tuşları', () async {
    responses['audio.get'] = (_) => {'volume': 35, 'muted': false};
    responses['audio.set'] = (r) => {
      'volume': r.params['volume'],
      'muted': false,
    };
    responses['audio.mute'] = (r) => {'volume': 35, 'muted': r.params['muted']};
    expect((await pc.audio()).volume, 35);
    expect((await pc.setVolume(60)).volume, 60);
    expect((await pc.setMuted(true)).muted, isTrue);
    await pc.sendKeys(['ControlLeft', 'KeyC']);
    expect(requests.last.params, {
      'keys': ['ControlLeft', 'KeyC'],
    });
    await pc.mediaKey(MediaKey.playPause);
    expect(requests.last.params, {'key': 'playPause'});
    await pc.mediaKey(MediaKey.previous);
    expect(requests.last.params, {'key': 'previous'});
    expect(() => pc.setVolume(101), throwsArgumentError);
  });

  test('çalan medya', () async {
    responses['media.get'] = (_) => {'active': false, 'positionMs': 0};
    expect((await pc.nowPlaying()).active, isFalse);
    responses['media.get'] = (_) => {
      'active': true,
      'title': 'Şarkı',
      'status': 'yeni',
      'positionMs': 1500,
      'durationMs': 9000,
      'controls': {'seek': true},
      'art': 'k1',
    };
    final m = await pc.nowPlaying();
    expect((m.title, m.artist, m.art), ('Şarkı', '', 'k1'));
    expect(m.status, MediaStatus.stopped); // tanınmayan durum
    expect(m.position, const Duration(milliseconds: 1500));
    expect((m.controls.seek, m.controls.next), (true, false));
    responses['media.control'] = (_) => <String, Object?>{};
    await pc.controlMedia(MediaAction.next);
    expect(requests.last.params, {'action': 'next'});
    await pc.controlMedia(
      MediaAction.seek,
      position: const Duration(seconds: 3),
    );
    expect(requests.last.params, {'action': 'seek', 'positionMs': 3000});
    responses['media.art'] = (_) => {'id': 'k1', 'data': 'AQI='};
    expect(await pc.mediaArt('k1'), [1, 2]);
    responses['media.art'] = (_) => {'id': 'k1', 'data': '?'};
    await expectLater(
      pc.mediaArt('k1'),
      throwsA(isA<RcProtocolMismatchException>()),
    );
  });

  test('yanlış tipli yanıt RcProtocolMismatchException', () async {
    responses['device.capabilities'] = (_) => {'capabilities': 'evet'};
    await expectLater(
      pc.capabilities(),
      throwsA(isA<RcProtocolMismatchException>()),
    );
    responses['system.info'] = (_) => {...sysJson, 'cpu': null};
    await expectLater(
      pc.systemInfo(),
      throwsA(isA<RcProtocolMismatchException>()),
    );
    responses['audio.get'] = (_) => {'volume': '35', 'muted': false};
    await expectLater(pc.audio(), throwsA(isA<RcProtocolMismatchException>()));
    responses['power.shutdown'] = (_) => {'scheduledAt': 'yarın'};
    await expectLater(
      pc.shutdown(),
      throwsA(isA<RcProtocolMismatchException>()),
    );
  });

  test('ajan hatası RcRemoteException olarak gelir', () async {
    await agent.close();
    agent = await FakeAgent.start(
      (r, c) =>
          throw FakeError('permission_denied', 'Bu işlem sonlandırılamaz'),
    );
    await conn.close();
    conn = await RcConnection.connect(
      host: '127.0.0.1',
      port: agent.port,
      pinnedFingerprint: agent.fingerprint,
    );
    pc = PcControl(conn);
    await expectLater(
      pc.killProcess(4),
      throwsA(
        isA<RcRemoteException>().having(
          (e) => e.code,
          'code',
          'permission_denied',
        ),
      ),
    );
  });

  test('globalAction sends protocol string', () async {
    await pc.globalAction(GlobalAction.quickSettings);
    await pc.globalAction(GlobalAction.lockScreen);
    expect(requests.map((r) => (r.method, r.params['action'])), [
      ('android.globalAction', 'quickSettings'),
      ('android.globalAction', 'lockScreen'),
    ]);
  });

  test('audio streams and ringer', () async {
    responses['audio.streams'] = (_) => {
      'streams': [
        {'stream': 'media', 'volume': 60},
        {'stream': 'ring', 'volume': 80},
      ],
    };
    responses['audio.setStream'] = (r) => {
      'stream': r.params['stream'],
      'volume': 27,
    };
    responses['audio.ringerMode'] = (_) => {'mode': 'normal'};
    responses['audio.setRingerMode'] = (r) => {'mode': r.params['mode']};
    expect((await pc.audioStreams()).length, 2);
    final after = await pc.setStream(AudioStream.ring, 25);
    expect(requests.firstWhere((r) => r.method == 'audio.setStream').params, {
      'stream': 'ring',
      'volume': 25,
    });
    // setStream sonrası güncel liste: değişen akış gerçek değerle
    expect(after.firstWhere((s) => s.stream == AudioStream.ring).volume, 27);
    expect(await pc.ringerMode(), RingerMode.normal);
    expect(await pc.setRingerMode(RingerMode.silent), RingerMode.silent);
    expect(requests.last.params, {'mode': 'silent'});
    expect(() => pc.setStream(AudioStream.media, 101), throwsArgumentError);
  });
}
