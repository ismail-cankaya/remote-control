import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/screen/screen_top_bar.dart';

import 'fakes.dart';

void main() {
  late FakeAgentSession session;
  late FakeScreenPeer peer;
  final panel = find.byKey(const Key('screenApps'));
  final video = find.byKey(const Key('screenVideo'));

  Future<void> open(
    WidgetTester t, {
    Size size = const Size(1000, 600),
    bool apps = true,
    AppPrefs prefs = const AppPrefs(),
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final base = caps(extra: {Cap.screenView, Cap.screenControl});
    session = FakeAgentSession(capabilities: apps ? withApps(base) : base)
      ..appList = const AppList([
        AppInfo(id: 'zoom', name: 'Zoom', source: AppSource.start),
      ], ready: true)
      ..openWindows = const [
        WindowInfo(id: 'w1', title: 'Belge1', app: 'Word'),
      ];
    peer = FakeScreenPeer();
    final a = agent('pc-1');
    await t.pumpWidget(
      app(
        DeviceHarness(a, section: DeviceSection.screen),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [session]),
        screenPeer: () => peer,
        prefs: prefs,
      ),
    );
    await settle(t);
    await t.ensureVisible(find.text('Yayını başlat'));
    await t.tap(find.text('Yayını başlat'));
    await settle(t);
  }

  Future<void> openPanel(WidgetTester t) async {
    await t.ensureVisible(find.byTooltip('Uygulamalar'));
    await t.tap(find.byTooltip('Uygulamalar'));
    await settle(t);
    expect(panel, findsOneWidget);
  }

  testWidgets('yatayda yanda açılır, yayın kesilmez, seçince açık kalır', (
    t,
  ) async {
    await open(t);
    final before = t.element(video);
    final wide = t.getSize(video).width;
    await openPanel(t);
    expect(t.getTopLeft(panel).dx, t.getTopRight(video).dx);
    expect(t.getSize(video).width, lessThan(wide));
    await t.tap(find.text('Belge1'));
    await settle(t);
    await t.tap(find.text('Zoom'));
    await settle(t);
    expect(session.calls, containsAllInOrder(['activate:w1', 'launch:zoom']));
    expect(find.text('Ekranı aç'), findsNothing);
    expect(panel, findsOneWidget);
    await t.tap(find.byTooltip('Uygulamaları gizle').last);
    await settle(t);
    expect(panel, findsNothing);
    expect(t.element(video), same(before));
    expect(t.getSize(video).width, wide);
    expect(session.screenCalls.where((c) => c.startsWith('start:')).length, 1);
    expect(peer.closed, isFalse);
  });

  testWidgets('dikte altta açılır, seçince kapanır', (t) async {
    await open(t, size: const Size(500, 1000));
    await openPanel(t);
    expect(t.getTopLeft(panel).dy, t.getBottomLeft(video).dy);
    await t.tap(find.text('Belge1'));
    await settle(t);
    expect(session.calls, contains('activate:w1'));
    expect(panel, findsNothing);
  });

  testWidgets('dikte aramada ekran klavyesi açılınca sığar', (t) async {
    await open(t, size: const Size(400, 800));
    await openPanel(t);
    t.view.viewInsets = const FakeViewPadding(bottom: 320);
    await t.enterText(
      find.descendant(of: panel, matching: find.byType(TextField)),
      'zo',
    );
    await settle(t);
    expect(t.takeException(), isNull);
    expect(find.text('Zoom'), findsOneWidget);
    expect(find.text('Belge1'), findsNothing);
    // Aranan metin karşıya yazılmaz.
    expect(peer.sent.whereType<InputText>(), isEmpty);
  });

  testWidgets('geri önce paneli, sonra tam ekranı, sonra yayını kapatır', (
    t,
  ) async {
    await open(t, prefs: const AppPrefs(startFullscreen: true));
    await t.tap(find.byTooltip('Menü'));
    await settle(t);
    await openPanel(t);
    Future<void> back() async {
      await t.binding.handlePopRoute();
      await settle(t);
    }

    await back();
    expect(panel, findsNothing);
    expect(find.text('Tam ekrandan çık'), findsOneWidget);
    await back();
    expect(find.byType(ScreenTopBar), findsOneWidget);
    expect(find.text('Tam ekrandan çık'), findsNothing);
    expect(session.screenCalls, isNot(contains('stop')));
    await back();
    expect(session.screenCalls, contains('stop'));
  });

  testWidgets('panel açıkken görüntünün ortası karşı ekranın ortasıdır', (
    t,
  ) async {
    await open(t);
    Future<InputMove> clickCenter() async {
      peer.sent.clear();
      await t.tapAt(t.getCenter(video), kind: PointerDeviceKind.mouse);
      await settle(t);
      return peer.sent.whereType<InputMove>().first;
    }

    final a = await clickCenter();
    await openPanel(t);
    final b = await clickCenter();
    expect(b.x, closeTo(a.x, .01));
    expect(b.y, closeTo(a.y, .01));
    // Paneldeki dokunma karşıya gitmez.
    peer.sent.clear();
    await t.tapAt(t.getCenter(panel), kind: PointerDeviceKind.mouse);
    await settle(t);
    expect(peer.sent, isEmpty);
  });

  testWidgets('uygulama listesi olmayan cihazda düğme yok', (t) async {
    await open(t, apps: false);
    expect(find.byTooltip('Uygulamalar'), findsNothing);
  });

  testWidgets('mesajlar yayının yanında açılır, sayı düşer, yayın sürer', (
    t,
  ) async {
    final chats = FakeChatStore();
    t.view.physicalSize = const Size(1000, 600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    session = FakeAgentSession(
      capabilities: withApps(
        caps(extra: {Cap.screenView, Cap.screenControl, Cap.messageChat}),
      ),
    )..messages = FakeMessages(chats, 'client-1');
    peer = FakeScreenPeer();
    final a = agent('pc-1');
    await t.pumpWidget(
      app(
        DeviceHarness(a, section: DeviceSection.screen),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [session]),
        screenPeer: () => peer,
      ),
    );
    await settle(t);
    // Yayından önce: konuşmaya geçer, yayın açılmaz.
    await t.ensureVisible(find.text('Önce mesaj gönder'));
    await t.tap(find.text('Önce mesaj gönder'));
    await settle(t);
    final nav = ProviderScope.containerOf(t.element(find.byType(DevicePage)));
    expect(nav.read(navProvider).section, DeviceSection.messages);
    expect(session.screenCalls, isEmpty);
    nav.read(navProvider.notifier).openSection(DeviceSection.screen);
    await settle(t);
    await t.ensureVisible(find.text('Yayını başlat'));
    await t.tap(find.text('Yayını başlat'));
    await settle(t);
    final calls = session.screenCalls.length;
    chats.add('client-1', 'orada mısın', fromPc: true);
    await settle(t);
    final button = find.byTooltip('Mesajlar: 1 okunmamış');
    await t.ensureVisible(button);
    await t.tap(button);
    await settle(t);
    expect(find.byKey(const Key('screenChat')), findsOneWidget);
    expect(find.text('orada mısın'), findsOneWidget);
    expect(video, findsOneWidget);
    // Uygulamalar açılınca mesajlar kapanır.
    expect(find.byTooltip('Mesajları gizle'), findsNWidgets(2));
    await t.ensureVisible(find.byTooltip('Uygulamalar'));
    await t.tap(find.byTooltip('Uygulamalar'));
    await settle(t);
    expect(panel, findsOneWidget);
    expect(find.byKey(const Key('screenChat')), findsNothing);
    expect(find.byTooltip('Mesajlar'), findsOneWidget); // okundu
    expect(session.screenCalls.length, calls);
  });
}
