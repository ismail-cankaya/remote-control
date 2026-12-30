import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fake_admin.dart';
import 'fakes.dart' hide app;

Widget app({required Future<AdminGateway> Function() connect}) => ProviderScope(
  overrides: [
    adminGatewayProvider.overrideWith((ref) => connect()),
    pairedAgentStoreProvider.overrideWithValue(FakeStore()),
    agentDiscoveryProvider.overrideWithValue(FakeDiscovery()),
  ],
  child: const RcApp(
    home: PairingHost(
      child: Scaffold(body: SingleChildScrollView(child: ThisDeviceScreen())),
    ),
  ),
);

void main() {
  testWidgets('service unavailable shows retry', (t) async {
    var attempts = 0;
    final fake = FakeAdmin();
    await t.pumpWidget(
      app(
        connect: () async {
          attempts++;
          if (attempts == 1) {
            throw const RcUnreachableException('127.0.0.1', 47801);
          }
          return fake;
        },
      ),
    );
    await t.pumpAndSettle();
    expect(
      find.textContaining('Arka plan servisine bağlanılamadı'),
      findsOneWidget,
    );
    await t.tap(find.text('Yeniden dene'));
    await t.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Yeni cihaz eşleştir'), findsOneWidget);
  });

  testWidgets('start pairing shows code, QR and countdown', (t) async {
    final fake = FakeAdmin();
    await t.pumpWidget(app(connect: () async => fake));
    await t.pumpAndSettle();
    await t.tap(find.text('Yeni cihaz eşleştir'));
    await t.pumpAndSettle();
    expect(fake.calls, contains('start'));
    expect(find.text('042 684'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(
      find.textContaining(RegExp(r'Kalan süre: 4:5\d|Kalan süre: 5:00')),
      findsOneWidget,
    );
    await t.tap(find.text('Eşleştirmeyi durdur'));
    await t.pumpAndSettle();
    expect(fake.calls, contains('cancel'));
    expect(find.text('042 684'), findsNothing);
  });

  Future<FakeAdmin> pendingSas(WidgetTester t) async {
    final fake = FakeAdmin();
    await t.pumpWidget(app(connect: () async => fake));
    await t.pumpAndSettle();
    await t.tap(find.text('Yeni cihaz eşleştir'));
    await t.pumpAndSettle();
    fake.events_.add(
      const RcEvent('admin.pairing.sasPending', {
        'sas': '625120',
        'clientName': 'Salon Tableti',
        'platform': 'android',
      }),
    );
    await t.pumpAndSettle();
    expect(find.text('Telefondaki kod ile aynı mı?'), findsOneWidget);
    expect(find.text('625 120'), findsOneWidget);
    expect(find.textContaining('Salon Tableti'), findsOneWidget);
    return fake;
  }

  testWidgets('sasPending opens dialog; approve calls decide(true)', (t) async {
    final fake = await pendingSas(t);
    await t.tap(find.text('Onayla'));
    await t.pumpAndSettle();
    expect(fake.calls, contains('decide true'));
    fake.events_.add(
      const RcEvent('admin.pairing.completed', {
        'clientId': 'c2',
        'name': 'Salon Tableti',
      }),
    );
    await t.pumpAndSettle();
    expect(find.text('Salon Tableti eşleştirildi'), findsOneWidget);
    expect(
      fake.calls.where((c) => c == 'list').length,
      greaterThanOrEqualTo(2),
    ); // liste yenilendi
  });

  testWidgets('reject calls decide(false)', (t) async {
    final fake = await pendingSas(t);
    await t.tap(find.text('Reddet'));
    await t.pumpAndSettle();
    expect(fake.calls, contains('decide false'));
    expect(find.text('Telefondaki kod ile aynı mı?'), findsNothing);
  });

  testWidgets('telefon vazgeçerse (failed) SAS penceresi kapanır', (t) async {
    final fake = await pendingSas(t);
    fake.events_.add(
      const RcEvent('admin.pairing.failed', {'reason': 'cancelled'}),
    );
    await t.pumpAndSettle();
    expect(find.text('Telefondaki kod ile aynı mı?'), findsNothing);
    expect(find.text('Eşleştirme tamamlanamadı'), findsOneWidget);
  });

  testWidgets('yalnız durum, eşleştirme ve erişim ayarları; anahtar yok', (
    t,
  ) async {
    await t.pumpWidget(app(connect: () async => FakeAdmin()));
    await t.pumpAndSettle();
    expect(find.text('Arka plan hizmeti çalışıyor'), findsOneWidget);
    expect(find.text('1 eşleşmiş kumanda'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
    expect(find.byType(RadioGroup<ElevationMethod>), findsNothing);
    expect(find.text('İptal et'), findsNothing);
    await t.tap(find.text('Erişim ayarları'));
    await t.pumpAndSettle();
    final nav = ProviderScope.containerOf(
      t.element(find.byType(ThisDeviceScreen)),
    ).read(navProvider);
    expect(nav.page, RcPage.settings);
    expect(nav.settings, SettingsSection.access);
  });
}
