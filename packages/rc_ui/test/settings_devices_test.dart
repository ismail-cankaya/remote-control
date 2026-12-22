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
    c.read(navProvider.notifier).openSettings(section, deviceId: deviceId);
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
    await t.tap(find.text('Salon PC'));
    await settle(t);
    expect(find.text('Yeni adres'), findsOneWidget);
    c.read(navProvider.notifier).back();
    await settle(t);
    expect(find.text('Ofis PC'), findsOneWidget);
    expect(find.text('Yeni adres'), findsNothing);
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

  testWidgets('hatalı adres ve port reddedilir; port boşsa 47800', (t) async {
    await open(t);
    await t.tap(find.text('Ekle'));
    await settle(t);
    for (final h in ['192.168.1.300', '', '1.2.3', 'a b', '1.2.3.4:80']) {
      await addAddress(t, h);
      expect(find.byType(AlertDialog), findsOneWidget, reason: h);
    }
    expect(find.text('Geçerli bir IP adresi ya da ad girin'), findsOneWidget);
    for (final p in ['0', '65536', 'x']) {
      await addAddress(t, '100.64.0.7', p);
      expect(find.text('Port 1–65535 arasında olmalı'), findsOneWidget);
    }
    expect(store.agents.first.altAddresses, isEmpty);
    await addAddress(t, ' 100.64.0.7 ');
    expect(find.byType(AlertDialog), findsNothing);
    expect(store.agents.first.altAddresses, [
      (host: '100.64.0.7', port: 47800),
    ]);
    expect(find.text('100.64.0.7:47800'), findsOneWidget);
    expect(find.text('VPN'), findsOneWidget);
  });

  testWidgets('beş adresten sonra eklenemez; ek adres silinir', (t) async {
    await open(
      t,
      agents: [
        agent('a').mergeAddresses([
          for (var i = 1; i <= 4; i++) (host: '10.0.0.$i', port: 47800),
        ]),
      ],
    );
    expect(find.text('En çok 5 adres eklenebilir'), findsOneWidget);
    expect(
      t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Ekle')).enabled,
      isFalse,
    );
    // Birincil adres silinemez: silme düğmesi yalnız ek adreslerde.
    expect(find.byIcon(Icons.close), findsNWidgets(4));
    await t.tap(find.byTooltip('10.0.0.2:47800 adresini sil'));
    await settle(t);
    expect(store.agents.first.altAddresses, hasLength(3));
    expect(find.text('En çok 5 adres eklenebilir'), findsNothing);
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
