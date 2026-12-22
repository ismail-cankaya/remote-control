import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fake_admin.dart';

Widget app({required Future<AdminGateway> Function() connect}) => ProviderScope(
  overrides: [adminGatewayProvider.overrideWith((ref) => connect())],
  child: MaterialApp(
    locale: const Locale('tr'),
    localizationsDelegates: RcLocalizations.localizationsDelegates,
    supportedLocales: RcLocalizations.supportedLocales,
    home: const PairingHost(child: Scaffold(body: ThisDeviceScreen())),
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

  testWidgets('revoke asks confirmation then calls revoke', (t) async {
    final fake = FakeAdmin();
    await t.pumpWidget(app(connect: () async => fake));
    await t.pumpAndSettle();
    expect(find.text('Çağrı Telefonu'), findsOneWidget);
    await t.tap(find.text('İptal et'));
    await t.pumpAndSettle();
    expect(fake.calls, isNot(contains('revoke c1')));
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('İptal et'),
      ),
    );
    await t.pumpAndSettle();
    expect(fake.calls, contains('revoke c1'));
    expect(find.text('Çağrı Telefonu'), findsNothing);
  });

  testWidgets('elevation method shown and changed', (t) async {
    final fake = FakeAdmin();
    await t.pumpWidget(app(connect: () async => fake));
    await t.pumpAndSettle();
    expect(find.text('Yönetici kontrolü onayı'), findsOneWidget);
    final pw = find.widgetWithText(
      RadioListTile<ElevationMethod>,
      'Windows parolası',
    );
    final pr = find.widgetWithText(
      RadioListTile<ElevationMethod>,
      "PC'de onay",
    );
    expect(pw, findsOneWidget);
    expect(pr, findsOneWidget);
    expect(
      t
          .widget<RadioGroup<ElevationMethod>>(
            find.byType(RadioGroup<ElevationMethod>),
          )
          .groupValue,
      ElevationMethod.password,
    );
    await t.tap(pr);
    await t.pumpAndSettle();
    expect(fake.calls, contains('elevation prompt'));
    expect(
      t
          .widget<RadioGroup<ElevationMethod>>(
            find.byType(RadioGroup<ElevationMethod>),
          )
          .groupValue,
      ElevationMethod.prompt,
    );
  });

  testWidgets('elevation method reverts on error', (t) async {
    final fake = FakeAdmin()
      ..setError = const RcRemoteException('internal', 'disk dolu');
    await t.pumpWidget(app(connect: () async => fake));
    await t.pumpAndSettle();
    await t.tap(find.text("PC'de onay"));
    await t.pumpAndSettle();
    expect(
      t
          .widget<RadioGroup<ElevationMethod>>(
            find.byType(RadioGroup<ElevationMethod>),
          )
          .groupValue,
      ElevationMethod.password,
    );
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('hidden when gateway returns null', (t) async {
    final fake = FakeAdmin()..settings_ = null;
    await t.pumpWidget(app(connect: () async => fake));
    await t.pumpAndSettle();
    expect(find.text('Yönetici kontrolü onayı'), findsNothing);
    expect(find.byType(RadioGroup<ElevationMethod>), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);
  });

  testWidgets('hidden indicator permission defaults off and toggles', (
    t,
  ) async {
    final fake = FakeAdmin();
    await t.pumpWidget(app(connect: () async => fake));
    await t.pumpAndSettle();
    final sw = find.widgetWithText(
      SwitchListTile,
      'Yönetici bağlantısında göstergeyi gizlemeye izin ver',
    );
    expect(sw, findsOneWidget);
    expect(t.widget<SwitchListTile>(sw).value, isFalse);
    await t.tap(sw);
    await t.pumpAndSettle();
    expect(fake.calls, contains('hidden true'));
    expect(t.widget<SwitchListTile>(sw).value, isTrue);
  });

  testWidgets('hidden indicator permission reverts on error', (t) async {
    final fake = FakeAdmin()
      ..setError = const RcRemoteException('internal', 'disk dolu');
    await t.pumpWidget(app(connect: () async => fake));
    await t.pumpAndSettle();
    final sw = find.widgetWithText(
      SwitchListTile,
      'Yönetici bağlantısında göstergeyi gizlemeye izin ver',
    );
    await t.tap(sw);
    await t.pumpAndSettle();
    expect(t.widget<SwitchListTile>(sw).value, isFalse);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('uzaktan Ctrl+Alt+Del izni kapalı başlar ve kaydedilir', (
    t,
  ) async {
    final fake = FakeAdmin();
    await t.pumpWidget(app(connect: () async => fake));
    await t.pumpAndSettle();
    final sw = find.widgetWithText(
      SwitchListTile,
      "Uzaktan Ctrl+Alt+Del'e izin ver",
    );
    await t.ensureVisible(sw);
    await t.pumpAndSettle();
    expect(t.widget<SwitchListTile>(sw).value, isFalse);
    await t.tap(sw);
    await t.pumpAndSettle();
    expect(fake.calls, contains('sas true'));
    expect(t.widget<SwitchListTile>(sw).value, isTrue);
    fake.setError = const RcRemoteException('internal', 'disk dolu');
    await t.tap(sw);
    await t.pumpAndSettle();
    expect(t.widget<SwitchListTile>(sw).value, isTrue);
    expect(find.byType(SnackBar), findsOneWidget);
  });
}
