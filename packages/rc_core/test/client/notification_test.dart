import 'dart:convert';
import 'dart:io';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

import 'fake_agent.dart';

Map<String, Object?> _item([Map<String, Object?> extra = const {}]) => {
  'key': 'k1',
  'package': 'com.a',
  'app': 'A',
  'title': 'gizli-baslik',
  'text': 'gizli-metin',
  'time': '2026-12-22T10:15:30Z',
  'silent': false,
  'clearable': true,
  ...extra,
};

Map<String, Object?> _vector(String name) =>
    ((jsonDecode(File('../../protocol/vectors/valid/$name').readAsStringSync())
                as Map)['message']
            as Map)
        .cast<String, Object?>();

void main() {
  test('olay vektörleri', () {
    final p = _vector('notification_posted_event.json');
    final e = parseNotificationEvent(
      p['event']! as String,
      (p['data']! as Map).cast(),
    );
    final n = (e! as NotificationPosted).item;
    expect(n.title, 'Ayşe');
    expect(n.text, contains('🙂'));
    expect(n.time, DateTime.utc(2026, 12, 22, 10, 15, 30));
    final r = _vector('notification_removed_event.json');
    final removed = parseNotificationEvent(
      r['event']! as String,
      (r['data']! as Map).cast(),
    );
    expect((removed! as NotificationRemoved).key, n.key);
  });

  test('bozuk kayıt listede atlanır, olayda yok sayılır', () {
    for (final bad in [
      {'key': ''},
      {'package': ''},
      {'key': 3},
      {'time': 'dün'},
      {'silent': null},
      {'clearable': 'evet'},
      {'text': null},
    ]) {
      expect(PhoneNotification.tryFromJson(_item(bad)), isNull, reason: '$bad');
      expect(parseNotificationEvent('notification.posted', _item(bad)), isNull);
    }
    final list = PhoneNotification.listFromJson({
      'items': [
        _item(),
        7,
        _item({'key': 'k2'}),
      ],
    });
    expect(list.map((n) => n.key), ['k1', 'k2']);
    expect(
      () => PhoneNotification.listFromJson({'items': 1}),
      throwsA(isA<RcProtocolMismatchException>()),
    );
    expect(
      PhoneNotification.listFromJson({
        'items': [
          for (var i = 0; i < 150; i++) _item({'key': 'k$i'}),
        ],
      }),
      hasLength(PhoneNotification.maxItems),
    );
    expect(parseNotificationEvent('notification.removed', const {}), isNull);
    expect(parseNotificationEvent('screen.stopped', const {}), isNull);
  });

  test('içerik toString çıktısında yok', () {
    expect('${PhoneNotification.fromJson(_item())}', isNot(contains('gizli')));
  });

  test('metotlar', () async {
    final requests = <(String, Object?)>[];
    final agent = await FakeAgent.start((r, c) {
      requests.add((r.method, r.params));
      return switch (r.method) {
        'notification.list' => {
          'items': [_item()],
        },
        'notification.icons' => {
          'icons': {'com.a': null, 'com.b': 'png değil'},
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
    final pc = PcControl(conn);
    await pc.subscribeNotifications(true);
    expect((await pc.notifications()).single.key, 'k1');
    await pc.dismissNotification('k1');
    expect(await pc.notificationIcons(['com.a', 'com.b']), {
      'com.a': null,
      'com.b': null,
    });
    expect(() => pc.notificationIcons([]), throwsArgumentError);
    expect(requests[0].$1, 'notification.subscribe');
    expect(requests[0].$2, {'on': true});
    expect(requests[2].$1, 'notification.dismiss');
    expect(requests[2].$2, {'key': 'k1'});
  });
}
