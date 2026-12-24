import 'package:flutter_riverpod/flutter_riverpod.dart';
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
    expect(find.text('Ağda bulunanlar'), findsOneWidget);
    expect(
      find.text('Ofis PC'),
      findsOneWidget,
    ); // ağda bulunanlarda tekrar görünmez
    expect(find.text('Salon PC'), findsOneWidget);

    await t.tap(find.text('Eşleştir'));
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

  testWidgets('tür simgesi, durum ve kısayollar', (t) async {
    t.view.physicalSize = const Size(400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = FakeStore([
      agent('w', name: 'Ofis PC').copyWith(platform: 'windows'),
      agent('p', name: 'Telefon').copyWith(platform: 'android'),
      agent('x', name: 'Eski kayıt'),
    ]);
    await t.pumpWidget(
      app(
        const DevicesScreen(),
        store: store,
        prefs: const AppPrefs(lastDeviceId: 'p'),
        discovery: FakeDiscovery([
          const DiscoveredAgent(
            deviceId: 'w',
            name: 'Ofis PC',
            host: '192.168.1.20',
            port: 47800,
            fingerprint: fp,
          ),
        ]),
      ),
    );
    await settle(t);
    Finder inCard(String name, Finder f) =>
        find.descendant(of: find.widgetWithText(DeviceCard, name), matching: f);
    expect(inCard('Ofis PC', find.byIcon(Icons.computer)), findsOneWidget);
    expect(inCard('Telefon', find.byIcon(Icons.smartphone)), findsOneWidget);
    expect(
      inCard('Eski kayıt', find.byIcon(Icons.devices_other)),
      findsOneWidget,
    );
    expect(inCard('Ofis PC', find.text('Wi-Fi')), findsOneWidget);
    expect(inCard('Telefon', find.text('Ağda görünmüyor')), findsOneWidget);
    expect(find.byType(PopupMenuButton<void>), findsNothing);
    expect(find.byTooltip('Cihaz ekle'), findsOneWidget);

    final c = ProviderScope.containerOf(t.element(find.byType(DevicesScreen)));
    // Dar ekranda kısayollar son kullanılan cihazda.
    expect(find.text('Ekran'), findsOneWidget);
    for (final (label, s) in [
      ('Ekran', DeviceSection.screen),
      ('Dosyalar', DeviceSection.files),
    ]) {
      await t.tap(inCard('Telefon', find.text(label)));
      await t.pump();
      expect(c.read(navProvider).deviceId, 'p');
      expect(c.read(navProvider).section, s);
      c.read(navProvider.notifier).closeDevice();
      await t.pump();
    }
    // Ağda görünmeyen cihaz da açılır (VPN).
    await t.tap(find.text('Eski kayıt'));
    await t.pump();
    expect(c.read(navProvider).deviceId, 'x');
  });

  test('desteklenen tek dil Türkçe', () {
    expect(RcLocalizations.supportedLocales, [
      const Locale('en'),
      const Locale('tr'),
    ]);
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
