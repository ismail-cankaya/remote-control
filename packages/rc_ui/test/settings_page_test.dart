import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

void main() {
  Future<FakePrefsStore> open(
    WidgetTester t, {
    required bool wide,
    Widget access = const Text('erişim içeriği'),
  }) async {
    t.view.physicalSize = wide ? const Size(1280, 800) : const Size(400, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = FakePrefsStore();
    await t.pumpWidget(
      app(
        Scaffold(
          body: SettingsPage(wide: wide, access: access),
        ),
        prefsStore: store,
      ),
    );
    await settle(t);
    return store;
  }

  ThemeData theme(WidgetTester t) =>
      Theme.of(t.element(find.byType(SettingsPage)));

  testWidgets('dar: liste, bölüm sayfası, geri', (t) async {
    await open(t, wide: false);
    expect(find.text('Ayarlar'), findsOneWidget);
    expect(find.text('Sistem, Klasik'), findsOneWidget);
    await t.tap(find.textContaining('erişim'));
    await t.pumpAndSettle();
    expect(find.text('erişim içeriği'), findsOneWidget);
    expect(find.text('Ayarlar'), findsNothing);
    await t.tap(find.byTooltip('Geri'));
    await t.pumpAndSettle();
    expect(find.text('Ayarlar'), findsOneWidget);
  });

  testWidgets('geniş: bölümler solda, ilk açılışta Bu cihaz', (t) async {
    await open(t, wide: true);
    expect(find.text('Bu cihaz'), findsNWidgets(2)); // satır ve içerik başlığı
    await t.tap(find.text('Görünüm'));
    await t.pumpAndSettle();
    expect(find.text('Kehribar'), findsOneWidget);
    await t.tap(find.textContaining('erişim'));
    await t.pumpAndSettle();
    expect(find.text('erişim içeriği'), findsOneWidget);
    expect(find.text('Kehribar'), findsNothing);
  });

  testWidgets('mod ve tema hemen değişir ve yazılır', (t) async {
    final store = await open(t, wide: true);
    await t.tap(find.text('Görünüm'));
    await t.pumpAndSettle();
    await t.tap(find.text('Karanlık'));
    await t.pumpAndSettle();
    await t.tap(find.text('Orman'));
    await t.pumpAndSettle();
    expect(theme(t).brightness, Brightness.dark);
    expect(
      theme(t).colorScheme.primary,
      rcPalette(RcThemeId.forest, Brightness.dark).accent,
    );
    expect(store.last.mode, ThemeMode.dark);
    expect(store.last.theme, RcThemeId.forest);
    // Seçili tema yalnız renkle değil simgeyle de belli.
    final card = find.ancestor(
      of: find.text('Orman'),
      matching: find.byType(InkWell),
    );
    expect(
      find.descendant(of: card, matching: find.byIcon(Icons.check_circle)),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
  });

  testWidgets('kaydedilemezse eski seçim döner ve nedeni görünür', (t) async {
    final store = await open(t, wide: true);
    await t.tap(find.text('Görünüm'));
    await t.pumpAndSettle();
    store.writeError = Exception('dolu');
    await t.tap(find.text('Orman'));
    await t.pumpAndSettle();
    final c = ProviderScope.containerOf(t.element(find.byType(SettingsPage)));
    expect(c.read(appPrefsProvider).theme, RcThemeId.classic);
    expect(find.textContaining('Ayar kaydedilemedi'), findsOneWidget);
  });
}
