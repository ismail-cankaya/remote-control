import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart' hide app;

/// Ayarlar → oyun kolu sürücüsü kurulumu (ADR-0044).
void main() {
  late FakeDesktopShell shell;

  Future<void> open(WidgetTester t, PadSetupStatus? status) async {
    shell = FakeDesktopShell()..padStatus = status;
    await t.pumpWidget(
      ProviderScope(
        overrides: [desktopShellProvider.overrideWithValue(shell)],
        child: const RcApp(home: Scaffold(body: PadDriverSettings())),
      ),
    );
    await settle(t);
  }

  Future<void> pump(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
  }

  Future<void> confirm(WidgetTester t, String button) async {
    await t.tap(find.text(button));
    await settle(t);
    expect(find.textContaining('GPL-3.0'), findsOneWidget);
    expect(shell.calls, isNot(contains('installPadDriver')));
    await t.tap(
      find.descendant(of: find.byType(AlertDialog), matching: find.text('Kur')),
    );
    await pump(t);
  }

  testWidgets('hizmet programı yoksa ya da telefonda görünmez', (t) async {
    await open(t, null);
    expect(find.text('Oyun kolu sürücüsü'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(
      const ProviderScope(
        child: RcApp(home: Scaffold(body: PadDriverSettings())),
      ),
    );
    await settle(t);
    expect(find.text('Oyun kolu sürücüsü'), findsNothing);
  });

  testWidgets('onaylanınca kurulur; ilerleme ve yeniden başlatma yazar', (
    t,
  ) async {
    await open(t, const PadSetupStatus());
    await t.tap(find.text('Kur'));
    await settle(t);
    await t.tap(find.text('Vazgeç'));
    await settle(t);
    expect(shell.calls, isEmpty);

    await confirm(t, 'Kur');
    expect(shell.calls, ['installPadDriver']);
    expect(find.textContaining('yönetici onayı bekleniyor'), findsOneWidget);
    shell.padStatus = const PadSetupStatus(running: true, downloadPercent: 40);
    await t.pump(kPadSetupPoll);
    await pump(t);
    expect(find.text('İndiriliyor: %40'), findsOneWidget);
    shell.padStatus = const PadSetupStatus(running: true);
    await t.pump(kPadSetupPoll);
    await pump(t);
    expect(find.textContaining('Kuruluyor…'), findsOneWidget);
    shell.padStatus = const PadSetupStatus(installed: true, restart: true);
    shell.padInstall!.complete(PadSetupResult.restart);
    await settle(t);
    expect(find.textContaining('yeniden başlatın'), findsOneWidget);
    expect(find.text('Kur'), findsNothing);
  });

  testWidgets('her hata nedeniyle yazılır ve yeniden denenir', (t) async {
    await open(t, const PadSetupStatus());
    var button = 'Kur';
    for (final (r, text) in [
      (PadSetupResult.cancelled, 'onayı verilmedi'),
      (PadSetupResult.offline, 'İnternet bağlantısını'),
      (PadSetupResult.untrusted, 'güvenlik denetiminden geçmedi'),
      (PadSetupResult.installer, 'kurulum programı hata verdi'),
      (PadSetupResult.busy, 'Başka bir sürücü kurulumu'),
      (PadSetupResult.failed, 'Sürücü kurulamadı.'),
    ]) {
      await confirm(t, button);
      shell.calls.clear();
      shell.padInstall!.complete(r);
      await settle(t);
      expect(find.textContaining(text), findsOneWidget, reason: '$r');
      button = 'Yeniden dene';
    }
  });

  testWidgets('sayfa açılırken süren kurulum izlenir', (t) async {
    shell = FakeDesktopShell()
      ..padStatus = const PadSetupStatus(running: true, downloadPercent: 5);
    await t.pumpWidget(
      ProviderScope(
        overrides: [desktopShellProvider.overrideWithValue(shell)],
        child: const RcApp(home: Scaffold(body: PadDriverSettings())),
      ),
    );
    await pump(t);
    expect(find.text('İndiriliyor: %5'), findsOneWidget);
    shell.padStatus = const PadSetupStatus(installed: true);
    await t.pump(kPadSetupPoll);
    await settle(t);
    expect(find.text('Kurulu'), findsOneWidget);
  });

  test('durum JSON', () {
    final s = PadSetupStatus.fromJson({
      'installed': false,
      'running': true,
      'step': 'download',
      'percent': 7,
    });
    expect((s.installed, s.running, s.downloadPercent), (false, true, 7));
    expect(
      PadSetupStatus.fromJson({'step': 'install', 'percent': 100})
          .downloadPercent,
      isNull,
    );
  });
}
