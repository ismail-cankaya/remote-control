import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_mobile/agent_channel_gateway.dart';
import 'package:rc_ui/rc_ui.dart' show GuardSetupResult;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const methods = MethodChannel('test/agent');
  final calls = <MethodCall>[];
  late StreamController<Object?> events;
  late AgentChannel ch;

  void handle(Future<Object?> Function(MethodCall) f) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(methods, (c) {
            calls.add(c);
            return f(c);
          });

  setUp(() {
    calls.clear();
    events = StreamController<Object?>.broadcast();
    ch = AgentChannel(methods: methods, events: events.stream);
  });
  tearDown(() => events.close());

  test('startPairing parses offer from channel', () async {
    handle(
      (c) async => jsonEncode({
        'code': '042684',
        'qrUri': 'rcontrol://pair?v=1',
        'expiresAt': '2026-12-17T10:05:00Z',
      }),
    );
    final offer = await ChannelAdminGateway(ch).startPairing();
    expect(calls.single.method, 'admin');
    expect(jsonDecode(calls.single.arguments as String), {
      'method': 'admin.pairing.start',
      'params': <String, Object?>{},
    });
    expect(offer.code, '042684');
    expect(offer.qrUri, 'rcontrol://pair?v=1');
    expect(offer.expiresAt, DateTime.utc(2026, 12, 17, 10, 5));
  });

  test('ayar kilidi: hata nedeni ve durum', () async {
    handle(
      (c) async => throw PlatformException(
        code: 'permission_denied',
        message: 'Bu ayar kilitli',
        details: '{"reason":"locked"}',
      ),
    );
    await expectLater(
      ch.setEnabled(false),
      throwsA(isA<RcRemoteException>().having((e) => e.reason, 'r', 'locked')),
    );
    handle((c) async => jsonEncode({'state': 'on', 'phone': true}));
    final l = await ChannelAdminGateway(ch).lock.ask();
    expect(l.phone && l.state == LockPhase.on, isTrue);
    expect(jsonDecode(calls.last.arguments as String), {
      'method': 'lock.ask',
      'params': <String, Object?>{},
    });
  });

  test('channel error becomes RcRemoteException', () async {
    handle(
      (c) async => throw PlatformException(
        code: 'unavailable',
        message: 'Önce ajanı açın',
      ),
    );
    await expectLater(
      ChannelAdminGateway(ch).startPairing(),
      throwsA(
        isA<RcRemoteException>()
            .having((e) => e.code, 'code', 'unavailable')
            .having((e) => e.message, 'message', 'Önce ajanı açın'),
      ),
    );
  });

  test('events stream maps sasPending', () async {
    final gw = ChannelAdminGateway(ch);
    final first = gw.events.first;
    events.add(jsonEncode({'event': 'agent.statusChanged', 'data': {}}));
    events.add(
      jsonEncode({
        'event': 'admin.pairing.sasPending',
        'data': {'sas': '123456', 'clientName': 'PC', 'platform': 'windows'},
      }),
    );
    final e = await first.timeout(const Duration(seconds: 1));
    expect(e.event, 'admin.pairing.sasPending');
    expect(e.data['sas'], '123456');
  });

  test('Güvenlik ağı aynı kanaldan gider', () async {
    handle((c) async => c.method == 'admin' ? '{"state":"ready"}' : null);
    final gw = ChannelAdminGateway(ch);
    final changed = gw.netguard.changes.first;
    expect(await gw.netguard.call('netguard.status'), {'state': 'ready'});
    expect(jsonDecode(calls.single.arguments as String), {
      'method': 'netguard.status',
      'params': <String, Object?>{},
    });
    events.add(jsonEncode({'event': 'netguard.changed', 'data': {}}));
    await changed.timeout(const Duration(seconds: 1));
    await gw.openNetguardSetup();
    expect(calls.last.method, 'agent.openPermission');
    expect(calls.last.arguments, {'name': 'netguard'});
  });

  test('motorun kurulumu ve sonucu', () async {
    var setup = '{"wanted":"0.8.0","running":true,"percent":30}';
    handle((c) async => c.method == 'guard.setup' ? setup : 'untrusted');
    final i = ChannelGuardInstaller(methods);
    final s = await i.state();
    expect((s?.installed, s?.running, s?.percent), (null, true, 30));
    setup = '{"wanted":"0.8.0","installed":"0.7.0","running":false}';
    expect((await i.state())?.outdated, isTrue);
    expect(await i.install(), GuardSetupResult.untrusted);
    handle((c) async => c.method == 'guard.uninstall');
    expect(await i.uninstall(), isTrue);
  });

  test('revoke calls admin.devices.revoke', () async {
    handle((c) async => '{}');
    await ChannelAdminGateway(ch).revoke('c1');
    expect(jsonDecode(calls.single.arguments as String), {
      'method': 'admin.devices.revoke',
      'params': {'clientId': 'c1'},
    });
  });

  test('listDevices parses clients', () async {
    handle(
      (c) async => jsonEncode({
        'devices': [
          {
            'clientId': 'c1',
            'name': 'Masaüstü',
            'platform': 'windows',
            'pairedAt': '2026-12-17T09:00:00Z',
            'lastSeenAt': '2026-12-17T10:00:00Z',
          },
        ],
      }),
    );
    final list = await ChannelAdminGateway(ch).listDevices();
    expect(list.single.name, 'Masaüstü');
  });

  test('metered: kanal yanıtı; yanıt yoksa ölçülü sayılır', () async {
    handle((c) async => c.method == 'network.metered' ? false : null);
    expect(await ch.metered(), isFalse);
    handle((c) async => null);
    expect(await ch.metered(), isTrue);
  });

  test('status, setEnabled and permissions', () async {
    handle(
      (c) async => switch (c.method) {
        'agent.status' => jsonEncode({
          'running': true,
          'port': 47800,
          'connections': 2,
        }),
        'agent.permissions' => jsonEncode({
          'accessibility': 'granted',
          'allFiles': 'denied',
          'notificationPolicy': 'denied',
          'batteryOptimization': 'granted',
          'notifications': 'granted',
        }),
        _ => null,
      },
    );
    final s = await ch.status();
    expect((s.running, s.port, s.connections), (true, 47800, 2));
    await ch.setEnabled(false);
    expect(calls.last.method, 'agent.setEnabled');
    expect(calls.last.arguments, {'enabled': false});
    final p = await ch.permissions();
    expect(p['accessibility'], isTrue);
    expect(p['allFiles'], isFalse);
    await ch.openPermission('allFiles');
    expect(calls.last.arguments, {'name': 'allFiles'});
  });

  test('bildirim ayarları ve uygulama listesi', () async {
    handle(
      (c) async => switch (c.method) {
        'agent.notificationSettings' => jsonEncode({
          'enabled': false,
          'access': true,
        }),
        'agent.setNotificationSharing' => jsonEncode({
          'enabled': true,
          'access': true,
        }),
        'agent.notificationApps' => jsonEncode([
          {'package': 'com.a', 'label': 'A', 'muted': true},
          {'package': 'com.b', 'label': 'B', 'muted': false},
        ]),
        _ => null,
      },
    );
    final s = await ch.notificationSettings();
    expect((s.enabled, s.access), (false, true));
    expect((await ch.setNotificationSharing(true)).enabled, isTrue);
    expect(calls.last.arguments, {'enabled': true});
    await ch.setCallSharing(true);
    expect(calls.last.method, 'agent.setCallSharing');
    expect(calls.last.arguments, {'enabled': true});
    expect(NotificationShareSettings.fromJson({'calls': true}).calls, isTrue);
    expect(s.calls, isFalse);
    final apps = await ch.notificationApps();
    expect(
      [for (final a in apps) (a.package, a.label, a.muted)],
      [('com.a', 'A', true), ('com.b', 'B', false)],
    );
    await ch.setNotificationMuted('com.b', true);
    expect(calls.last.method, 'agent.setNotificationMuted');
    expect(calls.last.arguments, {'package': 'com.b', 'muted': true});
  });

  test('statusChanged and permissionsChanged streams', () async {
    final s = ch.statusChanged.first;
    final p = ch.permissionsChanged.first;
    events.add(jsonEncode({'event': 'agent.statusChanged', 'data': {}}));
    events.add(jsonEncode({'event': 'agent.permissionsChanged', 'data': {}}));
    await s.timeout(const Duration(seconds: 1));
    await p.timeout(const Duration(seconds: 1));
  });
}
