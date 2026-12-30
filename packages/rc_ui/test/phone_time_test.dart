import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart'
    hide AllComputersPage, BalanceView, ChildPage, balanceProvider;

import 'fakes.dart';

/// Telefonda günlük süre (7.5.0).
void main() {
  final tel = agent('tel-1', name: 'Telefonum');
  final pc = agent('pc-1', name: 'Salon');

  Future<FakeAgentSession> open(WidgetTester t, {bool old = false}) async {
    tall(t);
    final s = FakeAgentSession(
      capabilities: caps(
        except: {Cap.balanceLimit},
        extra: {if (!old) Cap.balancePhone},
      ),
    );
    await t.pumpWidget(
      app(
        DeviceHarness(tel, section: DeviceSection.balance),
        store: FakeStore([tel, pc]),
        gateway: FakeGateway(sessions: [s]),
      ),
    );
    await settle(t);
    return s;
  }

  testWidgets('telefonun sayfası kalan süreyi gösterir, süre verir', (t) async {
    final s = await open(t);
    expect(find.text('25 dk kaldı'), findsOne);
    expect(find.text('08:00–21:00'), findsOne);
    expect(find.byType(DeviceChips), findsOne);
    await t.tap(find.text('15 dk ver'));
    await settle(t);
    expect(s.phoneTime.calls, ['give 15']);
    expect(find.text('Telefonum: 15 dk verildi'), findsOne);
  });

  testWidgets('eski telefonda güncelleme önerilir', (t) async {
    await open(t, old: true);
    expect(find.byType(PhoneLimitView), findsNothing);
    expect(find.textContaining('25 dk'), findsNothing);
  });

  test('istekler protokole çevrilir', () async {
    final sent = <(String, Map<String, Object?>)>[];
    Object? reply;
    final c = PhoneTimeClient(
      BalanceChannel((m, p, _) async {
        sent.add((m, p));
        return reply;
      }, const Stream.empty()),
    );
    reply = {
      'allowed': true,
      'access': true,
      'days': [60, 60, 60, 60, 60, 0, 0],
      'from': 0,
      'to': 0,
      'apps': ['a'],
      'today': 60,
      'used': 60,
      'left': 3540,
      'over': null,
      'free': false,
    };
    final s = await c.set(days: [1], from: 2, to: 3, apps: {'a'});
    expect(s.left, const Duration(minutes: 59));
    expect(sent.single.$1, 'balance.phone.set');
    expect(sent.single.$2, {
      'days': [1],
      'from': 2,
      'to': 3,
      'apps': ['a'],
    });
    reply = {
      'apps': [
        {'id': 'a', 'name': 'Ders'},
      ],
    };
    expect(await c.apps(), [(package: 'a', label: 'Ders')]);
    reply = 'x';
    await expectLater(c.get(), throwsA(isA<BalanceFormatError>()));
  });
}
