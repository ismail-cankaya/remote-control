import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

/// Telefonda canlı ekranı yakınlaştırma (7.8.0).
void main() {
  final a = agent('pc-1');
  late FakeAgentSession session;
  late FakeScreenPeer peer;

  Future<void> start(
    WidgetTester t, {
    AppPrefs prefs = const AppPrefs(),
    FakePrefsStore? store,
    Size size = const Size(390, 844),
    bool guest = false,
    Object? cursorError,
  }) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    session = FakeAgentSession(
      capabilities: Capabilities(
        states: {
          ...caps().states,
          Cap.screenView: CapabilityState.available,
          Cap.screenControl: CapabilityState.available,
        },
        sessionActive: true,
        user: 'İsmail',
        guest: guest,
      ),
    );
    session.cursorError = cursorError;
    peer = FakeScreenPeer();
    await t.pumpWidget(
      app(
        DeviceHarness(a, section: DeviceSection.screen),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [session]),
        screenPeer: () => peer,
        downloadSink: FakeDownloadSink(Directory.systemTemp),
        prefs: prefs,
        prefsStore: store,
      ),
    );
    await settle(t);
    await t.ensureVisible(find.text('Yayını başlat'));
    await t.tap(find.text('Yayını başlat'));
    await settle(t);
  }

  Future<void> openBar(WidgetTester t) async {
    await t.tap(find.byTooltip('Yakınlaştırma'));
    await settle(t);
  }

  Rect video(WidgetTester t) => t.getRect(find.byKey(const Key('fakeVideo')));
  Rect area(WidgetTester t) => t.getRect(find.byKey(const Key('screenVideo')));

  testWidgets('düğmeler: yakınlaştır, doldur, sığdır', (t) async {
    await start(t);
    expect(find.text('Doldur'), findsNothing);
    await openBar(t);
    expect(find.text('1,0x'), findsOneWidget);
    await t.tap(find.byTooltip('Yakınlaştır'));
    await settle(t);
    expect(find.text('1,4x'), findsOneWidget);
    expect(find.byKey(const Key('zoomMap')), findsOneWidget);
    await t.tap(find.text('Doldur'));
    await settle(t);
    // Alan boşluksuz dolar: görüntünün boyu alandan büyüktür.
    expect(video(t).width, greaterThan(area(t).width * 2));
    await t.tap(find.text('Sığdır'));
    await settle(t);
    expect(find.text('1,0x'), findsOneWidget);
    expect(find.byKey(const Key('zoomMap')), findsNothing);
  });

  testWidgets('alan seç: çerçevelenen yer büyür ve sabit kalır, '
      'çerçeve bilgisayara gitmez', (t) async {
    await start(t, prefs: const AppPrefs(touchMode: TouchMode.touchpad));
    await openBar(t);
    await t.tap(find.text('Alan seç'));
    await settle(t);
    expect(find.text('Büyütmek istediğiniz yeri çerçeveleyin'), findsOneWidget);
    final v = area(t);
    final shown = Rect.fromCenter(
      center: v.center,
      width: v.width,
      height: v.width * 9 / 16,
    );
    peer.sent.clear();
    await t.dragFrom(
      shown.topRight + const Offset(-2, 2),
      Offset(-shown.width / 2, shown.height / 2),
    );
    await settle(t);
    expect(peer.sent, isEmpty);
    expect(find.textContaining('çerçeveleyin'), findsNothing);
    expect(
      t
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Sabit alan'))
          .selected,
      isTrue,
    );
    expect(video(t).width, greaterThan(v.width * 1.9));

    // Görünen ortaya dokunmak, videonun sağ yarısının ortasını tıklar.
    await t.tap(find.byTooltip('Touchpad'));
    await settle(t);
    peer.sent.clear();
    await t.tapAt(area(t).center);
    await t.pump(const Duration(milliseconds: 400));
    final tap = peer.sent.whereType<InputMove>().single;
    expect(tap.x, closeTo(.75, .03));
    expect(tap.y, closeTo(.5, .01), reason: 'boyu alana sığıyor');
  });

  testWidgets('geri tuşu önce alan seçimini kapatır', (t) async {
    await start(t);
    await openBar(t);
    await t.tap(find.text('Alan seç'));
    await settle(t);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.byKey(const Key('zoomFrame')), findsNothing);
    expect(find.byKey(const Key('screenVideo')), findsOneWidget);
  });

  testWidgets('touchpad imleci izler, doğrudan dokunma izlemez', (t) async {
    await start(t, prefs: const AppPrefs(touchMode: TouchMode.touchpad));
    await openBar(t);
    await t.tap(find.text('Doldur'));
    await settle(t);
    final before = video(t).left;
    await t.dragFrom(area(t).center, const Offset(-170, 0));
    await settle(t);
    expect(video(t).left, greaterThan(before), reason: 'imleçle sola kaydı');

    await t.tap(find.byTooltip('Touchpad'));
    await settle(t);
    final fixed = video(t).left;
    await t.tapAt(area(t).centerLeft + const Offset(4, 0));
    await t.pump(const Duration(seconds: 1));
    expect(video(t).left, fixed);
  });

  testWidgets('seçim her dokunma kipi için ayrı hatırlanır', (t) async {
    final store = FakePrefsStore();
    await start(t, store: store);
    await openBar(t);
    bool on(String label) =>
        t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label)).selected;
    expect(on('Sabit alan'), isTrue, reason: 'doğrudan kip');
    await t.tap(find.text('Fareyi takip'));
    await settle(t);
    expect(on('Fareyi takip'), isTrue);
    expect(find.text('2,2x'), findsOneWidget, reason: 'sığdırılmıştı');
    final saved = store.last;
    expect(saved.zoomFollowDirect, isTrue);
    expect(saved.zoomFollowPad, isTrue);
  });

  testWidgets('küçük harita sürüklenince orası görünür', (t) async {
    await start(t, prefs: const AppPrefs(touchMode: TouchMode.touchpad));
    await openBar(t);
    await t.tap(find.text('Doldur'));
    await settle(t);
    peer.sent.clear();
    final map = t.getRect(find.byKey(const Key('zoomMap')));
    await t.dragFrom(map.center, Offset(map.width / 2, 0));
    await settle(t);
    expect(video(t).right, closeTo(area(t).right, .5));
    expect(find.text('Sabit alana geçildi'), findsOneWidget);
    expect(peer.sent, isEmpty);
    await t.pump(const Duration(seconds: 3));
    await settle(t);
  });

  testWidgets('iki parmakla büyür', (t) async {
    await start(t);
    final c = area(t).center;
    final g1 = await t.startGesture(c - const Offset(20, 0));
    final g2 = await t.startGesture(c + const Offset(20, 0), pointer: 9);
    peer.sent.clear();
    for (var i = 0; i < 10; i++) {
      await g1.moveBy(const Offset(-8, 0));
      await g2.moveBy(const Offset(8, 0));
    }
    await g1.up();
    await g2.up();
    await settle(t);
    expect(video(t).width, greaterThan(area(t).width * 1.8));
    expect(peer.sent, isEmpty);
  });

  const old = RcRemoteException('unknown_method', 'yok');
  Future<void> cursor(WidgetTester t, double x, {int monitor = 0}) async {
    session.screenEventsCtl.add(ScreenCursor(monitor, x, .5));
    await settle(t);
  }

  testWidgets('bilgisayarın faresi oynayınca görüntü kayar', (t) async {
    await start(t, prefs: const AppPrefs(touchMode: TouchMode.touchpad));
    await openBar(t);
    expect(session.screenCalls, isNot(contains('cursor:true')));
    await t.tap(find.text('Doldur'));
    await settle(t);
    expect(session.screenCalls.last, 'cursor:true');
    final before = video(t).left;
    await cursor(t, .95);
    expect(video(t).left, lessThan(before));

    // Touchpad, imlecin gerçek yerinden sürdürür.
    peer.sent.clear();
    await t.dragFrom(area(t).center, const Offset(-30, 0));
    expect(peer.sent.whereType<InputMove>().last.x, inInclusiveRange(.9, .95));

    // Parmak yeni kalktı: bilgisayardan dönen eski yer görüntüyü geri çekmez.
    final own = video(t).left;
    session.screenEventsCtl.add(const ScreenCursor(0, .2, .5));
    await t.pump(const Duration(milliseconds: 50));
    expect(video(t).left, own);
    await t.pump(const Duration(milliseconds: 600));
    await settle(t);
    expect(video(t).left, greaterThan(own), reason: 'gerçekten oradaymış');

    await t.tap(find.text('Sabit alan'));
    await settle(t);
    expect(session.screenCalls.last, 'cursor:false');
  });

  testWidgets('fare başka ekrana geçince söylenir, oraya geçilebilir', (
    t,
  ) async {
    await start(t, prefs: const AppPrefs(touchMode: TouchMode.touchpad));
    await openBar(t);
    await t.tap(find.text('Doldur'));
    await settle(t);
    await cursor(t, .5, monitor: 1);
    expect(find.text('Fare 2. ekranda'), findsOneWidget);
    await t.tap(find.text('O ekrana geç'));
    await settle(t);
    expect(session.screenCalls.last, 'configure:1:null');
    expect(find.text('Fare 2. ekranda'), findsNothing);
    expect(find.text('1,0x'), findsNothing, reason: 'büyütme sürer');
  });

  testWidgets('eski bilgisayarda telefonun imleci izlenir', (t) async {
    await start(
      t,
      prefs: const AppPrefs(touchMode: TouchMode.touchpad),
      cursorError: old,
    );
    await openBar(t);
    await t.tap(find.text('Doldur'));
    await settle(t);
    final before = video(t).left;
    await t.dragFrom(area(t).center, const Offset(-170, 0));
    await settle(t);
    expect(video(t).left, greaterThan(before));
    await t.tap(find.byTooltip('Yakınlaştır'));
    await settle(t);
    expect(session.screenCalls.where((c) => c.startsWith('cursor')), [
      'cursor:true',
    ]);
  });

  testWidgets('misafir bilgisayarın faresini izler', (t) async {
    await start(t, guest: true);
    await openBar(t);
    await t.tap(find.text('Doldur'));
    await settle(t);
    final before = video(t).left;
    await cursor(t, .05);
    expect(video(t).left, greaterThan(before));
  });

  testWidgets('misafir yakınlaştırır, tek parmağı görüntüyü sürükler', (
    t,
  ) async {
    await start(t, guest: true, cursorError: old);
    await openBar(t);
    await t.tap(find.text('Doldur'));
    await settle(t);
    expect(find.text('Fareyi takip'), findsNothing);
    final before = video(t).left;
    await t.dragFrom(area(t).center, const Offset(60, 0));
    await settle(t);
    expect(video(t).left, closeTo(before + 60, 1));
    expect(peer.sent, isEmpty);
  });

  testWidgets('dar ekranda ve büyük yazıda düğmeler taşmaz', (t) async {
    await start(t);
    await openBar(t);
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    t.view.physicalSize = const Size(320, 640);
    await settle(t);
    expect(t.takeException(), isNull);
    t.view.physicalSize = const Size(640, 320);
    await settle(t);
    expect(t.takeException(), isNull);
  });
}
