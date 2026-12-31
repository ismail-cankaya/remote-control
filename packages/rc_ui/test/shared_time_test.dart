import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

void main() {
  testWidgets('ortak süre yalnız kendi öteki bilgisayarlarınızla olur', (
    t,
  ) async {
    late List<BalancePeer> peers;
    await t.pumpWidget(
      app(
        Consumer(
          builder: (context, ref, _) {
            peers = const RcBalanceHost('pc-1').peers(ref);
            return const SizedBox();
          },
        ),
        store: FakeStore([
          agent('pc-1', name: 'Salon'),
          agent('pc-2', name: 'Oda'),
        ]),
      ),
    );
    await settle(t);
    // Masaüstü uygulaması değil: bu cihaz listede yoktur.
    expect([for (final p in peers) p.name], ['Oda']);
    expect(peers.single.host, const RcBalanceHost('pc-2'));
  });
}
