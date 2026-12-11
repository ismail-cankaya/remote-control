import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_desktop/this_device/admin_gateway.dart';
import 'package:rc_desktop/this_device/this_device_screen.dart';
import 'package:rc_ui/rc_ui.dart';

class FakeAdmin implements AdminGateway {
  final calls = <String>[];
  final events_ = StreamController<RcEvent>.broadcast();
  var clients = [
    PairedClient(
      clientId: 'c1',
      name: 'Çağrı Telefonu',
      platform: 'android',
      pairedAt: DateTime.utc(2026, 12, 11, 9),
      lastSeenAt: DateTime.utc(2026, 12, 11, 10),
    ),
  ];

  @override
  Stream<RcEvent> get events => events_.stream;
  @override
  Future<PairingOffer> startPairing() async {
    calls.add('start');
    return PairingOffer(
      code: '042684',
      qrUri: 'rcontrol://pair?v=1&host=1.2.3.4',
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
    );
  }

  @override
  Future<void> cancelPairing() async => calls.add('cancel');
  @override
  Future<void> decide(bool approve) async => calls.add('decide $approve');
  @override
  Future<List<PairedClient>> listDevices() async {
    calls.add('list');
    return clients;
  }

  @override
  Future<void> revoke(String clientId) async {
    calls.add('revoke $clientId');
    clients = [];
  }
}

Widget app({required Future<AdminGateway> Function() connect}) => ProviderScope(
  overrides: [adminGatewayProvider.overrideWith((ref) => connect())],
  child: MaterialApp(
    locale: const Locale('tr'),
    localizationsDelegates: RcLocalizations.localizationsDelegates,
    supportedLocales: RcLocalizations.supportedLocales,
    home: const Scaffold(body: ThisDeviceScreen()),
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
      find.text('Servis çalışmıyor veya bu kullanıcının yetkisi yok'),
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
}
