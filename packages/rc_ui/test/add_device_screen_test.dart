import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

Future<void> fill(
  WidgetTester t, {
  String host = '192.168.1.20',
  String port = '47800',
  String code = '123456',
}) async {
  await t.enterText(find.byKey(const Key('host')), host);
  await t.enterText(find.byKey(const Key('port')), port);
  await t.enterText(find.byKey(const Key('code')), code);
  await t.tap(find.text('Bağlan'));
  await settle(t);
}

void main() {
  testWidgets('manual add validates port and 6-digit code', (t) async {
    final gw = FakeGateway();
    await t.pumpWidget(app(const AddDeviceScreen(), gateway: gw));
    await settle(t);
    for (final p in ['0', '70000']) {
      await fill(t, port: p);
      expect(find.text('Port 1 ile 65535 arasında olmalı'), findsOneWidget);
    }
    await fill(t, code: '12a456');
    expect(find.text('Kod 6 haneli olmalı'), findsOneWidget);
    await fill(t, host: '');
    expect(find.text('Adres gerekli'), findsOneWidget);
    expect(gw.sasCalls, isEmpty);
  });

  testWidgets('qr button hidden without scanner', (t) async {
    await t.pumpWidget(app(const AddDeviceScreen()));
    await settle(t);
    expect(find.text('QR kodu tara'), findsNothing);

    await t.pumpWidget(app(AddDeviceScreen(qrScanner: (_) async => null)));
    await settle(t);
    expect(find.text('QR kodu tara'), findsOneWidget);
  });

  testWidgets('geçerli form SAS penceresini açar ve eşleşen cihazı kaydeder', (
    t,
  ) async {
    final store = FakeStore();
    final gw = FakeGateway(
      sas: FakeSasSession('042684', result: agent('pc-9')),
    );
    await t.pumpWidget(app(const DevicesScreen(), store: store, gateway: gw));
    await settle(t);
    await t.tap(find.byTooltip('Cihaz ekle'));
    await settle(t);
    await fill(t);
    expect(gw.sasCalls, ['192.168.1.20:47800/123456']);
    expect(find.text('042 684'), findsOneWidget);
    await t.tap(find.text('Kodlar aynı'));
    await settle(t);
    expect(store.agents.single.deviceId, 'pc-9');
    expect(find.byType(DevicesScreen), findsOneWidget);
  });
}
