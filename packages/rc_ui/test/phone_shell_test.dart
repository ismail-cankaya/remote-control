import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

void main() {
  late FakeAgentSession first;
  late FakeGateway gw;

  Future<ProviderContainer> open(
    WidgetTester t, {
    FakeAgentSession? session,
    bool device = true,
    List<PairedAgent>? agents,
  }) async {
    t.view.physicalSize = const Size(400, 850);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    first = session ?? FakeAgentSession();
    gw = FakeGateway(sessions: [first, FakeAgentSession()]);
    await t.pumpWidget(
      app(
        const PhoneShell(settings: SettingsPage(wide: false)),
        store: FakeStore(agents ?? [agent('a'), agent('b', name: 'Salon PC')]),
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

  Finder tab(String label) =>
      find.descendant(of: find.byType(PhoneBar), matching: find.text(label));
  final menu = find.byKey(const Key('phoneMenu'));
  final menuButton = find.byKey(const Key('menuButton'));

  Future<void> openMenu(WidgetTester t) async {
    await t.tap(menuButton);
    await t.pumpAndSettle();
    expect(menu, findsOneWidget);
  }

  testWidgets('alt menü dört sekme; sekme değişince oturum açık kalır', (
    t,
  ) async {
    await open(t);
    for (final l in ['Dosyalar', 'Denge', 'Ayarlar']) {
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
    // Menü açık kalır; işlevler yeni cihazındır.
    expect(menu, findsOneWidget);
    await t.tap(find.descendant(of: menu, matching: find.text('Güç')));
    await t.pumpAndSettle();
    expect(menu, findsNothing);
    final c = ProviderScope.containerOf(t.element(find.byType(PhoneShell)));
    expect(c.read(navProvider).deviceId, 'b');
    expect(c.read(navProvider).section, DeviceSection.power);
  });

  testWidgets('cihaz sayfasında başka cihaza geçilir, listeye dönülür', (
    t,
  ) async {
    final c = await open(t);
    Finder chip(String s) =>
        find.descendant(of: find.byType(DeviceChips), matching: find.text(s));
    await t.tap(chip('Salon PC'));
    await settle(t);
    expect(c.read(navProvider).deviceId, 'b');
    await t.ensureVisible(chip('Tüm cihazlar'));
    await t.tap(chip('Tüm cihazlar'));
    await t.pumpAndSettle();
    expect(find.byType(DevicesScreen), findsOneWidget);
  });

  testWidgets('Genel bakış\'taki "Bütün işlevler" menüyü açar', (t) async {
    final c = await open(t);
    await t.scrollUntilVisible(
      find.text('Bütün işlevler'),
      100,
      scrollable: find
          .descendant(
            of: find.byType(PhoneOverview),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.tap(find.text('Bütün işlevler'));
    await t.pumpAndSettle();
    expect(c.read(navProvider).menuOpen, isTrue);
  });

  testWidgets('cihaz seçili değilken menü cihaz seçtirir', (t) async {
    await open(t, device: false);
    await openMenu(t);
    expect(
      find.text('Cihaz seçince işlevleri burada görünür.'),
      findsOneWidget,
    );
    await t.tap(find.descendant(of: menu, matching: find.text('Salon PC')));
    await t.pumpAndSettle();
    expect(
      find.descendant(of: menu, matching: find.text('Güç')),
      findsOneWidget,
    );
  });

  testWidgets('menü tam ekran; düğmesi aynı yerde, yeniden basınca kapanır', (
    t,
  ) async {
    final c = await open(t);
    final at = t.getRect(find.byTooltip('Menü'));
    await openMenu(t);
    final bar = t.getRect(find.byType(PhoneBar));
    expect(t.getRect(menu), Rect.fromLTRB(0, 0, 400, bar.top));
    expect(t.getRect(find.byTooltip('Menüyü kapat')), at);
    await t.tapAt(at.center);
    await t.pumpAndSettle();
    expect(menu, findsNothing);
    expect(c.read(navProvider).menuOpen, isFalse);
    // Alt menünün orta tuşu da açar ve kapatır; menü açıkken sekmeye de geçilir.
    await openMenu(t);
    await t.tap(menuButton);
    await t.pumpAndSettle();
    expect(menu, findsNothing);
    await openMenu(t);
    await t.tap(tab('Ayarlar'));
    await t.pumpAndSettle();
    expect(menu, findsNothing);
    expect(c.read(navProvider).tab, RcTab.settings);
  });

  testWidgets('menü düğmesi her sekmede; orta tuşta cihazın adı', (t) async {
    final c = await open(t, device: false);
    expect(tab('Menü'), findsOneWidget);
    for (final l in ['Cihazlar', 'Dosyalar', 'Denge', 'Ayarlar']) {
      await t.tap(tab(l));
      await t.pumpAndSettle();
      expect(find.byTooltip('Menü'), findsOneWidget, reason: l);
    }
    c.read(navProvider.notifier).openPage(RcPage.transfers);
    await t.pumpAndSettle();
    expect(find.byTooltip('Menü'), findsOneWidget);
    c.read(navProvider.notifier).openDevice('b');
    await settle(t);
    expect(tab('Salon PC'), findsOneWidget);
  });

  testWidgets('cihaz seçili değilken Dosyalar ve Denge cihaz seçtirir', (
    t,
  ) async {
    final c = await open(t, device: false);
    await t.tap(tab('Dosyalar'));
    await t.pumpAndSettle();
    expect(
      find.text('Hangi cihazın dosyalarına bakacaksınız?'),
      findsOneWidget,
    );
    await t.tap(find.text('Salon PC'));
    await settle(t);
    expect(find.text('Yerel Disk (C:)'), findsOneWidget);
    expect(c.read(navProvider).deviceId, 'b');
    c.read(navProvider.notifier).closeDevice();
    await t.pumpAndSettle();
    await t.tap(tab('Denge'));
    await t.pumpAndSettle();
    expect(find.text('Hangi cihazı yöneteceksiniz?'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(DevicesScreen), findsOneWidget);
  });

  testWidgets('tek cihaz varsa sekme sormadan onu açar', (t) async {
    final c = await open(t, device: false, agents: [agent('a')]);
    await t.tap(tab('Dosyalar'));
    await settle(t);
    expect(c.read(navProvider).deviceId, 'a');
    expect(find.text('Yerel Disk (C:)'), findsOneWidget);
  });

  testWidgets('eşli cihaz yoksa sekmeler bunu söyler', (t) async {
    await open(t, device: false, agents: []);
    for (final l in ['Dosyalar', 'Denge']) {
      await t.tap(tab(l));
      await t.pumpAndSettle();
      expect(find.text('Henüz eşleşmiş cihaz yok'), findsOneWidget, reason: l);
      expect(find.text('Cihaz ekle'), findsOneWidget, reason: l);
    }
  });

  testWidgets('bölümü desteklemeyen cihazda neden ve öbür cihazlar yazar', (
    t,
  ) async {
    final c = await open(
      t,
      session: FakeAgentSession(capabilities: caps(except: {Cap.fsRead})),
    );
    await t.tap(tab('Dosyalar'));
    await settle(t);
    expect(find.text('Bu cihazda dosyalara bakılamıyor.'), findsOneWidget);
    await t.tap(find.text('Salon PC'));
    await settle(t);
    expect(find.text('Yerel Disk (C:)'), findsOneWidget);
    expect(c.read(navProvider).deviceId, 'b');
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

  testWidgets('menüde cihazlar ve bölümler; alt menüdekiler tekrarlanmaz', (
    t,
  ) async {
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
      'Salon PC',
    ]) {
      expect(m(s), findsOneWidget, reason: s);
    }
    for (final s in ['Tüm cihazlar', 'Aktarımlar', 'Bu cihaz', 'Ayarlar']) {
      expect(m(s), findsNothing, reason: s);
    }
    expect(
      t.getTopLeft(m('Salon PC')).dy,
      lessThan(t.getTopLeft(m('Genel bakış')).dy),
    );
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
    await t.tap(tab('Ayarlar'));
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
