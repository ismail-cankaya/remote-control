import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'device_page_test.dart' show withScreen;
import 'fakes.dart';

void main() {
  late FakeAgentSession session;
  late FakeGateway gw;
  late FakePrefsStore prefsStore;
  late FakeScreenPeer peer;
  late Directory dir;
  final menu = find.byKey(const Key('sideMenu'));
  Finder m(String s) => find.descendant(of: menu, matching: find.text(s));

  setUp(() => dir = Directory.systemTemp.createTempSync('rc_pc'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<ProviderContainer> open(
    WidgetTester t, {
    double width = 1280,
    bool device = true,
    AppPrefs prefs = const AppPrefs(),
  }) async {
    t.view.physicalSize = Size(width, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    session = FakeAgentSession(capabilities: withScreen(caps(), control: true));
    gw = FakeGateway(sessions: [session, FakeAgentSession()]);
    prefsStore = FakePrefsStore();
    peer = FakeScreenPeer();
    await t.pumpWidget(
      app(
        const PcShell(
          thisDevice: Text('bu cihaz sayfası'),
          settings: SettingsPage(wide: true),
        ),
        store: FakeStore([agent('a'), agent('b', name: 'Salon PC')]),
        gateway: gw,
        // Pano eşitleme bağlantıları açık tutmasın.
        prefs: prefs.copyWith(clipboardOff: {'a', 'b'}),
        prefsStore: prefsStore,
        transfers: FakeTransferGateway(),
        downloadSink: FakeDownloadSink(dir),
        screenPeer: () => peer,
      ),
    );
    await settle(t);
    final c = ProviderScope.containerOf(t.element(find.byType(PcShell)));
    if (device) {
      c.read(navProvider.notifier).openDevice('a');
      await settle(t);
    }
    return c;
  }

  Future<void> ctrlB(WidgetTester t) async {
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyB);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pumpAndSettle();
  }

  double pageWidth(WidgetTester t) => t.getSize(find.byType(DevicePage)).width;

  testWidgets('geniş pencere: cihazlar, bölümler ve genel sayfalar', (t) async {
    final c = await open(t);
    for (final s in [
      'Tüm cihazlar',
      'Çalışma Masası PC',
      'Salon PC',
      'Genel bakış',
      'Ekran',
      'Uygulamalar',
      'Dosyalar',
      'Ses ve medya',
      'Güç',
      'Aktarımlar',
      'Bu cihaz',
      'Ayarlar',
    ]) {
      expect(m(s), findsOneWidget, reason: s);
    }
    await t.tap(m('Güç'));
    await t.pumpAndSettle();
    expect(c.read(navProvider).section, DeviceSection.power);

    c.read(transfersProvider.notifier)
      ..download(agent('a'), r'C:\a.txt', fsFile('a.txt'))
      ..download(agent('a'), r'C:\b.txt', fsFile('b.txt'));
    await t.pump();
    expect(
      find.descendant(of: menu, matching: find.byType(Badge)),
      findsOneWidget,
    );
    expect(m('2'), findsOneWidget);

    await t.tap(m('Bu cihaz'));
    await t.pumpAndSettle();
    expect(find.text('bu cihaz sayfası'), findsOneWidget);
    expect(session.closed, isFalse);
    // Başka sayfadayken cihazın adı, kaldığı bölüme döndürür.
    await t.tap(m('Çalışma Masası PC'));
    await t.pumpAndSettle();
    expect(find.byType(DevicePage), findsOneWidget);
    expect(gw.openCalls, 1);
    await t.tap(m('Tüm cihazlar'));
    await t.pumpAndSettle();
    expect(session.closed, isTrue);
  });

  testWidgets('düğme menüyü tamamen kapatır; tercih yazılır', (t) async {
    await open(t);
    final before = pageWidth(t);
    await t.tap(find.byTooltip('Yan menüyü kapat (Ctrl+B)'));
    await t.pumpAndSettle();
    expect(menu, findsNothing);
    expect(pageWidth(t), 1280);
    expect(before, lessThan(1280));
    expect(prefsStore.last.sideMenuOpen, isFalse);
    final btn = find.byTooltip('Yan menüyü aç (Ctrl+B)');
    expect(
      t.getCenter(btn).dx,
      lessThan(
        t
            .getTopLeft(
              find
                  .descendant(
                    of: find.byType(DevicePage),
                    matching: find.text('Çalışma Masası PC'),
                  )
                  .first,
            )
            .dx,
      ),
    );
    await t.tap(btn);
    await t.pumpAndSettle();
    expect(menu, findsOneWidget);
    expect(prefsStore.last.sideMenuOpen, isTrue);
  });

  testWidgets('Ctrl+B açıp kapatır; Ctrl+Alt+B dokunmaz', (t) async {
    await open(t);
    await ctrlB(t);
    expect(menu, findsNothing);
    await ctrlB(t);
    expect(menu, findsOneWidget);
    await t.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await ctrlB(t);
    await t.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    expect(menu, findsOneWidget);
  });

  testWidgets('kapalı tercih açılışta uygulanır', (t) async {
    await open(t, prefs: const AppPrefs(sideMenuOpen: false));
    expect(menu, findsNothing);
  });

  testWidgets('dar pencere: üzerine açılır, seçimle ve Esc ile kapanır', (
    t,
  ) async {
    final c = await open(t, width: 800);
    expect(menu, findsNothing);
    expect(pageWidth(t), 800);
    final btn = find.byTooltip('Yan menüyü aç (Ctrl+B)');
    await t.tap(btn);
    await t.pumpAndSettle();
    expect(menu, findsOneWidget);
    expect(pageWidth(t), 800);
    await t.tap(m('Güç'));
    await t.pumpAndSettle();
    expect(menu, findsNothing);
    expect(c.read(navProvider).section, DeviceSection.power);

    await ctrlB(t);
    expect(menu, findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(menu, findsNothing);

    await ctrlB(t);
    await t.tapAt(const Offset(700, 450)); // dışına tıklama
    await t.pumpAndSettle();
    expect(menu, findsNothing);
    expect(prefsStore.last.sideMenuOpen, isTrue);
  });

  testWidgets('pencere boyutlanınca oturum kapanmaz', (t) async {
    await open(t);
    t.view.physicalSize = const Size(700, 900);
    await t.pumpAndSettle();
    expect(menu, findsNothing);
    t.view.physicalSize = const Size(1280, 900);
    await t.pumpAndSettle();
    expect(menu, findsOneWidget);
    expect(session.closed, isFalse);
    expect(gw.openCalls, 1);
  });

  testWidgets('uzak görünümde Ctrl+B karşıya gider, menü değişmez', (t) async {
    final c = await open(t);
    c.read(navProvider.notifier).openSection(DeviceSection.screen);
    await settle(t);
    await t.tap(find.text('Yayını başlat'));
    await settle(t);
    await ctrlB(t); // görüntüye tıklanmadan da menüye gitmez
    expect(c.read(appPrefsProvider).sideMenuOpen, isTrue);
    await t.tapAt(
      t.getCenter(find.byKey(const Key('screenVideo'))),
      kind: PointerDeviceKind.mouse,
    );
    await settle(t);
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyDownEvent(
      LogicalKeyboardKey.keyB,
      physicalKey: PhysicalKeyboardKey.keyB,
    );
    await t.sendKeyUpEvent(
      LogicalKeyboardKey.keyB,
      physicalKey: PhysicalKeyboardKey.keyB,
    );
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump();
    expect(peer.sentJson.where((j) => j['t'] == 'key'), isNotEmpty);
    expect(c.read(appPrefsProvider).sideMenuOpen, isTrue);
  });
}
