import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_desktop/app.dart';
import 'package:rc_desktop/download_sink_windows.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fake_admin.dart';

class _Store implements PairedAgentStore {
  @override
  Future<List<PairedAgent>> load() async => [...agents];
  @override
  Future<void> save(List<PairedAgent> agents) async {}
  _Store([this.agents = const []]);
  final List<PairedAgent> agents;
  @override
  Future<String> clientId() async => 'c';
  @override
  Future<String?> clientName() async => null;
  @override
  Future<void> setClientName(String name) async {}
}

/// Bağlanamayan kapı: panelin uygulamada açıldığını hata ekranıyla gösterir.
class _OfflineGateway implements AgentGateway {
  @override
  Future<AgentSession> openBluetooth(PairedAgent a, int port) =>
      throw UnimplementedError();

  @override
  Future<bool> reachable(PairedAgent a) async => false;

  @override
  Future<AgentSession> open(PairedAgent a) async =>
      throw RcUnreachableException(a.host, a.port);
  @override
  Future<SasSession> beginSas({
    required String host,
    required int port,
    required String code,
  }) => throw UnimplementedError();
  @override
  Future<PairedAgent> pairWithQr(String uri) => throw UnimplementedError();
}

const _pc = PairedAgent(
  deviceId: 'pc-1',
  name: 'Çalışma Masası PC',
  host: '192.168.1.20',
  port: 47800,
  fingerprint: 'aa',
  token: 't',
);

class _Discovery implements AgentDiscovery {
  @override
  Stream<List<DiscoveredAgent>> watch() => Stream.value(const []);
}

void _wide(WidgetTester t) {
  t.view.physicalSize = const Size(1280, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

/// Yan menüdeki satır.
Finder _menu(String label) => find.descendant(
  of: find.byKey(const Key('sideMenu')),
  matching: find.text(label),
);

void main() {
  testWidgets('kayıtlı mod ve tema ilk karede uygulanır', (t) async {
    _wide(t);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          initialAppPrefsProvider.overrideWithValue(
            const AppPrefs(mode: ThemeMode.dark, theme: RcThemeId.forest),
          ),
          pairedAgentStoreProvider.overrideWithValue(_Store()),
          agentDiscoveryProvider.overrideWithValue(_Discovery()),
        ],
        child: const RcDesktopApp(),
      ),
    );
    expect(
      t.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    expect(
      Theme.of(t.element(find.byType(Scaffold).first)).scaffoldBackgroundColor,
      rcPalette(RcThemeId.forest, Brightness.dark).ground,
    );
  });

  testWidgets(
    "uygulama Cihazlar ekranıyla açılır, Ayarlar'daki Bu cihaz'a geçilir",
    (t) async {
      _wide(t);
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            pairedAgentStoreProvider.overrideWithValue(_Store()),
            agentDiscoveryProvider.overrideWithValue(_Discovery()),
            adminGatewayProvider.overrideWith(
              (ref) => throw const RcUnreachableException('127.0.0.1', 47801),
            ),
          ],
          child: const RcDesktopApp(),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Henüz eşleşmiş cihaz yok'), findsOneWidget);
      await t.tap(_menu('Ayarlar'));
      await t.pumpAndSettle();
      expect(
        find.textContaining('Arka plan servisine bağlanılamadı'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'sekme değişince eşleştirme kaybolmaz; SAS onayı Cihazlar sekmesindeyken de sorulur',
    (t) async {
      _wide(t);
      final fake = FakeAdmin();
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            pairedAgentStoreProvider.overrideWithValue(_Store()),
            agentDiscoveryProvider.overrideWithValue(_Discovery()),
            adminGatewayProvider.overrideWith((ref) async => fake),
          ],
          child: const RcDesktopApp(),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(_menu('Ayarlar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Yeni cihaz eşleştir'));
      await t.pumpAndSettle();
      expect(find.text('042 684'), findsOneWidget);

      await t.tap(_menu('Tüm cihazlar'));
      await t.pumpAndSettle();
      fake.events_.add(
        const RcEvent('admin.pairing.sasPending', {
          'sas': '625120',
          'clientName': 'Tablet',
          'platform': 'android',
        }),
      );
      await t.pumpAndSettle();
      expect(find.text('Telefondaki kod ile aynı mı?'), findsOneWidget);
      await t.tap(find.text('Reddet'));
      await t.pumpAndSettle();
      expect(fake.calls, contains('decide false'));

      await t.tap(_menu('Ayarlar'));
      await t.pumpAndSettle();
      expect(find.text('042 684'), findsOneWidget); // oturum hâlâ açık
    },
  );

  testWidgets('erişim ayarlarında yönetici onayı yöntemi değiştirilir', (
    t,
  ) async {
    _wide(t);
    final fake = FakeAdmin();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          pairedAgentStoreProvider.overrideWithValue(_Store()),
          agentDiscoveryProvider.overrideWithValue(_Discovery()),
          adminGatewayProvider.overrideWith((ref) async => fake),
        ],
        child: const RcDesktopApp(),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(_menu('Ayarlar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Erişim ayarları'));
    await t.pumpAndSettle();
    expect(find.text('Yönetici kontrolü onayı'), findsOneWidget);
    await t.tap(find.text("PC'de onay"));
    await t.pumpAndSettle();
    expect(fake.calls, contains('elevation prompt'));
  });

  testWidgets('eşleşmiş cihaza dokununca panel açılır', (t) async {
    _wide(t);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          pairedAgentStoreProvider.overrideWithValue(_Store([_pc])),
          agentDiscoveryProvider.overrideWithValue(_Discovery()),
          agentGatewayProvider.overrideWithValue(_OfflineGateway()),
          adminGatewayProvider.overrideWith(
            (ref) => throw const RcUnreachableException('127.0.0.1', 47801),
          ),
        ],
        child: const RcDesktopApp(),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(_menu('Çalışma Masası PC'));
    await t.pumpAndSettle();
    expect(find.byType(DevicePage), findsOneWidget);
    expect(find.textContaining('Cihaza ulaşılamadı'), findsOneWidget);
    expect(find.text('Yeniden bağlan'), findsOneWidget);
  });

  test('rc_core bağlı: protokol sürümü 1', () {
    expect(kProtocolVersion, 1);
  });

  test('uygulama indirme hedefini Windows İndirilenler olarak verir', () {
    final c = ProviderContainer(overrides: desktopOverrides);
    addTearDown(c.dispose);
    expect(c.read(downloadSinkProvider), isA<WindowsDownloadSink>());
  });
}
