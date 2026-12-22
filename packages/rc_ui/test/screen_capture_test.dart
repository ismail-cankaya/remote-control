import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

/// Masaüstünden Windows PC kontrolü (ADR-0035): klavye yakalama, bırakma, imleç.
void main() {
  final a = agent('pc-1');
  late FakeAgentSession session;
  late FakeScreenPeer peer;
  late FakeDesktopShell shell;
  late FakeLocalClipboard local;

  const video = Key('screenVideo');
  const releaseAll = {'t': 'releaseAll'};

  Future<void> start(
    WidgetTester t, {
    DeviceInfo info = sampleInfo,
    bool desktop = true,
    AppPrefs prefs = const AppPrefs(),
    bool withPano = false,
  }) async {
    t.view.physicalSize = const Size(1000, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    session = FakeAgentSession(
      info: info,
      capabilities: Capabilities(
        states: {
          ...caps().states,
          Cap.screenView: CapabilityState.available,
          Cap.screenControl: CapabilityState.available,
          if (withPano) Cap.clipboardRead: CapabilityState.available,
          if (withPano) Cap.clipboardWrite: CapabilityState.available,
        },
        sessionActive: true,
        user: 'İsmail',
      ),
    );
    peer = FakeScreenPeer();
    shell = FakeDesktopShell();
    local = FakeLocalClipboard();
    await t.pumpWidget(
      app(
        DeviceHarness(a),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [session]),
        screenPeer: () => peer,
        desktopShell: desktop ? shell : null,
        clipboard: local,
        prefs: prefs,
      ),
    );
    await settle(t);
    await t.tap(find.text('Ekran'));
    await settle(t);
    await t.tap(find.text('Yayını başlat'));
    await settle(t);
  }

  Future<void> click(WidgetTester t, {int buttons = kPrimaryButton}) async {
    final g = await t.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: buttons,
    );
    await g.down(t.getCenter(find.byKey(video)));
    await t.pump();
    await g.up();
    await settle(t);
    await g.removePointer();
  }

  Future<void> native(WidgetTester t, int code, bool down) async {
    shell.keysCtl.add((code: code, down: down));
    await t.pump();
  }

  List<Map<String, Object?>> ofType(String type) => [
    for (final j in peer.sentJson)
      if (j['t'] == type) j,
  ];

  MouseCursor cursor(WidgetTester t) => t
      .widget<MouseRegion>(
        find
            .ancestor(of: find.byKey(video), matching: find.byType(MouseRegion))
            .first,
      )
      .cursor;

  testWidgets('yakalama yayınla değil tıklamayla başlar; tıklama gider', (
    t,
  ) async {
    await start(t);
    expect(shell.calls, isEmpty);
    expect(cursor(t), isNot(SystemMouseCursors.none));
    await click(t);
    expect(shell.calls, ['start']);
    expect(shell.codes, kScanCodes.keys);
    expect(cursor(t), SystemMouseCursors.none);
    expect(ofType('button'), [
      {'t': 'button', 'b': 'left', 'down': true},
      {'t': 'button', 'b': 'left', 'down': false},
    ]);
    await click(t); // zaten yakalıyor
    expect(shell.calls, ['start']);
  });

  testWidgets('Pano menüsü: aktarım yakalamayı bitirir; eski ajanda yok', (
    t,
  ) async {
    await start(t);
    expect(find.byTooltip('Pano'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await start(t, withPano: true);
    await click(t);
    expect(shell.calls, ['start']);
    local.content = const ClipboardContent(text: 'gizli', sensitive: true);
    await t.tap(find.byTooltip('Pano'));
    await settle(t);
    expect(local.reads, isEmpty);
    await t.tap(find.text('Gönder'));
    await settle(t);
    // Soru açıkken tuşlar bu PC'de kalır.
    expect(shell.calls, ['start', 'stop']);
    await t.tap(find.text('Aktar'));
    await settle(t);
    expect(session.sentClipboard, [('gizli', true)]);
    session.remoteClipboard = const ClipboardContent(text: 'x');
    await t.tap(find.byTooltip('Pano'));
    await settle(t);
    await t.tap(find.text('Al'));
    await settle(t);
    expect(local.writes, [('x', false)]);
  });

  testWidgets('yakalanan tuş bir kez gider; Flutter\'dan gelen gönderilmez', (
    t,
  ) async {
    await start(t);
    await click(t);
    peer.sent.clear();
    await native(t, 0x1E, true);
    await t.sendKeyDownEvent(LogicalKeyboardKey.keyA);
    await t.sendKeyUpEvent(LogicalKeyboardKey.keyA);
    await native(t, 0x1E, false);
    expect(peer.sentJson, [
      {'t': 'key', 'code': 'KeyA', 'down': true},
      {'t': 'key', 'code': 'KeyA', 'down': false},
    ]);
  });

  testWidgets('yakalamadan önce gönderilmiş tuşun bırakılması da gider', (
    t,
  ) async {
    await start(t);
    await click(t);
    await native(t, 0x11D, true);
    await native(t, 0x11D, false); // bırakıldı; odak görüntüde
    await t.sendKeyDownEvent(LogicalKeyboardKey.keyA);
    await click(t);
    peer.sent.clear();
    await t.sendKeyUpEvent(LogicalKeyboardKey.keyA);
    expect(peer.sentJson, [
      {'t': 'key', 'code': 'KeyA', 'down': false},
    ]);
  });

  testWidgets('sağ Ctrl bırakır: releaseAll gider, imleç döner', (t) async {
    await start(t);
    await click(t);
    peer.sent.clear();
    await native(t, 0x11D, true);
    await native(t, 0x11D, false);
    await settle(t);
    expect(shell.calls, ['start', 'stop']);
    expect(peer.sentJson, [releaseAll]);
    expect(cursor(t), isNot(SystemMouseCursors.none));
    // Bıraktıktan sonra tuşlar eskisi gibi Flutter'dan gider.
    peer.sent.clear();
    await t.sendKeyEvent(LogicalKeyboardKey.keyA);
    expect(ofType('key'), hasLength(2));
  });

  testWidgets('sağ Ctrl basılıyken tıklama Ctrl+tık olur', (t) async {
    await start(t);
    await click(t);
    peer.sent.clear();
    await native(t, 0x11D, true);
    await click(t);
    await native(t, 0x11D, false);
    final sent = peer.sentJson.where((j) => j['t'] != 'move').toList();
    expect(sent, [
      {'t': 'key', 'code': 'ControlRight', 'down': true},
      {'t': 'button', 'b': 'left', 'down': true},
      {'t': 'button', 'b': 'left', 'down': false},
      {'t': 'key', 'code': 'ControlRight', 'down': false},
    ]);
    expect(shell.capturing, isTrue);
  });

  testWidgets('pencere arkaya düşünce ve odak kaybında biter', (t) async {
    await start(t);
    await click(t);
    peer.sent.clear();
    shell.deactivatedCtl.add(null);
    await settle(t);
    expect(peer.sentJson, contains(equals(releaseAll)));
    expect(cursor(t), isNot(SystemMouseCursors.none));

    await click(t);
    expect(shell.capturing, isTrue);
    peer.sent.clear();
    FocusManager.instance.primaryFocus!.unfocus();
    await settle(t);
    expect(shell.capturing, isFalse);
    expect(peer.sentJson, contains(equals(releaseAll)));
  });

  testWidgets('yayın durunca biter', (t) async {
    await start(t);
    await click(t);
    session.screenEventsCtl.add(const ScreenStopped('session_change'));
    await settle(t);
    expect(shell.capturing, isFalse);
  });

  testWidgets('parola penceresi görünmeden yakalama biter', (t) async {
    await start(t);
    await click(t);
    var shownAtStop = true;
    shell.onStop = () =>
        shownAtStop = find.text('Yönetici kontrolü').evaluate().isNotEmpty;
    session.screenEventsCtl.add(
      const ScreenElevationRequired(
        ElevationReason.elevatedWindow,
        ElevationMethod.password,
      ),
    );
    await settle(t);
    expect(find.text('Yönetici kontrolü'), findsOneWidget);
    expect(shell.capturing, isFalse);
    expect(shownAtStop, isFalse);
  });

  testWidgets('güvenli masaüstü onaysızken yakalama biter', (t) async {
    await start(t);
    await click(t);
    session.screenEventsCtl.add(const ScreenDesktopChanged(true));
    await settle(t);
    expect(shell.capturing, isFalse);
  });

  testWidgets('kurulamazsa bildirir, tuşlar eskisi gibi gider', (t) async {
    await start(t);
    shell.startResult = false;
    await click(t);
    expect(
      find.text("Klavye yakalanamadı; sistem kısayolları bu PC'de kalır"),
      findsOneWidget,
    );
    peer.sent.clear();
    await t.sendKeyEvent(LogicalKeyboardKey.keyA);
    expect(ofType('key'), hasLength(2));
  });

  testWidgets('"Tam ekran başlat" pencereyi büyütür ve yakalar', (t) async {
    await start(t, prefs: const AppPrefs(startFullscreen: true));
    expect(shell.calls, contains('fullscreen:true'));
    expect(shell.capturing, isTrue);
  });

  testWidgets('tam ekrana geçince başlar', (t) async {
    await start(t);
    await t.tap(find.byTooltip('Tam ekran'));
    await settle(t);
    expect(shell.capturing, isTrue);
  });

  testWidgets('Android hedefinde yakalama yok', (t) async {
    await start(t, info: androidInfo);
    await click(t);
    await t.tap(find.byTooltip('Tam ekran'));
    await settle(t);
    expect(shell.calls, isNot(contains('start')));
  });

  testWidgets('kabuk yoksa (telefon) bugünkü davranış', (t) async {
    await start(t, desktop: false);
    await click(t);
    await t.sendKeyEvent(LogicalKeyboardKey.keyA);
    expect(ofType('key'), hasLength(2));
    expect(ofType('releaseAll'), isEmpty);
  });

  testWidgets('Ctrl basılıyken ilk tıklama karşıda da Ctrl+tık olur', (
    t,
  ) async {
    await start(t);
    // Görüntüyü odakla, yakalamayı bırak.
    await click(t);
    shell.deactivatedCtl.add(null);
    await settle(t);
    peer.sent.clear();
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await click(t);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(peer.sentJson.where((j) => j['t'] != 'move'), [
      {'t': 'key', 'code': 'ControlLeft', 'down': true},
      releaseAll,
      {'t': 'key', 'code': 'ControlLeft', 'down': true},
      {'t': 'button', 'b': 'left', 'down': true},
      {'t': 'button', 'b': 'left', 'down': false},
      {'t': 'key', 'code': 'ControlLeft', 'down': false},
    ]);
  });

  testWidgets('dokunmatik yüzeyle kaydırma gönderilir', (t) async {
    await start(t);
    final g = await t.createGesture(kind: PointerDeviceKind.trackpad);
    final at = t.getCenter(find.byKey(video));
    await g.panZoomStart(at);
    await g.panZoomUpdate(at, pan: const Offset(0, -100)); // parmaklar yukarı
    await g.panZoomEnd();
    await t.pump();
    // Aşağı kaydırma: fare tekerleğinde de aşağı eksidir.
    expect(ofType('wheel'), hasLength(1));
    expect(ofType('wheel').single['dy'], -120);
  });

  group('üst çubuk', () {
    testWidgets('tam ekranda güvenli masaüstünde çubuk açık', (t) async {
      await start(t);
      await t.tap(find.byTooltip('Tam ekran'));
      await settle(t);
      expect(find.byTooltip('Tam ekrandan çık'), findsNothing);
      session.screenEventsCtl.add(const ScreenDesktopChanged(true));
      await settle(t);
      expect(find.byTooltip('Tam ekrandan çık'), findsOneWidget);
      session.screenEventsCtl.add(const ScreenDesktopChanged(false));
      await settle(t);
      expect(find.byTooltip('Tam ekrandan çık'), findsNothing);
    });

    testWidgets('tam ekranda bağlantı kopunca çubuk açık', (t) async {
      await start(t);
      await t.tap(find.byTooltip('Tam ekran'));
      await settle(t);
      session.drop();
      await t.pump();
      await t.pump();
      expect(find.byTooltip('Tam ekrandan çık'), findsOneWidget);
      expect(find.text('Durdur'), findsOneWidget);
    });

    const hint = 'Bırakmak için sağ Ctrl';

    testWidgets('Windows hedefinde PC düğmeleri; telefon düğmeleri yok', (
      t,
    ) async {
      await start(t);
      expect(find.byTooltip('Ctrl+Alt+Del gönder'), findsOneWidget);
      expect(find.byTooltip('Klavyeyi yakala'), findsOneWidget);
      expect(find.text(hint), findsNothing);
      expect(find.byType(SpecialKeysBar), findsNothing);
      expect(find.byTooltip('Klavye'), findsNothing);
      expect(find.byIcon(Icons.touch_app), findsNothing);
      await t.tap(find.byTooltip('Karşı PC\'yi kilitle'));
      await settle(t);
      expect(session.calls, contains('lock'));
    });

    testWidgets('yakalama düğmesi başlatır, ipucu gösterir ve bırakır', (
      t,
    ) async {
      await start(t);
      await t.tap(find.byTooltip('Klavyeyi yakala'));
      await settle(t);
      expect(shell.capturing, isTrue);
      expect(find.text(hint), findsOneWidget);
      await t.tap(find.byTooltip('Klavyeyi bırak'));
      await settle(t);
      expect(shell.capturing, isFalse);
      expect(find.text(hint), findsNothing);
    });

    testWidgets('Ctrl+Alt+Del: izin yok ve eski sürüm anlaşılır; yayın sürer', (
      t,
    ) async {
      await start(t);
      final sas = find.byTooltip('Ctrl+Alt+Del gönder');
      await t.tap(sas);
      await settle(t);
      expect(session.screenCalls.last, 'sas');
      expect(find.byType(SnackBar), findsNothing);

      session.sasError = const RcRemoteException('permission_denied', 'x', {
        'reason': 'sas_not_allowed',
      });
      await t.tap(sas);
      await settle(t);
      expect(
        find.text(
          "Karşı PC'de izin kapalı. O PC'de açın: Ayarlar → Bu PC'ye erişim "
          '→ Uzaktan Ctrl+Alt+Del.',
        ),
        findsOneWidget,
      );
      ScaffoldMessenger.of(t.element(sas)).clearSnackBars();
      await settle(t);

      session.sasError = const RcRemoteException('unknown_method', 'x');
      await t.tap(sas);
      await settle(t);
      expect(
        find.text(
          "Karşı PC'deki sürüm bunu desteklemiyor; o PC'yi güncelleyin.",
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    });

    testWidgets('tam ekran pencereyi büyütür, çıkınca ve kapanınca döner', (
      t,
    ) async {
      await start(t);
      await t.tap(find.byTooltip('Tam ekran'));
      await settle(t);
      expect(shell.calls, contains('fullscreen:true'));
      session.screenEventsCtl.add(const ScreenStopped('error'));
      await settle(t);
      expect(shell.calls.last, 'fullscreen:false');
    });

    testWidgets('tam ekranda gizlenir, imleç üst kenardayken açılır', (
      t,
    ) async {
      await start(t);
      await t.tap(find.byTooltip('Tam ekran'));
      await settle(t);
      final bar = find.byTooltip('Ctrl+Alt+Del gönder');
      expect(bar, findsNothing);
      expect(find.byIcon(Icons.menu), findsNothing);
      final g = await t.createGesture(kind: PointerDeviceKind.mouse);
      await g.addPointer(location: const Offset(500, 400));
      await g.moveTo(const Offset(500, 1));
      await settle(t);
      expect(bar, findsOneWidget);
      await g.moveTo(t.getCenter(bar)); // çubuğun üstünde açık kalır
      await settle(t);
      expect(bar, findsOneWidget);
      await g.moveTo(const Offset(500, 300));
      await settle(t);
      expect(bar, findsNothing);
      await g.moveTo(const Offset(500, 0));
      await settle(t);
      await t.tap(find.byTooltip('Tam ekrandan çık'));
      await settle(t);
      expect(shell.calls, contains('fullscreen:false'));
      expect(bar, findsOneWidget);
      await g.removePointer();
    });

    testWidgets('Android hedefinde PC düğmeleri yok', (t) async {
      await start(t, info: androidInfo);
      expect(find.byTooltip('Ctrl+Alt+Del gönder'), findsNothing);
      expect(find.byTooltip('Klavyeyi yakala'), findsNothing);
    });

    testWidgets('kabuk yoksa çubuk değişmez', (t) async {
      await start(t, desktop: false);
      expect(find.byTooltip('Ctrl+Alt+Del gönder'), findsNothing);
      expect(find.byType(SpecialKeysBar), findsOneWidget);
      expect(find.byTooltip('Klavye'), findsOneWidget);
    });
  });
}
