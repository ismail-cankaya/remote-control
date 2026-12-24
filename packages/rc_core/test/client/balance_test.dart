import 'dart:async';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

void main() {
  final calls = <(String, Map<String, Object?>?)>[];
  final events = StreamController<RcEvent>.broadcast();
  Object? reply;
  final api = BalanceClient((m, p, _) async {
    calls.add((m, p));
    return reply;
  }, events.stream);
  setUp(calls.clear);

  test('hesaplar, kural ve bozuk alanlar', () async {
    reply = {
      'accounts': [
        {
          'sid': 'S-1',
          'name': r'EV\ayşe',
          'admin': false,
          'current': true,
          'day': '2027-01-05',
          'usedSeconds': 125,
          'clockBehind': true,
          'zone': 'Turkey Standard Time',
          'rules': [
            {
              'id': 3,
              'minutes': 60,
              'action': 'lock',
              'skipped': false,
              'over': false,
              'remainingSeconds': 3475,
            },
            {'id': 'x'},
            {
              'id': 4,
              'minutes': 30,
              'action': 'warn',
              'app': {'id': 'steam:1', 'name': 'Oyun'},
              'extraSeconds': 900,
              'request': {
                'id': 6,
                'state': 'pending',
                'at': '2026-12-24T10:00:00Z',
              },
            },
          ],
          'apps': [
            {'id': 'steam:1', 'name': 'Oyun', 'usedSeconds': 60},
            {'id': 5},
          ],
        },
        {'sid': 'S-2', 'name': 'yalnız', 'usedSeconds': -4},
        {'name': 'sid yok'},
        7,
      ],
    };
    final list = await api.get();
    expect(list.map((a) => a.shortName), ['ayşe', 'yalnız']);
    final a = list.first;
    expect((a.current, a.admin, a.clockBehind), (true, false, true));
    expect(a.used, const Duration(seconds: 125));
    expect(a.zone, 'Turkey Standard Time');
    expect(a.rules, hasLength(2));
    expect(a.appRules.single.app!.name, 'Oyun');
    expect(a.appRules.single.extra, const Duration(minutes: 15));
    expect(a.appRules.single.asking, isTrue);
    expect(a.appRules.single.request!.at, DateTime.utc(2026, 12, 24, 10));
    expect(a.limit!.asking, isFalse);
    expect(a.apps!.single.used, const Duration(minutes: 1));
    expect(list.last.apps, isNull);
    expect(a.limit!.remaining, const Duration(seconds: 3475));
    expect(a.limit!.action, BalanceAction.lock);
    expect(list.last.used, Duration.zero);
    expect(list.last.limit, isNull);
    // Bilinmeyen eylem kilit gibi gösterilmez.
    expect(BalanceAction.parse('yeni'), BalanceAction.warn);
  });

  test('istekler ve değişiklik olayı', () async {
    reply = {'accounts': <Object?>[]};
    await api.save('S-1', minutes: 90, action: BalanceAction.warn);
    await api.save(
      'S-1',
      app: 'steam:1',
      minutes: 30,
      action: BalanceAction.lock,
    );
    await api.ask(3);
    await api.answer('S-1', 3, request: 6, minutes: 30);
    await api.remove('S-1', 3);
    await api.skip('S-1', 3, true);
    await api.align('S-1');
    expect(calls.map((c) => '${c.$1} ${c.$2}'), [
      'balance.save {sid: S-1, minutes: 90, action: warn}',
      'balance.save {sid: S-1, app: steam:1, minutes: 30, action: lock}',
      'balance.ask {id: 3}',
      'balance.answer {sid: S-1, id: 3, request: 6, minutes: 30}',
      'balance.remove {sid: S-1, id: 3}',
      'balance.skip {sid: S-1, id: 3, skip: true}',
      'balance.align {sid: S-1}',
    ]);
    final changed = expectLater(api.changes, emits(null));
    events
      ..add(const RcEvent('elevation.changed', <String, Object?>{}))
      ..add(const RcEvent('balance.changed', <String, Object?>{}));
    await changed;
  });

  test('Yönetici Modu: hesap zorunluluğu okunur ve gönderilir', () async {
    final sent = <Map<String, Object?>?>[];
    final e = ElevationClient((m, p, _) async {
      sent.add(p);
      return {'active': false, 'method': 'prompt', 'accountRequired': true};
    }, events.stream);
    final st = await e.status();
    expect(st.accountRequired, isTrue);
    expect(st.withRemaining(Duration.zero).accountRequired, isTrue);
    await e.begin(password: 'p', account: 'yonetici');
    await e.begin();
    expect(sent.skip(1), [
      {'account': 'yonetici', 'password': 'p'},
      <String, Object?>{},
    ]);
  });
}
