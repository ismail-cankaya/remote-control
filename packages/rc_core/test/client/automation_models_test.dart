import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

void main() {
  test('kural gidip gelir; tanınmayan tetik atlanır', () {
    const r = AutomationRule(
      id: 'a',
      enabled: false,
      trigger: AutomationTrigger.left,
      action: AutomationAction.lock,
      clientId: 'c1',
      minutes: 5,
    );
    for (final x in const [
      AutomationRule(
        id: 't',
        trigger: AutomationTrigger.time,
        action: AutomationAction.shutdown,
        time: '23:30',
        days: [1, 7],
      ),
      AutomationRule(
        id: 'p',
        trigger: AutomationTrigger.battery,
        action: AutomationAction.sleep,
        percent: 20,
      ),
    ]) {
      expect(AutomationRule.fromJson(x.toJson())!.toJson(), x.toJson());
      expect(
        x.copyWith(enabled: false).toJson()['trigger'],
        x.toJson()['trigger'],
      );
    }
    final all = Automations.fromResult({
      'battery': true,
      'shutdownAt': '2026-12-23T20:30:00Z',
      'rules': [
        r.toJson(),
        {
          'id': 'b',
          'enabled': true,
          'trigger': {'kind': 'moon'},
          'action': 'lock',
        },
      ],
      'presence': {'c1': 'away', 'c2': 'x'},
    });
    expect(all.battery, isTrue);
    expect(all.shutdownAt, DateTime.utc(2026, 12, 23, 20, 30));
    expect(all.rules.single.toJson(), r.toJson());
    expect(all.presence, {
      'c1': DevicePresence.away,
      'c2': DevicePresence.unknown,
    });
    expect(
      () => Automations.fromResult(const {}),
      throwsA(isA<RcProtocolMismatchException>()),
    );
  });

  test('geçmiş', () {
    final h = AutomationEntry.listFromResult({
      'entries': [
        {
          'at': '2026-12-23T10:00:00Z',
          'trigger': {'kind': 'battery', 'percent': 20},
          'action': 'sleep',
          'error': 'failed',
        },
        {
          'at': 'bozuk',
          'trigger': {'kind': 'battery'},
          'action': 'sleep',
        },
        {
          'at': '2026-12-23T09:00:00Z',
          'trigger': {'kind': 'moon'},
          'action': 'sleep',
        },
      ],
    });
    expect(h.single.error, 'failed');
    expect(h.single.rule.percent, 20);
    expect(h.single.at, DateTime.utc(2026, 12, 23, 10));
  });
}
