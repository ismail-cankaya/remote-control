import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

void main() {
  late FakeStore store;
  late FakePrefsStore prefs;
  late FakeFilePrefs files;

  Future<ProviderContainer> open(
    WidgetTester t, {
    List<PairedAgent>? agents,
    bool wide = false,
    SettingsSection section = SettingsSection.devices,
    String? deviceId = 'a',
    bool addresses = false,
    AppPrefs initial = const AppPrefs(),
  }) async {
    tall(t);
    store = FakeStore(
      agents ?? [agent('a', name: 'Ofis PC'), agent('b', name: 'Salon PC')],
    );
    prefs = FakePrefsStore();
    files = FakeFilePrefs();
    await t.pumpWidget(
      app(
        Scaffold(body: SettingsPage(wide: wide)),
        store: store,
        prefs: initial,
        prefsStore: prefs,
        filePrefs: files,
      ),
    );
    await settle(t);
    final c = ProviderScope.containerOf(t.element(find.byType(SettingsPage)));
    c
        .read(navProvider.notifier)
        .openSettings(section, deviceId: deviceId, addresses: addresses);
    await settle(t);
    return c;
  }

  Future<void> addAddress(
    WidgetTester t,
    String host, [
    String port = '',
  ]) async {
    await t.enterText(find.byKey(const Key('addressHost')), host);
    await t.enterText(find.byKey(const Key('addressPort')), port);
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Ekle'),
      ),
    );
    await settle(t);
  }

  testWidgets('dar: önce cihaz seçilir, geri listeye döner', (t) async {
    final c = await open(t, deviceId: null);
    expect(find.textContaining('192.168.'), findsNothing);
    await t.tap(find.text('Salon PC'));
    await settle(t);
    expect(find.text('Görünen ad'), findsOneWidget);
    expect(find.text('1 adres'), findsOneWidget);
    expect(find.textContaining('192.168.'), findsNothing);
    await t.tap(find.text('Adresler'));
    await settle(t);
    expect(find.text('Yeni adres'), findsOneWidget);
    c.read(navProvider.notifier).back();
    await settle(t);
    expect(find.text('Görünen ad'), findsOneWidget);
    c.read(navProvider.notifier).back();
    await settle(t);
    expect(find.text('Ofis PC'), findsOneWidget);
    expect(find.text('Görünen ad'), findsNothing);
  });

  testWidgets('geniş: cihazlar üstte, ilki açık', (t) async {
    await open(t, wide: true, deviceId: null);
    expect(find.byType(ChoiceChip), findsNWidgets(2));
    expect(
      t.widget<DeviceSettings>(find.byType(DeviceSettings)).agent.deviceId,
      'a',
    );
    await t.tap(find.widgetWithText(ChoiceChip, 'Salon PC'));
    await settle(t);
    expect(
      t.widget<DeviceSettings>(find.byType(DeviceSettings)).agent.deviceId,
      'b',
    );
  });

  testWidgets('geniş: adres sayfası kendi geri düğmesiyle döner', (t) async {
    await open(t, wide: true, deviceId: null);
    await t.tap(find.text('Adresler'));
    await settle(t);
    expect(find.byType(AddressSettings), findsOneWidget);
    await t.tap(find.byIcon(Icons.arrow_back));
    await settle(t);
    expect(find.byType(DeviceSettings), findsOneWidget);
  });

  testWidgets('hatalı adres ve port reddedilir; port boşsa 47800', (t) async {
    await open(t, addresses: true);
    await t.tap(find.text('Ekle'));
    await settle(t);
    for (final h in ['192.168.1.300', '', '1.2.3', 'a b', '1.2.3.4:80']) {
      await addAddress(t, h);
      expect(find.byType(AlertDialog), findsOneWidget, reason: h);
    }
    expect(find.text('Geçerli bir IP adresi ya da ad girin'), findsOneWidget);
    for (final p in ['0', '65536', 'x']) {
      await addAddress(t, '100.64.0.7', p);
      expect(find.text('Port 1 ile 65535 arasında olmalı'), findsOneWidget);
    }
    expect(store.agents.first.altAddresses, isEmpty);
    await addAddress(t, ' 100.64.0.7 ');
    expect(find.byType(AlertDialog), findsNothing);
    expect(store.agents.first.altAddresses, [
      (host: '100.64.0.7', port: 47800),
    ]);
    expect(find.text('100.64.0.7:47800'), findsOneWidget);
    expect(find.text('VPN'), findsOneWidget);
    expect(find.textContaining('Son kullanılan'), findsOneWidget);
  });

  testWidgets('altıncı adres eklenir; adres menüden silinir', (t) async {
    await open(
      t,
      addresses: true,
      agents: [
        agent('a').mergeAddresses([
          for (var i = 1; i <= 4; i++) (host: '10.0.0.$i', port: 47800),
        ]),
      ],
    );
    await t.tap(find.text('Ekle'));
    await settle(t);
    await addAddress(t, '100.64.0.7');
    expect(store.agents.first.addresses, hasLength(6));
    await t.tap(find.byTooltip('10.0.0.2:47800 için seçenekler'));
    await settle(t);
    await t.tap(find.text('Sil'));
    await settle(t);
    expect(store.agents.first.addresses, hasLength(5));
    expect(find.text('10.0.0.2:47800'), findsNothing);
  });

  testWidgets('adres adlandırılır, kopyalanır; tek adres silinemez', (t) async {
    final copied = <Object?>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') copied.add(call.arguments);
        return null;
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await open(t, addresses: true);
    final host = store.agents.first.addresses.first;
    final text = '${host.host}:${host.port}';
    Future<void> menu(String item, [String? name]) async {
      await t.tap(find.byTooltip('${name ?? text} için seçenekler'));
      await settle(t);
      await t.tap(find.text(item));
      await settle(t);
    }

    await t.tap(find.byTooltip('$text için seçenekler'));
    await settle(t);
    expect(find.text('Sil'), findsNothing);
    await t.tapAt(Offset.zero);
    await settle(t);
    await menu('Adlandır');
    await t.enterText(find.byType(TextField), ' Ev ');
    await t.pump();
    await t.tap(find.text('Kaydet'));
    await settle(t);
    expect(store.agents.first.addressNames, {host: 'Ev'});
    expect(find.text('Ev'), findsOneWidget);
    await menu('Kopyala', 'Ev');
    expect(copied, [
      {'text': text},
    ]);
    await t.tap(find.text('Ekle'));
    await settle(t);
    await t.enterText(find.byKey(const Key('addressName')), 'Tailscale');
    await addAddress(t, '100.64.0.7');
    expect(find.text('Tailscale'), findsOneWidget);
  });

  test('adres türü', () {
    for (final h in [
      '192.168.1.2',
      '10.1.1.1',
      '172.31.0.1',
      'ofis-pc',
      'pc.local',
    ]) {
      expect(addressKind(h), AddressKind.lan, reason: h);
    }
    for (final h in ['100.64.0.1', '100.127.9.9', 'PC.tail1.TS.net']) {
      expect(addressKind(h), AddressKind.vpn, reason: h);
    }
    for (final h in [
      '100.128.0.1',
      '172.32.0.1',
      '8.8.8.8',
      'ev.example.com',
    ]) {
      expect(addressKind(h), AddressKind.other, reason: h);
    }
  });

  testWidgets('görünen ad değişir; boş bırakılınca kendi adı', (t) async {
    await open(t);
    Future<void> rename(String name) async {
      await t.tap(find.text('Görünen ad'));
      await settle(t);
      await t.enterText(find.byType(TextField), name);
      await t.pump();
      await t.tap(find.text('Kaydet'));
      await settle(t);
    }

    await rename('Muhasebe');
    expect(store.agents.first.customName, 'Muhasebe');
    expect(find.text('Muhasebe'), findsNWidgets(2)); // başlık ve satır
    await rename('');
    expect(store.agents.first.customName, isNull);
    expect(find.text('Ofis PC'), findsNWidgets(2));
    await rename('Ofis PC'); // değişmedi: ad sabitlenmez
    expect(store.agents.first.customName, isNull);
  });

  testWidgets('cihaza özel kalite ve gizli dosyalar', (t) async {
    await open(t);
    await t.tap(find.text('Ekran kalitesi'));
    await settle(t);
    await t.tap(find.text('Düşük'));
    await settle(t);
    expect(prefs.last.deviceQuality, {'a': ScreenQuality.low});
    await t.tap(find.text('Ekran kalitesi'));
    await settle(t);
    await t.tap(
      find.descendant(
        of: find.byType(SimpleDialog),
        matching: find.text('Varsayılan'),
      ),
    );
    await settle(t);
    expect(prefs.last.deviceQuality, isEmpty);
    await t.tap(find.text('Gizli dosyaları göster'));
    await settle(t);
    expect(files.hidden, {'a': true});
  });

  testWidgets('kaldırma onay ister ve listeye döner', (t) async {
    final c = await open(
      t,
      initial: const AppPrefs(
        deviceQuality: {'a': ScreenQuality.low},
        pinnedApps: {
          'a': ['x'],
          'b': ['y'],
        },
      ),
    );
    await t.tap(find.text('Kaldır'));
    await settle(t);
    expect(find.textContaining('kaldırılsın mı?'), findsOneWidget);
    await t.tap(find.text('İptal'));
    await settle(t);
    expect(store.agents, hasLength(2));
    await t.tap(find.text('Kaldır'));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Kaldır').last);
    await settle(t);
    expect(store.agents.map((a) => a.deviceId), ['b']);
    expect(c.read(navProvider).settingsDeviceId, isNull);
    expect(find.text('Salon PC'), findsOneWidget);
    expect(prefs.last.deviceQuality, isEmpty);
    expect(prefs.last.pinnedApps, {
      'b': ['y'],
    });
  });

  group('Ekran ve kontrol', () {
    testWidgets('PC: tuş bilgisi var, dokunma yok', (t) async {
      await open(t, section: SettingsSection.screen, deviceId: null);
      expect(find.text('Sağ Ctrl'), findsOneWidget);
      expect(find.text('Dokunma şekli'), findsNothing);
      await t.tap(find.text('Yüksek'));
      await settle(t);
      expect(prefs.last.quality, ScreenQuality.high);
      await t.tap(find.text('Tam ekran başlat'));
      await settle(t);
      expect(prefs.last.startFullscreen, isTrue);
      await t.tap(find.text('Yayın bilgisini göster'));
      await settle(t);
      expect(prefs.last.showStats, isFalse);
    });
  });

  test('adres denetimi', () {
    for (final ok in ['192.168.1.20', 'ofis-pc', 'pc.tail1234.ts.net']) {
      expect(isValidHost(ok), isTrue, reason: ok);
    }
    for (final bad in [
      '',
      '256.1.1.1',
      '1.2.3.4.5',
      '-a',
      'a..b',
      'http://x',
    ]) {
      expect(isValidHost(bad), isFalse, reason: bad);
    }
  });
}
