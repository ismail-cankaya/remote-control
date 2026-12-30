import 'dart:async';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

void main() {
  test('kilit okunur, bilinmeyen alanlar bozmaz', () {
    final l = DeviceLock.fromJson({
      'state': 'on',
      'effective': true,
      'manager': 'Telefon',
      'managerGone': true,
      'accounts': [
        {'sid': 's1', 'name': 'cocuk', 'locked': true},
        {'sid': 's2', 'name': 'misafir', 'own': true, 'admin': true},
        {'sid': 3},
        'x',
      ],
      'yeni': 1,
    });
    expect(l.state, LockPhase.on);
    expect(l.lockedSids, {'s1'});
    expect(l.lockedNames, 'cocuk');
    expect(l.accounts, hasLength(2));
    expect(l.accounts.map((a) => a.own && a.admin), [false, true]);
    expect(l.mine, isFalse);
    expect(l.managerGone, isTrue);
    expect(l.functions, isNull); // 7.4.3 bildirmez
    final f = DeviceLock.fromJson({
      'functions': ['files', 'uçuş', 'power'],
      'closed': ['power'],
    });
    expect(f.functions, {LockFunction.files, LockFunction.power});
    expect(f.closed, {LockFunction.power});
    expect(f.known, isNot(contains(LockFunction.app))); // 7.4.4
    expect(f.known, hasLength(6));
    expect(
      DeviceLock.fromJson({
        'known': ['app', 'files'],
      }).known,
      {LockFunction.app, LockFunction.files},
    );
    expect(DeviceLock.fromJson({'state': 'başka'}).state, LockPhase.off);
  });

  test('izin, kod ve yönetenler', () async {
    final sent = <(String, Map<String, Object?>)>[];
    final c = LockClient((m, p, _) async {
      sent.add((m, p));
      return {
        'state': 'on',
        'asking': true,
        'permitSeconds': 30,
        'recovery': true,
        'managers': [
          {'id': 'a', 'name': 'Telefon', 'self': true},
        ],
        'devices': [
          {'id': 'b', 'name': 'Tablet'},
        ],
        if (m == 'lock.code') 'code': '123456789012',
      };
    }, const Stream.empty());
    final (l, code) = await c.code();
    expect(code, '123456789012');
    expect(l.asking && l.recovery && l.managers.single.self, isTrue);
    expect(l.permit, const Duration(seconds: 30));
    expect(l.devices.single.name, 'Tablet');
    await c.permit(true);
    await c.manager('b', true);
    await c.ask();
    await c.recover('1');
    expect(sent.map((s) => '${s.$1} ${s.$2}').skip(1), [
      'lock.permit {allow: true}',
      'lock.manager {id: b, on: true}',
      'lock.ask {}',
      'lock.recover {code: 1}',
    ]);
  });

  test('istekler ve olay', () async {
    final sent = <(String, Map<String, Object?>)>[];
    final events = StreamController<RcEvent>.broadcast();
    final c = LockClient((m, p, _) async {
      sent.add((m, p));
      return {'state': 'pending', 'until': '2026-12-31T10:00:00Z'};
    }, events.stream);
    expect((await c.set({'s1'})).until, DateTime.utc(2026, 12, 31, 10));
    await c.set({}, functions: {LockFunction.screen});
    expect(sent.removeLast().$2, {
      'accounts': <String>[],
      'functions': ['screen'],
    });
    await c.answer(false);
    await c.answer(true, password: 'gizli');
    await c.setParentPassword('yeni', account: 'anne', windowsPassword: 'w');
    expect(sent.map((s) => s.$1), [
      'lock.set',
      'lock.answer',
      'lock.answer',
      'balance.password',
    ]);
    expect(sent[0].$2, {
      'accounts': ['s1'],
    });
    expect(sent[1].$2, {'approve': false});
    expect(sent[3].$2, {
      'password': 'yeni',
      'account': 'anne',
      'windowsPassword': 'w',
    });
    final next = c.changes.first;
    events
      ..add(const RcEvent('balance.changed', {}))
      ..add(const RcEvent('lock.changed', {}));
    await next;
  });
}
