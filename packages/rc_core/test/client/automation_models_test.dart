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
    final all = Automations.fromResult({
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
}
