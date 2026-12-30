import 'dart:async';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

void main() {
  test('dijital denge yolu: yalnız kendi olayı haber verir', () async {
    final events = StreamController<RcEvent>();
    final calls = <String>[];
    final c = BalanceChannel((m, p, _) async {
      calls.add('$m $p');
      return null;
    }, events.stream);
    await c.request('balance.get', const {}, const Duration(seconds: 1));
    expect(calls, ['balance.get {}']);
    final changed = expectLater(c.changes, emitsInOrder([null, emitsDone]));
    events
      ..add(const RcEvent('elevation.changed', <String, Object?>{}))
      ..add(const RcEvent('balance.changed', <String, Object?>{}));
    await events.close();
    await changed;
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
        'user': 'ismail',
        'userLimited': false,
        'limitedAccounts': ['kardes', 3],
        'adminAccounts': ['yonetici'],
      };
    }, const Stream<RcEvent>.empty());
    final st = await e.status();
    expect(st.accountRequired, isTrue);
    expect(st.withRemaining(Duration.zero).accountRequired, isTrue);
    expect(st.withRemaining(Duration.zero).parentPassword, isTrue);
    final n = st.withRemaining(Duration.zero).notice!;
    expect((n.user, n.userLimited), ('ismail', false));
    expect(
      [n.limited, n.admins],
      [
        ['kardes'],
        ['yonetici'],
      ],
    );
    expect(ElevationStatus.fromJson(const {'active': false}).notice, isNull);
    await e.begin(password: 'p', account: 'yonetici');
    await e.begin();
    expect(sent.skip(1), [
      {'account': 'yonetici', 'password': 'p'},
      <String, Object?>{},
    ]);
  });
}
