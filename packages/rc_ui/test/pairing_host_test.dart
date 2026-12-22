import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fake_admin.dart';
import 'fakes.dart';

const _title = 'Telefondaki kod ile aynı mı?';

RcEvent _pending([String name = 'Salon Tableti']) => RcEvent(
  'admin.pairing.sasPending',
  {'sas': '625120', 'clientName': name, 'platform': 'android'},
);

void main() {
  Future<(FakeAdmin, ProviderContainer)> open(WidgetTester t) async {
    final fake = FakeAdmin();
    await t.pumpWidget(
      app(
        const PairingHost(child: Scaffold(body: Text('başka sayfa'))),
        admin: fake,
      ),
    );
    await settle(t);
    return (
      fake,
      ProviderScope.containerOf(t.element(find.byType(PairingHost))),
    );
  }

  testWidgets('Bu cihaz açılmadan onay sorulur ve verilir', (t) async {
    final (fake, _) = await open(t);
    fake.events_.add(_pending());
    await t.pumpAndSettle();
    expect(find.text(_title), findsOneWidget);
    expect(find.text('625 120'), findsOneWidget);
    await t.tap(find.text('Onayla'));
    await t.pumpAndSettle();
    expect(fake.calls, contains('decide true'));
  });

  testWidgets('üstte başka sayfa açıkken de görünür', (t) async {
    final (fake, _) = await open(t);
    Navigator.of(t.element(find.text('başka sayfa'))).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const Scaffold(body: Text('uzak ekran')),
      ),
    );
    await t.pumpAndSettle();
    fake.events_.add(_pending());
    await t.pumpAndSettle();
    expect(find.text('uzak ekran'), findsOneWidget);
    await t.tap(find.text('Reddet'));
    await t.pumpAndSettle();
    expect(fake.calls, contains('decide false'));
    expect(find.text('uzak ekran'), findsOneWidget);
  });

  testWidgets('geri tuşu isteği yanıtsız bırakmaz', (t) async {
    final (fake, _) = await open(t);
    fake.events_.add(_pending());
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text(_title), findsOneWidget);
  });

  testWidgets('yeni istek eskisinin penceresinin yerini alır', (t) async {
    final (fake, _) = await open(t);
    fake.events_.add(_pending('Eski'));
    await t.pumpAndSettle();
    fake.events_.add(_pending('Yeni'));
    await t.pumpAndSettle();
    expect(find.text(_title), findsOneWidget);
    expect(find.textContaining('Yeni bağlanmak istiyor'), findsOneWidget);
    expect(fake.calls.where((c) => c.startsWith('decide')), isEmpty);
  });

  testWidgets('failed pencereyi ve açık kodu kapatır', (t) async {
    final (fake, c) = await open(t);
    await c.read(pairingOfferProvider.notifier).start();
    expect(c.read(pairingOfferProvider), isNotNull);
    fake.events_.add(_pending());
    await t.pumpAndSettle();
    fake.events_.add(
      const RcEvent('admin.pairing.failed', {'reason': 'cancelled'}),
    );
    await t.pumpAndSettle();
    expect(find.text(_title), findsNothing);
    expect(c.read(pairingOfferProvider), isNull);
    expect(find.text('Eşleştirme tamamlanamadı'), findsOneWidget);
  });
}
