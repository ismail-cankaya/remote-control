import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

void main() {
  late FakeAgentSession first;
  late FakeGateway gw;

  Future<ProviderContainer> open(
    WidgetTester t, {
    FakeAgentSession? session,
    bool device = true,
  }) async {
    t.view.physicalSize = const Size(400, 850);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    first = session ?? FakeAgentSession();
    gw = FakeGateway(sessions: [first, FakeAgentSession()]);
    await t.pumpWidget(
      app(
        const PhoneShell(
          thisDevice: Text('bu cihaz sayfası'),
          settings: SettingsPage(wide: false),
        ),
        store: FakeStore([agent('a'), agent('b', name: 'Salon PC')]),
        gateway: gw,
        // Pano eşitleme bağlantıları açık tutmasın.
        prefs: const AppPrefs(clipboardOff: {'a', 'b'}),
      ),
    );
    await settle(t);
    final c = ProviderScope.containerOf(t.element(find.byType(PhoneShell)));
    if (device) {
      c.read(navProvider.notifier).openDevice('a');
      await settle(t);
    }
    return c;
  }

  Finder tab(String label) => find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(label),
  );
  final menu = find.byKey(const Key('phoneMenu'));

  Future<void> openMenu(WidgetTester t) async {
    await t.tap(find.byTooltip('Menü'));
    await t.pumpAndSettle();
    expect(menu, findsOneWidget);
  }

  testWidgets('alt menü dört sayfa; sayfa değişince oturum açık kalır', (
    t,
  ) async {
    await open(t);
    for (final l in ['Aktarımlar', 'Bu cihaz', 'Ayarlar']) {
      await t.tap(tab(l));
      await t.pumpAndSettle();
      expect(first.closed, isFalse, reason: l);
    }
    await t.tap(tab('Cihazlar'));
    await t.pumpAndSettle();
    expect(find.byType(DevicePage), findsOneWidget);
    expect(gw.openCalls, 1);
  });

  testWidgets('listeye dönünce oturum kapanır', (t) async {
    await open(t);
    await t.tap(tab('Cihazlar')); // açık sayfaya yeniden dokunma
    await t.pumpAndSettle();
    expect(find.byType(DevicesScreen), findsOneWidget);
    expect(first.closed, isTrue);
  });

  testWidgets('başka cihaz seçilince önceki oturum kapanır', (t) async {
    await open(t);
    await openMenu(t);
    await t.tap(find.descendant(of: menu, matching: find.text('Salon PC')));
    await t.pumpAndSettle();
    expect(first.closed, isTrue);
    expect(gw.openCalls, 2);
    expect(menu, findsNothing);
    expect(find.text('Salon PC'), findsWidgets);
  });

  testWidgets('menü tam ekran; düğmesi aynı yerde, yeniden basınca kapanır', (
    t,
  ) async {
    final c = await open(t);
    final at = t.getRect(find.byTooltip('Menü'));
    await openMenu(t);
    expect(t.getRect(menu), const Rect.fromLTWH(0, 0, 400, 850));
    expect(t.getRect(find.byTooltip('Menüyü kapat')), at);
    await t.tapAt(at.center);
    await t.pumpAndSettle();
    expect(menu, findsNothing);
    expect(c.read(navProvider).menuOpen, isFalse);
  });

  testWidgets('sürükleme parmağı izler; yarıdan azında açık kalır', (t) async {
    final c = await open(t);
    await openMenu(t);
    final g = await t.startGesture(const Offset(350, 600));
    await g.moveBy(const Offset(-30, 0)); // hareket eşiği
    await t.pump();
    final x0 = t.getRect(menu).left;
    await g.moveBy(const Offset(-100, 0));
    await t.pump();
    expect(t.getRect(menu).left, closeTo(x0 - 100, 0.5));
    await t.pump(const Duration(seconds: 1)); // hız sıfırlansın
    await g.moveBy(const Offset(-1, 0));
    await g.up();
    await t.pumpAndSettle();
    expect(t.getRect(menu).left, 0);
    expect(c.read(navProvider).menuOpen, isTrue);
  });

  testWidgets('yarıdan fazlasında ve hızlı sola kaydırmada kapanır', (t) async {
    final c = await open(t);
    await openMenu(t);
    await t.timedDragFrom(
      const Offset(380, 600),
      const Offset(-300, 0),
      const Duration(seconds: 3),
    );
    await t.pumpAndSettle();
    expect(menu, findsNothing);
    expect(c.read(navProvider).menuOpen, isFalse);

    await openMenu(t);
    await t.flingFrom(const Offset(300, 600), const Offset(-80, 0), 1200);
    await t.pumpAndSettle();
    expect(menu, findsNothing);
  });

  testWidgets('geri tuşu: menü, bölüm, liste', (t) async {
    final c = await open(t);
    c.read(navProvider.notifier).openSection(DeviceSection.power);
    await t.pumpAndSettle();
    await openMenu(t);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(menu, findsNothing);
    expect(c.read(navProvider).section, DeviceSection.power);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(PhoneOverview), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(DevicesScreen), findsOneWidget);
  });

  testWidgets("geri tuşu Dosyalar'da önce üst klasöre çıkar", (t) async {
    final c = await open(t);
    c.read(navProvider.notifier).openSection(DeviceSection.files);
    await t.pumpAndSettle();
    await t.tap(find.text('Yerel Disk (C:)'));
    await t.pumpAndSettle();
    expect(find.text('Users'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Yerel Disk (C:)'), findsOneWidget);
    expect(c.read(navProvider).section, DeviceSection.files);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(c.read(navProvider).section, DeviceSection.overview);
  });

  testWidgets('menüde bölümler, diğer cihazlar, genel sayfalar', (t) async {
    await open(
      t,
      session: FakeAgentSession(capabilities: caps(session: false)),
    );
    await openMenu(t);
    Finder m(String s) => find.descendant(of: menu, matching: find.text(s));
    for (final s in [
      'Genel bakış',
      'Uygulamalar',
      'Dosyalar',
      'Güç',
      'Diğer cihazlar',
      'Salon PC',
      'Tüm cihazlar',
      'Aktarımlar',
      'Bu cihaz',
      'Ayarlar',
    ]) {
      expect(m(s), findsOneWidget, reason: s);
    }
    // Pasif bölüm nedeniyle görünür ve açılmaz.
    expect(m('Oturum açık değil'), findsOneWidget);
    await t.tap(m('Ses ve medya'));
    await t.pumpAndSettle();
    expect(menu, findsOneWidget);
    await t.tap(m('Dosyalar'));
    await t.pumpAndSettle();
    expect(menu, findsNothing);
    expect(find.text('Yerel Disk (C:)'), findsOneWidget);
  });

  testWidgets('gizli sayfadayken sistem bilgisi yoklanmaz', (t) async {
    await open(t);
    await t.tap(tab('Aktarımlar'));
    await t.pumpAndSettle();
    final n = first.sysCalls;
    await t.pump(const Duration(seconds: 10));
    expect(first.sysCalls, n);
    await t.tap(tab('Cihazlar'));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 4));
    expect(first.sysCalls, greaterThan(n));
  });
}
