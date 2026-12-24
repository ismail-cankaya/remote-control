import 'dart:convert';
import 'dart:io';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

CallEvent? _vector(String name) {
  final m =
      (jsonDecode(File('../../protocol/vectors/valid/$name').readAsStringSync())
              as Map)['message']
          as Map;
  return parseCallEvent(m['event'] as String, (m['data'] as Map).cast());
}

void main() {
  test('olay vektörleri', () {
    final c = (_vector('call_incoming_event.json')! as CallIncoming).call;
    expect((c.app, c.caller, c.silenced), ('Telefon', 'Ayşe', false));
    expect((_vector('call_ended_event.json')! as CallEnded).id, c.id);
    expect('$c', isNot(contains('Ayşe')));
  });

  test('işlemler: eski telefon göndermez, bilinmeyen yok sayılır', () {
    const c = {'id': 'a', 'app': 'A', 'caller': '', 'silenced': false};
    final old = PhoneCall.fromJson(c);
    expect((old.canAnswer, old.canDecline), (false, false));
    final p = PhoneCall.fromJson({
      ...c,
      'actions': ['decline', 'hold', 3],
    });
    expect((p.canAnswer, p.canDecline), (false, true));
    expect(PhoneCall.fromJson({...c, 'actions': 'answer'}).canAnswer, isFalse);
  });

  test('bozuk kayıt atlanır, başka olay yok sayılır', () {
    const ok = {'id': 'a', 'app': 'A', 'caller': '', 'silenced': true};
    for (final bad in [
      {...ok, 'id': ''},
      {...ok, 'id': 1},
      {...ok, 'caller': null},
      {...ok, 'silenced': 'evet'},
      const <String, Object?>{},
    ]) {
      expect(parseCallEvent('call.incoming', bad), isNull, reason: '$bad');
      expect(
        PhoneCall.listFromJson({
          'calls': [bad, ok],
        }).single.id,
        'a',
      );
    }
    expect(parseCallEvent('call.ended', {'id': 3}), isNull);
    expect(parseCallEvent('call.ended', null), isNull);
    expect(parseCallEvent('notification.posted', ok), isNull);
    expect(
      () => PhoneCall.listFromJson(const <String, Object?>{}),
      throwsA(isA<RcProtocolMismatchException>()),
    );
  });
}
