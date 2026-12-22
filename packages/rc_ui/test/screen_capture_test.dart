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

  const video = Key('screenVideo');
  const releaseAll = {'t': 'releaseAll'};

  Future<void> start(
    WidgetTester t, {
    DeviceInfo info = sampleInfo,
    bool desktop = true,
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
        },
        sessionActive: true,
        user: 'İsmail',
      ),
    );
    peer = FakeScreenPeer();
    shell = FakeDesktopShell();
    await t.pumpWidget(
      app(
        DevicePanelScreen(agent: a),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [session]),
        screenPeer: () => peer,
        desktopShell: desktop ? shell : null,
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
}
