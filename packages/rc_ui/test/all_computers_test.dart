import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/screens/balance/all_computers.dart';

import 'fakes.dart';

/// Her bilgisayarın kendi oturumu; olmayana ulaşılamaz.
class _Gateway extends FakeGateway {
  _Gateway(this.byId);
  final Map<String, FakeAgentSession> byId;

  @override
  Future<AgentSession> open(PairedAgent a) async =>
      byId[a.deviceId] ?? (throw const RcConnectionClosedException());
}

BalanceAccount account(
  String name,
  int minutes, {
  bool kid = false,
  String? profile,
  bool private = false,
}) => BalanceAccount(
  sid: 's-$name',
  name: name,
  day: '2026-01-05',
  used: Duration(minutes: minutes),
  kid: kid,
  profile: profile,
  private: private,
);

FakeAgentSession session(List<BalanceAccount> accounts, {bool can = true}) =>
    FakeAgentSession(
      capabilities: caps(
        extra: {if (can) Cap.balanceLimit, Cap.adminElevation},
      ),
    )..balance = (FakeBalance()..accounts = accounts);

void main() {
  test('toplam aynı adla ve birden çok bilgisayarda', () {
    final t = balanceTotals([
      BalanceList([
        account('Ali', 50, kid: true),
        account(r'EV\ali', 30, profile: 's-Ali'),
        account('Işıl', 5, kid: true),
        account('Ayşe', 20, kid: true),
      ]),
      BalanceList([
        account('ALİ ', 25, kid: true),
        account('ışıl', 5, kid: true),
        account('Ayşe', 40, kid: true, private: true),
        account('yonetici', 90),
      ]),
    ]);
    expect(t, {
      'Ali': (const Duration(minutes: 75), 2),
      'Işıl': (const Duration(minutes: 10), 2),
    });
  });

  testWidgets('iki bilgisayarın özeti; ulaşılamayan yazılır', (t) async {
    tall(t);
    await t.pumpWidget(
      app(
        const AllComputersPage(),
        store: FakeStore([
          agent('pc-1', name: 'Salon'),
          agent('pc-2', name: 'Oda'),
          agent('pc-3', name: 'Eski'),
          agent('pc-4', name: 'Kapalı'),
        ]),
        gateway: _Gateway({
          'pc-1': session([account('Ali', 50, kid: true)]),
          'pc-2': session([account('Ali', 25, kid: true)]),
          'pc-3': session(const [], can: false),
        }),
      ),
    );
    await settle(t);
    expect(find.text('2 bilgisayarda'), findsOne);
    expect(find.text('1 sa 15 dk'), findsOne);
    expect(find.text('50 dk'), findsOne);
    expect(find.text('25 dk'), findsOne);
    expect(find.text('Ulaşılamadı'), findsOne);
    expect(
      find.text(lookupRcLocalizations(const Locale('tr')).balanceUnsupported),
      findsOne,
    );
    expect(find.textContaining('toplam eksik olabilir'), findsOne);
  });

  for (final (n, m) in [(1, findsNothing), (2, findsOne)]) {
    testWidgets('$n bilgisayarda özet satırı', (t) async {
      tall(t);
      await t.pumpWidget(
        app(
          const DevicesScreen(),
          store: FakeStore([
            for (var i = 0; i < n; i++) agent('pc-$i', name: 'PC $i'),
          ]),
        ),
      );
      await settle(t);
      expect(find.text('Bütün bilgisayarlarda bugün'), m);
    });
  }
}
