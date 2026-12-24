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
    await api.save(
      'S-1',
      minutes: 60,
      action: BalanceAction.lock,
      offDays: [6, 7],
    );
    await api.hours('S-1', const [
      BalanceWindow(days: [1], from: '09:00', to: '21:00'),
    ], BalanceAction.dim);
    await api.exempt('S-1', 'start:x', true);
    await api.ask(3);
    await api.answer('S-1', 3, request: 6, minutes: 30);
    await api.remove('S-1', 3);
    await api.skip('S-1', 3, true);
    await api.align('S-1');
    await api.share('S-1', true, account: 'baba', password: 'p');
    await api.share('S-1', false);
    await api.save(
      'S-1',
      minutes: 60,
      action: BalanceAction.dim,
      dayMinutes: [60, 0, 0, 0, 0, 0, 120],
    );
    await api.holidays([
      BalanceHoliday(DateTime(2027, 1, 25), DateTime(2027, 2, 5)),
    ]);
    await api.childOnly('S-1', true);
    await api.child('S-1', true);
    await api.child('S-1', false);
    await api.child('S-1', true, kid: 'child:1');
    await api.kid(null, 'Ayşe', '5-7');
    await api.kid('child:1', 'Ayşe', '');
    await api.profile('S-1', '');
    await api.removeKid('child:1');
    await api.gate('S-1', BalanceGateMode.approve);
    await api.appAnswer('S-1', 7, allow: true);
    await api.homework('S-1', const [
      BalanceWindow(days: [1], from: '17:00', to: '18:00'),
    ]);
    await api.homeworkSkip('S-1', true);
    await api.taskSave('S-1', const BalanceTask(name: 'Kitap', minutes: 20));
    await api.taskAnswer('S-1', 3, allow: true);
    await api.breaks('S-1', const BalanceBreaks(eyes: true));
    await api.category('x', BalanceCategory.video);
    await api.category('x', null);
    await api.category('x', null, auto: true);
    await api.gateApp('S-1', 'steam:1', BalanceAppRule.block);
    await api.gateApp('S-1', 'steam:1', null);
    await api.quickKey('QUJD');
    await api.quick(const BalanceQuick.pause('S-1', true), signature: 's');
    await api.quick(
      const BalanceQuick.give('S-1', 30),
      account: 'baba',
      password: 'p',
    );
    await api.password(password: 'yeni', current: 'eski');
    await api.password(
      password: '',
      account: 'baba',
      windowsPassword: 'w',
      resetRemote: true,
    );
    expect(calls.map((c) => '${c.$1} ${c.$2}'), [
      'balance.save {sid: S-1, minutes: 90, action: warn}',
      'balance.save {sid: S-1, app: steam:1, minutes: 30, action: lock}',
      'balance.save {sid: S-1, minutes: 60, action: lock, offDays: [6, 7]}',
      'balance.hours {sid: S-1, windows: [{days: [1], from: 09:00, to: 21:00}], action: dim}',
      'balance.exempt {sid: S-1, app: start:x, exempt: true}',
      'balance.ask {id: 3}',
      'balance.answer {sid: S-1, id: 3, request: 6, minutes: 30}',
      'balance.remove {sid: S-1, id: 3}',
      'balance.skip {sid: S-1, id: 3, skip: true}',
      'balance.align {sid: S-1}',
      'balance.share {sid: S-1, shared: true, account: baba, password: p}',
      'balance.share {sid: S-1, shared: false}',
      'balance.save {sid: S-1, minutes: 60, action: dim, dayMinutes: [60, 0, 0, 0, 0, 0, 120]}',
      'balance.holidays {holidays: [{first: 2027-01-25, last: 2027-02-05}]}',
      'balance.childOnly {sid: S-1, on: true}',
      'balance.childOn {sid: S-1}',
      'balance.childOff {sid: S-1}',
      'balance.childOn {sid: S-1, profile: child:1}',
      'balance.kidSave {name: Ayşe, age: 5-7}',
      'balance.kidSave {sid: child:1, name: Ayşe, age: }',
      'balance.profile {sid: S-1, profile: }',
      'balance.kidRemove {sid: child:1}',
      'balance.gate {sid: S-1, mode: approve}',
      'balance.appAnswer {sid: S-1, request: 7, allow: true}',
      'balance.homework {sid: S-1, windows: [{days: [1], from: 17:00, to: 18:00}]}',
      'balance.homework {sid: S-1, skip: true}',
      'balance.taskSave {sid: S-1, name: Kitap, minutes: 20, daily: false}',
      'balance.taskAnswer {sid: S-1, id: 3, allow: true}',
      'balance.breaks {sid: S-1, breaks: {eyes: true, every: 0, length: 0, force: false}}',
      'balance.category {app: x, category: video}',
      'balance.category {app: x, category: none}',
      'balance.category {app: x, category: }',
      'balance.gateApp {sid: S-1, app: steam:1, rule: block}',
      'balance.gateApp {sid: S-1, app: steam:1, rule: }',
      'balance.quickKey {key: QUJD}',
      'balance.quick {op: pause, sid: S-1, signature: s}',
      'balance.quick {op: give, sid: S-1, minutes: 30, account: baba, password: p}',
      'balance.password {password: yeni, current: eski}',
      'balance.password {password: , account: baba, windowsPassword: w, resetRemote: true}',
    ]);
    final changed = expectLater(api.changes, emits(null));
    events
      ..add(const RcEvent('elevation.changed', <String, Object?>{}))
      ..add(const RcEvent('balance.changed', <String, Object?>{}));
    await changed;
  });

  test('izinli ve engelli uygulamalar', () {
    BalanceAccount account(Object? gate) =>
        BalanceAccount.fromJson({'sid': 'S-1', 'name': 'a', 'gate': ?gate})!;
    expect(account(null).gate, isNull);
    expect(account({'mode': 'open', 'apps': <Object?>[]}).limited, isFalse);
    expect(account({'mode': 'allow'}).limited, isTrue);
    final a = account({
      'mode': 'open',
      'apps': [
        {'id': 'x', 'name': 'X', 'rule': 'block'},
        {'id': 'y', 'name': 'Y', 'rule': 'allow'},
        {'id': 'z', 'name': 'Z', 'rule': 'yeni'},
      ],
    });
    expect(a.gate!.blocked.single.id, 'x');
    expect(a.gate!.allowed.single.id, 'y');
    expect(a.gate!.requests, isNull);
    final g = account({
      'mode': 'approve',
      'requests': [
        {
          'id': 7,
          'app': {'id': 'x', 'name': 'X'},
        },
      ],
    });
    expect(g.limited, isTrue);
    expect(g.gate!.requests!.single.app.name, 'X');
    expect(a.limited, isTrue);
  });

  test('hızlı işlemin imzalanan metni', () {
    // Servisteki quickText ile aynı.
    expect(
      const BalanceQuick.give('S-1', 30).signedText('pc', 'n'),
      'rc-balance-quick\npc\nn\ngive\nS-1\n0\n30',
    );
    expect(const BalanceQuick.pause('S-1', false).op, 'resume');
  });

  test('başkasının hesabı', () {
    final a = BalanceAccount.fromJson({
      'sid': 'S-1',
      'name': 'baba',
      'admin': true,
      'private': true,
      'limited': true,
    })!;
    expect((a.private, a.limited, a.canAdmin), (true, true, false));
  });

  test('çocuk profilleri', () {
    final list = BalanceList.fromResult({
      'accounts': [
        {'sid': 'child:1', 'name': 'Ayşe', 'kid': true, 'age': '5-7'},
        {'sid': 'S-1', 'name': 'baba', 'admin': true, 'profile': 'child:1'},
      ],
    });
    expect(list.doors, isNull);
    final doors = BalanceList.fromResult({
      'accounts': const <Object?>[],
      'doors': [
        {'kind': 'uac'},
        {'kind': 'admin', 'account': 'ev'},
      ],
    }).doors!;
    expect(doors.map((d) => '${d.kind}:${d.account}'), [
      'uac:null',
      'admin:ev',
    ]);
    expect(list.kids!.single.age, '5-7');
    expect(list.last.hasProfile, isTrue);
    expect(list.last.canAdmin, isFalse, reason: 'çocuğun sınırları geçer');
    expect(
      BalanceList.fromResult({
        'accounts': [
          {'sid': 'S-1', 'name': 'baba'},
        ],
      }).kids,
      isNull,
      reason: 'eski bilgisayar',
    );
  });

  test('ortak hesap ve ebeveyn parolası', () {
    final list = BalanceList.fromResult({
      'accounts': [
        {
          'sid': 'S-1',
          'name': r'EV\ismail',
          'admin': true,
          'shared': true,
          'rules': [
            {'id': 1, 'minutes': 5, 'action': 'dim'},
          ],
          'now': {'reason': 'parent'},
        },
      ],
      'parent': {'set': false, 'account': 'ismail', 'resetRemote': true},
    });
    final a = list.single;
    expect(
      (a.shared, a.canAdmin, a.now!.reason),
      (true, true, BalanceReason.parent),
    );
    final p = list.parent!;
    expect((p.set, p.account, p.resetRemote), (false, 'ismail', true));
    // 5.6.1 öncesi bilgisayar bildirmez.
    final old = BalanceList.fromResult({
      'accounts': [
        {'sid': 'S-1', 'name': 'x', 'admin': true, 'rules': <Object?>[]},
      ],
    });
    expect(
      (old.parent, old.single.shared, old.single.canAdmin),
      (null, false, true),
    );
  });

  test('günlerin süresi ve tatiller okunur', () {
    final list = BalanceList.fromResult({
      'accounts': [
        {
          'sid': 'S-1',
          'name': 'x',
          'rules': [
            {
              'id': 1,
              'minutes': 60,
              'action': 'dim',
              'todayMinutes': 120,
              'dayMinutes': [0, 0, 0, 0, 0, 120, 120],
            },
            {
              'id': 2,
              'minutes': 30,
              'action': 'dim',
              'dayMinutes': [1, 2],
            },
          ],
        },
      ],
      'holidays': [
        {'first': '2027-01-25', 'last': '2027-02-05'},
        {'first': 'x', 'last': '2027-02-05'},
      ],
    });
    final [a, b] = list.single.rules;
    expect((a.todayMinutes, a.minutesOn(5), a.minutesOn(6)), (120, 60, 120));
    expect((b.todayMinutes, b.minutesOn(1)), (null, 30));
    final h = list.holidays!.single;
    expect(h.days, 12);
    expect(
      h.overlaps(BalanceHoliday(DateTime(2027, 2, 5), DateTime(2027, 2, 6))),
      isTrue,
    );
    expect(
      h.overlaps(BalanceHoliday(DateTime(2027, 2, 6), DateTime(2027, 2, 6))),
      isFalse,
    );
    expect(BalanceList.fromResult({'accounts': <Object?>[]}).holidays, isNull);
  });

  test('Yönetici Modu: hesap zorunluluğu okunur ve gönderilir', () async {
    final sent = <Map<String, Object?>?>[];
    final e = ElevationClient((m, p, _) async {
      sent.add(p);
      return {
        'active': false,
        'method': 'prompt',
        'accountRequired': true,
        'parentPassword': true,
      };
    }, events.stream);
    final st = await e.status();
    expect(st.accountRequired, isTrue);
    expect(st.withRemaining(Duration.zero).accountRequired, isTrue);
    expect(st.withRemaining(Duration.zero).parentPassword, isTrue);
    await e.begin(password: 'p', account: 'yonetici');
    await e.begin();
    expect(sent.skip(1), [
      {'account': 'yonetici', 'password': 'p'},
      <String, Object?>{},
    ]);
  });

  test('kullanım saatleri, istisnalar ve geçerli kural', () {
    BalanceAccount parse(Map<String, Object?> more) => BalanceList.fromResult({
      'accounts': [
        {'sid': 'S-1', 'name': r'EV\a', 'rules': <Object?>[], ...more},
      ],
    }).single;
    final a = parse({
      'hours': {
        'id': 4,
        'action': 'lock',
        'over': true,
        'until': '2026-12-25T09:00:00',
        'windows': [
          {
            'days': [1, 9, 'x'],
            'from': '09:00',
            'to': '21:00',
          },
          {'from': 5},
        ],
      },
      'exempt': [
        {'id': 'start:w', 'name': 'Word'},
      ],
      'now': {'reason': 'hours', 'rule': 4, 'over': true},
      'rules': [
        {
          'id': 5,
          'minutes': 60,
          'action': 'warn',
          'off': true,
          'offDays': [6, 7],
        },
      ],
    });
    expect(a.hours!.windows.single.days, [1]);
    expect(a.hours!.until, DateTime(2026, 12, 25, 9));
    expect(a.limited, isTrue);
    expect(a.allRules, hasLength(2));
    expect(a.limit!.offDays, [6, 7]);
    expect(a.limit!.off, isTrue);
    expect(a.exempt.single.name, 'Word');
    expect((a.now!.reason, a.now!.rule), (BalanceReason.hours, 4));
    // 5.4 öncesi bilgisayar.
    final old = parse(const {});
    expect((old.now, old.hours, old.limited), (null, null, false));
    expect(
      parse({
        'now': {'reason': 'yeni'},
      }).now,
      isNull,
    );
  });

  test('kategoriler (5.6.10)', () {
    BalanceList parse(Map<String, Object?> more) => BalanceList.fromResult({
      'accounts': [
        {
          'sid': 'S-1',
          'name': 'cocuk',
          'rules': [
            {
              'id': 1,
              'minutes': 30,
              'action': 'warn',
              'app': {'id': 'cat:game', 'name': 'Oyunlar'},
              'usedSeconds': 60,
              'category': 'game',
            },
          ],
          'apps': [
            {'id': 'a', 'name': 'A', 'usedSeconds': 5, 'category': 'chat'},
            {'id': 'b', 'name': 'B', 'usedSeconds': 5, 'category': 'yeni'},
          ],
        },
      ],
      ...more,
    });
    final l = parse({
      'categories': [
        {'id': 'c', 'name': 'C', 'category': 'none'},
      ],
    });
    expect(l.first.rules.single.category, BalanceCategory.game);
    expect(l.first.rules.single.used, const Duration(minutes: 1));
    expect(l.first.apps!.map((a) => a.category), [BalanceCategory.chat, null]);
    expect(l.categorized!.single.category, isNull);
    expect(parse({}).categorized, isNull);
  });

  test('ödev saati (5.6.11)', () {
    BalanceHomework? parse(Object? h) => BalanceList.fromResult({
      'accounts': [
        {'sid': 'S-1', 'name': 'cocuk', 'homework': h},
      ],
    }).first.homework;
    final h = parse({
      'windows': [
        {
          'days': [1],
          'from': '17:00',
          'to': '18:00',
        },
      ],
      'on': true,
      'until': '2027-01-10T18:00:00',
    })!;
    expect(h.windows.single.to, '18:00');
    expect(h.until!.hour, 18);
    expect(parse({'windows': <Object>[], 'skipped': true})!.skipped, isTrue);
    expect(parse(null), isNull);
  });

  test('haftalık özet (5.6.12)', () {
    final w = BalanceWeek.fromResult({
      'days': [
        {'day': '2027-01-09', 'usedSeconds': 60, 'offSeconds': 30},
        {'day': '2027-01-10', 'usedSeconds': 120, 'extraSeconds': 900},
        {'day': 'bozuk'},
      ],
      'apps': [
        {'id': 'a', 'name': 'A', 'usedSeconds': 100},
      ],
      'categories': {'game': 100, 'yeni': 5},
      'previousSeconds': 7,
      'weeksBack': 11,
    });
    expect(w.days, hasLength(2));
    expect(w.total, const Duration(minutes: 3));
    expect(w.extra, const Duration(minutes: 15));
    expect(w.off, const Duration(seconds: 30));
    expect(w.categories, {BalanceCategory.game: const Duration(seconds: 100)});
    expect(w.weeksBack, 11);
  });

  test('mola (5.6.13)', () {
    BalanceAccount parse(Object? b) => BalanceList.fromResult({
      'accounts': [
        {'sid': 'S-1', 'name': 'cocuk', 'breaks': b},
      ],
    }).first;
    expect(parse(null).breaks, isNull);
    expect(parse(<String, Object?>{}).breaks!.isOff, isTrue);
    expect(parse({'eyes': true}).limited, isFalse);
    final a = parse({'every': 45, 'length': 10, 'force': true});
    expect((a.breaks!.every, a.breaks!.length, a.limited), (45, 10, true));
  });

  test('görevler (5.6.14)', () {
    BalanceAccount parse(Object? t) => BalanceList.fromResult({
      'accounts': [
        {'sid': 'S-1', 'name': 'cocuk', 'tasks': t},
      ],
    }).first;
    expect(parse(null).tasks, isNull);
    final l = parse([
      {
        'id': 1,
        'name': 'Kitap',
        'minutes': 20,
        'daily': true,
        'state': 'waiting',
      },
      {'id': 2, 'name': 'Oda', 'minutes': 15, 'app': 'cat:game', 'state': 'x'},
      {'id': 3},
    ]).tasks!;
    expect(l.length, 2);
    expect((l[0].daily, l[0].state), (true, BalanceTaskState.waiting));
    expect((l[1].app, l[1].state), ('cat:game', null));
  });
}
