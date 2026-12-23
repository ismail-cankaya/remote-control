import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

void main() {
  late FakeStore store;
  late FakePrefsStore prefs;
  String? picked;

  Future<ProviderContainer> open(
    WidgetTester t,
    SettingsSection section, {
    String platform = 'windows',
    List<String> addresses = const ['192.168.1.20'],
    int? port,
  }) async {
    tall(t);
    store = FakeStore();
    prefs = FakePrefsStore();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          pairedAgentStoreProvider.overrideWithValue(store),
          agentDiscoveryProvider.overrideWithValue(FakeDiscovery()),
          appPrefsStoreProvider.overrideWithValue(prefs),
          folderPickerProvider.overrideWithValue((_) async => picked),
          localAddressesProvider.overrideWith((ref) async => addresses),
          localPortProvider.overrideWith((ref) async => port),
          clientDescriptionProvider.overrideWithValue(
            ClientDescription(
              name: 'Ev PC',
              platform: platform,
              appVersion: '1',
            ),
          ),
        ],
        child: const RcApp(home: Scaffold(body: SettingsPage(wide: false))),
      ),
    );
    await settle(t);
    final c = ProviderScope.containerOf(t.element(find.byType(SettingsPage)));
    c.read(navProvider.notifier).openSettings(section);
    await settle(t);
    return c;
  }

  testWidgets('ad, açılış sayfası ve sıralama kaydedilir', (t) async {
    await open(t, SettingsSection.app);
    expect(find.text('Ev PC'), findsOneWidget);
    await t.tap(find.text('Bu kumandanın adı'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'Salon');
    await t.pump();
    await t.tap(find.text('Kaydet'));
    await settle(t);
    expect(store.name, 'Salon');
    expect(find.text('Salon'), findsOneWidget);

    await t.tap(find.text('Son cihaz'));
    await settle(t);
    expect(prefs.last.startPage, StartPage.lastDevice);
    await t.tap(find.text('Tarihe göre'));
    await settle(t);
    expect(prefs.last.fileSort, FileSort.date);
  });

  testWidgets('indirme klasörü yalnız PC\'de; seçilir ve geri alınır', (
    t,
  ) async {
    await open(t, SettingsSection.app);
    picked = null; // vazgeçildi
    await t.tap(find.text('İndirme klasörü'));
    await settle(t);
    expect(prefs.writes, isEmpty);
    picked = r'D:\İnenler';
    await t.tap(find.text('İndirme klasörü'));
    await settle(t);
    expect(prefs.last.downloadDir, r'D:\İnenler');
    expect(find.text(r'D:\İnenler'), findsOneWidget);
    await t.tap(find.text('Geri al'));
    await settle(t);
    expect(prefs.last.downloadDir, isNull);
    expect(find.text('İndirilenler'), findsOneWidget);
  });

  testWidgets('telefonda indirme klasörü yok', (t) async {
    await open(t, SettingsSection.app, platform: 'android');
    expect(find.text('İndirme klasörü'), findsNothing);
  });

  testWidgets('Bağlantı: anahtarlar kaydedilir; mobil veri yalnız telefonda', (
    t,
  ) async {
    await open(t, SettingsSection.connection);
    expect(find.text('Mobil veride sor'), findsNothing);
    await t.tap(find.text('Otomatik yeniden bağlan'));
    await settle(t);
    expect(prefs.last.autoReconnect, isFalse);
    await t.tap(find.text('Ağdaki cihazları bul'));
    await settle(t);
    expect(prefs.last.discovery, isFalse);
    expect(find.text('192.168.1.20'), findsOneWidget);
    expect(find.text('Port'), findsNothing);
  });

  testWidgets('telefon: mobil veri anahtarı, port, adres yok', (t) async {
    await open(
      t,
      SettingsSection.connection,
      platform: 'android',
      addresses: const [],
      port: 47800,
    );
    expect(find.text('47800'), findsOneWidget);
    expect(find.text('Ağ bağlantısı yok'), findsOneWidget);
    await t.tap(find.text('Mobil veride sor'));
    await settle(t);
    expect(prefs.last.askOnMobileData, isFalse);
  });

  testWidgets('Ekran ve kontrol: kısayol tuşları yalnız telefonda', (t) async {
    await open(t, SettingsSection.screen);
    expect(find.text('Kısayol tuşlarını göster'), findsNothing);
    await open(t, SettingsSection.screen, platform: 'android');
    await t.tap(find.text('Kısayol tuşlarını göster'));
    await settle(t);
    expect(prefs.last.showKeysBar, isFalse);
  });

  test('kullanılabilir adresler', () {
    expect(
      usableAddresses([
        '127.0.0.1',
        '169.254.3.4',
        '10.0.0.2',
        '10.0.0.2',
        '100.64.0.7',
      ]),
      ['10.0.0.2', '100.64.0.7'],
    );
  });
}
