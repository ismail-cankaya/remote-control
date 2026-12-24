import 'dart:io';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

void main() {
  late HttpServer server;
  final calls = <String>[];
  late WebSocket serverWs;

  setUp(() async {
    calls.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      if (req.headers.value('authorization') != 'Bearer dogru') {
        req.response.statusCode = 401;
        await req.response.close();
        return;
      }
      serverWs = await WebSocketTransformer.upgrade(req);
      serverWs.listen((data) {
        final m = decodeMessage(data as String) as RcRequest;
        calls.add('${m.method} ${m.params}');
        final Object result = switch (m.method) {
          'admin.pairing.start' => {
            'code': '042684',
            'qrUri': 'rcontrol://pair?v=1',
            'expiresAt': '2026-12-11T10:05:00Z',
          },
          'admin.devices.list' => {
            'devices': [
              {
                'clientId': 'c1',
                'name': 'Çağrı',
                'platform': 'android',
                'pairedAt': '2026-12-11T10:00:00Z',
                'lastSeenAt': '2026-12-11T10:01:00Z',
              },
            ],
          },
          'admin.settings.get' => {'elevationMethod': 'password'},
          'admin.settings.set' => {
            'elevationMethod': m.params['elevationMethod'] ?? 'password',
            'allowHiddenIndicator': m.params['allowHiddenIndicator'] ?? false,
            'allowSas': m.params['allowSas'] ?? false,
            'allowClipboard': m.params['allowClipboard'] ?? true,
            'deviceId': 'pc-1',
            'port': 47800,
            'appVersion': '0.9.0',
          },
          'admin.language.set' => {
            'elevationMethod': 'password',
            'language': m.params['language'],
          },
          _ => <String, Object?>{},
        };
        serverWs.add(encodeMessage(RcResponse(m.id, result)));
      });
    });
  });
  tearDown(() => server.close(force: true));

  test('yanlış token → RcUnreachableException', () async {
    await expectLater(
      AdminClient.connect(port: server.port, token: 'yanlis'),
      throwsA(isA<RcUnreachableException>()),
    );
  });

  test('start / decide / list / revoke / olaylar', () async {
    final a = await AdminClient.connect(port: server.port, token: 'dogru');
    final offer = await a.startPairing();
    expect(offer.code, '042684');
    expect(offer.expiresAt, DateTime.utc(2026, 12, 11, 10, 5));
    await a.decide(true);
    final devs = await a.listDevices();
    expect(devs.single.name, 'Çağrı');
    expect(devs.single.lastSeenAt, DateTime.utc(2026, 12, 11, 10, 1));
    await a.revoke('c1');
    await a.cancelPairing();
    expect(calls, [
      'admin.pairing.start {}',
      'admin.pairing.decide {approve: true}',
      'admin.devices.list {}',
      'admin.devices.revoke {clientId: c1}',
      'admin.pairing.cancel {}',
    ]);
    final ev = a.events.first;
    serverWs.add(
      encodeMessage(
        const RcEvent('admin.pairing.sasPending', {
          'sas': '123456',
          'clientName': 'T',
          'platform': 'android',
        }),
      ),
    );
    expect((await ev).data['sas'], '123456');
    await a.close();
  });

  test('readAdminToken', () async {
    final dir = await Directory.systemTemp.createTemp('rc');
    await Directory('${dir.path}\\RemoteControl').create();
    await File('${dir.path}\\RemoteControl\\admin.token')
        .writeAsString('abc\n');
    expect(await readAdminToken(programData: dir.path), 'abc');
    await dir.delete(recursive: true);
  });

  test('ayarlar: get / set', () async {
    final a = await AdminClient.connect(port: server.port, token: 'dogru');
    expect((await a.settings()).elevationMethod, ElevationMethod.password);
    final s = await a.setElevationMethod(ElevationMethod.prompt);
    expect(s.elevationMethod, ElevationMethod.prompt);
    expect(calls, [
      'admin.settings.get {}',
      'admin.settings.set {elevationMethod: prompt}',
    ]);
    await a.close();
  });

  test('ayarlar: Ctrl+Alt+Del izni ve ajan kimliği', () async {
    final a = await AdminClient.connect(port: server.port, token: 'dogru');
    final old = await a.settings(); // 0.8.0 öncesi ajan: alanlar yok
    expect(old.allowSas, isFalse);
    expect(old.deviceId, isNull);
    expect(old.allowClipboard, isNull);
    expect(old.port, isNull);
    expect(old.appVersion, isNull);
    final s = await a.setAllowSas(true);
    expect(s.allowSas, isTrue);
    expect(s.deviceId, 'pc-1');
    expect(s.port, 47800);
    expect(s.appVersion, '0.9.0');
    expect(calls.last, 'admin.settings.set {allowSas: true}');
    expect(s.allowClipboard, isTrue);
    expect((await a.setAllowClipboard(false)).allowClipboard, isFalse);
    expect(calls.last, 'admin.settings.set {allowClipboard: false}');
    await a.close();
  });

  test('ayarlar: dil Yönetici Modu istemeyen kendi metoduyla gider', () async {
    final a = await AdminClient.connect(port: server.port, token: 'dogru');
    expect((await a.settings()).language, isNull); // 5.12 öncesi ajan
    expect((await a.setLanguage('en')).language, 'en');
    expect(calls.last, 'admin.language.set {language: en}');
    await a.close();
  });

  test('ayarlar: göstergeyi gizleme izni', () async {
    final a = await AdminClient.connect(port: server.port, token: 'dogru');
    final before = await a.settings();
    expect(before.allowHiddenIndicator, isFalse, reason: 'alan yoksa kapalı');
    final s = await a.setAllowHiddenIndicator(true);
    expect(s.allowHiddenIndicator, isTrue);
    expect(s.elevationMethod, ElevationMethod.password);
    expect(calls.last, 'admin.settings.set {allowHiddenIndicator: true}');
    await a.close();
  });
}
