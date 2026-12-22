import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fake_admin.dart';
import 'fakes.dart' hide app;

void main() {
  late FakeDesktopShell shell;

  Future<void> open(
    WidgetTester t, {
    bool phone = false,
    bool serviceUp = true,
    String? folder = r'C:\Kayıt',
    void Function(FakeDesktopShell s)? setup,
  }) async {
    tall(t);
    shell = FakeDesktopShell();
    setup?.call(shell);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          pairedAgentStoreProvider.overrideWithValue(FakeStore()),
          agentDiscoveryProvider.overrideWithValue(FakeDiscovery()),
          if (!phone) desktopShellProvider.overrideWithValue(shell),
          folderPickerProvider.overrideWithValue((_) async => folder),
          clientDescriptionProvider.overrideWithValue(
            ClientDescription(
              name: 'x',
              platform: phone ? 'android' : 'windows',
              appVersion: '1',
            ),
          ),
          adminGatewayProvider.overrideWith((ref) async {
            if (!serviceUp) {
              throw const RcUnreachableException('127.0.0.1', 47801);
            }
            return FakeAdmin()
              ..settings_ = const AgentSettings(
                elevationMethod: ElevationMethod.password,
                appVersion: '9.8.7',
              );
          }),
        ],
        child: RcApp(
          home: Scaffold(body: SettingsPage(wide: !phone)),
        ),
      ),
    );
    await settle(t);
    ProviderScope.containerOf(t.element(find.byType(SettingsPage)))
        .read(navProvider.notifier)
        .openSettings(SettingsSection.about);
    await settle(t);
  }

  testWidgets('sürümler ve hizmet durumu', (t) async {
    await open(t);
    expect(find.text(rcAppVersion), findsOneWidget);
    expect(find.text('Çalışıyor'), findsOneWidget);
    expect(find.text('9.8.7'), findsOneWidget);
  });

  testWidgets('hizmet yoksa Çalışmıyor', (t) async {
    await open(t, serviceUp: false);
    expect(find.text('Çalışmıyor'), findsOneWidget);
    expect(find.text('9.8.7'), findsNothing);
  });

  testWidgets('telefonda günlük ve hizmet satırı yok', (t) async {
    await open(t, phone: true);
    expect(find.text('Yardım konuları'), findsOneWidget);
    expect(find.text('Tanılama günlüğü'), findsNothing);
    expect(find.text('Arka plan hizmeti'), findsNothing);
  });

  testWidgets('yardımda beş başlık', (t) async {
    await open(t);
    await t.tap(find.text('Yardım konuları'));
    await t.pumpAndSettle();
    for (final title in [
      'Eşleştirme',
      'Bağlantı sorunları',
      'Ekran ve klavye',
      'Dosyalar',
      'Telefon izinleri',
    ]) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
    await t.tap(find.byTooltip('Geri'));
    await t.pumpAndSettle();
    expect(find.byType(HelpPage), findsNothing);
  });

  testWidgets('lisanslarda Manrope var', (t) async {
    registerRcLicenses();
    await open(t);
    await t.tap(find.text('Açık kaynak lisansları'));
    await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Manrope').first,
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Manrope'), findsWidgets);
  });

  group('günlük', () {
    Future<void> export(WidgetTester t) async {
      await t.tap(find.text('Dışa aktar'));
      await settle(t);
    }

    testWidgets('kaydedilir ve klasörde gösterilir', (t) async {
      await open(t);
      await export(t);
      expect(
        shell.exported.single,
        matches(r'^C:\\Kayıt\\RemoteControl-gunluk-\d{8}-\d{6}\.zip$'),
      );
      expect(find.textContaining('Günlük kaydedildi'), findsOneWidget);
      expect(find.textContaining(shell.exported.single), findsOneWidget);
      await t.tap(find.text('Klasörde göster'));
      expect(shell.shown, shell.exported);
    });

    testWidgets('klasör seçilmezse ya da onay verilmezse sessiz', (t) async {
      await open(t, folder: null);
      await export(t);
      expect(shell.exported, isEmpty);
      await t.pumpWidget(const SizedBox());
      await open(t, setup: (s) => s.exportResult = LogExportResult.cancelled);
      await export(t);
      expect(shell.exported, hasLength(1));
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('hata bildirilir', (t) async {
      await open(t, setup: (s) => s.exportResult = LogExportResult.failed);
      await export(t);
      expect(find.textContaining('dışa aktarılamadı'), findsOneWidget);
    });

    testWidgets('kurulu değilse satır pasif', (t) async {
      await open(t, setup: (s) => s.canExport = false);
      expect(find.text('Kurulu sürümde kullanılabilir'), findsOneWidget);
      await export(t);
      expect(shell.exported, isEmpty);
    });
  });
}
