import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fake_admin.dart';
import 'fakes.dart';

void main() {
  testWidgets('boş durumda Türkçe başlık ve boş metin', (t) async {
    await t.pumpWidget(app(const DevicesScreen()));
    await settle(t);
    expect(find.text('Cihazlar'), findsOneWidget);
    expect(find.text('Henüz eşleşmiş cihaz yok'), findsOneWidget);
  });

  testWidgets("bulunanlarda bu PC'nin kendisi yok", (t) async {
    DiscoveredAgent found(String id, String name) => DiscoveredAgent(
      deviceId: id,
      name: name,
      host: '192.168.1.20',
      port: 47800,
      fingerprint: fp,
    );
    final discovery = FakeDiscovery([
      found('pc-1', 'Bu PC'),
      found('pc-2', 'Salon PC'),
    ]);
    await t.pumpWidget(
      app(const DevicesScreen(), discovery: discovery, admin: adminOf('pc-1')),
    );
    await settle(t);
    expect(find.text('Salon PC'), findsOneWidget);
    expect(find.text('Bu PC'), findsNothing);
  });

  testWidgets('yerel servis yoksa bulunanlar değişmez', (t) async {
    final discovery = FakeDiscovery([
      const DiscoveredAgent(
        deviceId: 'pc-1',
        name: 'Ofis PC',
        host: '192.168.1.20',
        port: 47800,
        fingerprint: fp,
      ),
    ]);
    await t.pumpWidget(app(const DevicesScreen(), discovery: discovery));
    await settle(t);
    expect(find.text('Ofis PC'), findsOneWidget);
  });

  testWidgets('shows paired and discovered sections', (t) async {
    final store = FakeStore([agent('pc-1', name: 'Ofis PC')]);
    final discovery = FakeDiscovery([
      const DiscoveredAgent(
        deviceId: 'pc-1',
        name: 'Ofis PC',
        host: '192.168.1.20',
        port: 47800,
        fingerprint: fp,
      ),
      const DiscoveredAgent(
        deviceId: 'pc-2',
        name: 'Salon PC',
        host: '192.168.1.30',
        port: 47800,
        fingerprint: fp,
      ),
    ]);
    await t.pumpWidget(
      app(const DevicesScreen(), store: store, discovery: discovery),
    );
    await settle(t);
    expect(find.text('Eşleşmiş cihazlar'), findsOneWidget);
    expect(find.text('Ağda bulunanlar'), findsOneWidget);
    expect(
      find.text('Ofis PC'),
      findsOneWidget,
    ); // ağda bulunanlarda tekrar görünmez
    expect(find.text('Salon PC'), findsOneWidget);

    await t.tap(find.text('Salon PC'));
    await settle(t);
    expect(find.byType(AddDeviceScreen), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '192.168.1.30'), findsOneWidget);
  });

  testWidgets(
    'eşleşmiş PC yeni IP ile bulunursa adres güncellenir (aynı parmak izi)',
    (t) async {
      final store = FakeStore([
        agent('pc-1', name: 'Ofis PC', host: '192.168.1.20'),
      ]);
      final discovery = FakeDiscovery([
        const DiscoveredAgent(
          deviceId: 'pc-1',
          name: 'Ofis PC',
          host: '192.168.1.99',
          port: 47801,
          fingerprint: fp,
        ),
      ]);
      await t.pumpWidget(
        app(const DevicesScreen(), store: store, discovery: discovery),
      );
      await settle(t);
      expect(store.agents.single.host, '192.168.1.99');
      expect(store.agents.single.port, 47801);
      expect(store.agents.single.token, 't-pc-1');
      // Eski adres (ör. Tailscale) unutulmaz: ek adres olarak kalır.
      expect(store.agents.single.altAddresses, [
        (host: '192.168.1.20', port: 47800),
      ]);
      expect(find.text('192.168.1.99:47801'), findsOneWidget);
    },
  );

  testWidgets('parmak izi farklıysa adres güncellenmez', (t) async {
    final store = FakeStore([
      agent('pc-1', name: 'Ofis PC', host: '192.168.1.20'),
    ]);
    final discovery = FakeDiscovery([
      DiscoveredAgent(
        deviceId: 'pc-1',
        name: 'Sahte PC',
        host: '192.168.1.66',
        port: 47800,
        fingerprint: 'cd' * 32,
      ),
    ]);
    await t.pumpWidget(
      app(const DevicesScreen(), store: store, discovery: discovery),
    );
    await settle(t);
    expect(store.agents.single.host, '192.168.1.20');
  });

  test('desteklenen tek dil Türkçe', () {
    expect(RcLocalizations.supportedLocales, [const Locale('tr')]);
  });

  test('tema istenen parlaklıkta Material 3', () {
    final dark = buildRcTheme(Brightness.dark);
    expect(dark.useMaterial3, isTrue);
    expect(dark.colorScheme.brightness, Brightness.dark);
    expect(
      buildRcTheme(Brightness.light).colorScheme.brightness,
      Brightness.light,
    );
  });
}
