import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

Capabilities screenCaps({bool view = true}) => Capabilities(
  states: {
    ...caps().states,
    Cap.screenView: view
        ? CapabilityState.available
        : CapabilityState.unsupported,
    Cap.screenControl: view
        ? CapabilityState.available
        : CapabilityState.unsupported,
  },
  sessionActive: true,
  user: 'İsmail',
);

void main() {
  final a = agent('pc-1');
  late FakeAgentSession session;
  late FakeScreenPeer peer;

  Future<void> openPanel(WidgetTester t, {bool view = true}) async {
    t.view.physicalSize = const Size(1000, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    session = FakeAgentSession(capabilities: screenCaps(view: view));
    peer = FakeScreenPeer();
    await t.pumpWidget(
      app(
        DevicePanelScreen(agent: a),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [session]),
        screenPeer: () => peer,
      ),
    );
    await settle(t);
  }

  Future<void> startStream(WidgetTester t) async {
    await openPanel(t);
    await t.tap(find.text('Ekran'));
    await settle(t);
    await t.tap(find.text('Yayını başlat'));
    await settle(t);
  }

  testWidgets('screen tab hidden without screen.view', (t) async {
    await openPanel(t, view: false);
    expect(find.text('Ekran'), findsNothing);
  });

  testWidgets('start shows live view and stats', (t) async {
    await startStream(t);
    expect(session.screenCalls, ['start:0:medium', 'answer:v=0 cevap']);
    expect(peer.offer, 'v=0 teklif');
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    peer.statsCtl.add(const ScreenStats(fps: 30, latencyMs: 42));
    await t.pump();
    await t.pump();
    expect(find.text('30 fps · 42 ms'), findsOneWidget);
  });

  testWidgets('tab passes chosen monitor and quality', (t) async {
    await openPanel(t);
    await t.tap(find.text('Ekran'));
    await settle(t);
    await t.tap(find.text('Monitör 2 · 1280×1024'));
    await t.tap(find.text('Yüksek'));
    await t.tap(find.text('Yayını başlat'));
    await settle(t);
    expect(session.screenCalls.first, 'start:1:high');
  });

  testWidgets('touch tap sends move and click', (t) async {
    await startStream(t);
    await t.tapAt(t.getCenter(find.byKey(const Key('screenVideo'))));
    await t.pump();
    final js = peer.sentJson;
    expect(js, hasLength(3));
    expect(js[0]['t'], 'move');
    expect(js[0]['x'] as double, closeTo(0.5, 0.01));
    expect(js[0]['y'] as double, closeTo(0.5, 0.01));
    expect(js.sublist(1), [
      {'t': 'button', 'b': 'left', 'down': true},
      {'t': 'button', 'b': 'left', 'down': false},
    ]);
  });

  testWidgets('sticky ctrl applies to next key then releases', (t) async {
    await startStream(t);
    await t.tap(find.text('Ctrl'));
    await t.pump();
    await t.tap(find.text('Esc'));
    await t.pump();
    Map<String, Object?> k(String c, bool d) => {
      't': 'key',
      'code': c,
      'down': d,
    };
    expect(peer.sentJson, [
      k('ControlLeft', true),
      k('Escape', true),
      k('Escape', false),
      k('ControlLeft', false),
    ]);
    peer.sent.clear();
    await t.tap(find.text('Tab'));
    await t.pump();
    expect(peer.sentJson, [k('Tab', true), k('Tab', false)]);
  });

  testWidgets('soft keyboard text sends text event', (t) async {
    await startStream(t);
    await t.enterText(find.byKey(const Key('softKeyboard')), 'merhaba');
    await t.pump();
    expect(peer.sentJson, [
      {'t': 'text', 's': 'merhaba'},
    ]);
  });

  Future<void> requireElevation(
    WidgetTester t, [
    ElevationMethod m = ElevationMethod.password,
  ]) async {
    session.screenEventsCtl.add(
      ScreenElevationRequired(ElevationReason.secureDesktop, m),
    );
    await t.pump();
    await t.pump();
  }

  testWidgets('elevation required with password shows dialog and sends '
      'elevate', (t) async {
    await startStream(t);
    await requireElevation(t);
    await settle(t);
    expect(find.text('Yönetici kontrolü'), findsOneWidget);
    await t.enterText(find.byKey(const Key('elevationPassword')), 'gizli');
    await t.tap(find.text('Onayla'));
    await settle(t);
    expect(session.screenCalls.last, 'elevate:gizli');
    expect(find.text('Yönetici kontrolü'), findsNothing);
    session.screenEventsCtl.add(const ScreenElevated());
    await settle(t);
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
  });

  testWidgets('secure desktop without approval hides video', (t) async {
    await startStream(t);
    session.screenEventsCtl.add(const ScreenDesktopChanged(true));
    await settle(t);
    expect(find.byKey(const Key('fakeVideo')), findsNothing);
    expect(find.textContaining('güvenli masaüstü'), findsOneWidget);
  });

  testWidgets('bad password shows remaining attempts', (t) async {
    await startStream(t);
    session.elevateErrors.add(
      const RcRemoteException('permission_denied', 'Parola yanlış', {
        'reason': 'bad_password',
        'remainingAttempts': 3,
      }),
    );
    await requireElevation(t);
    await settle(t);
    await t.enterText(find.byKey(const Key('elevationPassword')), 'yanlış');
    await t.tap(find.text('Onayla'));
    await settle(t);
    expect(find.text('Parola yanlış. Kalan deneme: 3'), findsOneWidget);
  });

  testWidgets('locked out shows wait', (t) async {
    await startStream(t);
    session.elevateErrors.add(
      const RcRemoteException('unavailable', 'kilitli', {
        'reason': 'locked_out',
        'retryAfter': 280,
      }),
    );
    await requireElevation(t);
    await settle(t);
    await t.enterText(find.byKey(const Key('elevationPassword')), 'x');
    await t.tap(find.text('Onayla'));
    await settle(t);
    expect(
      find.text('Çok fazla hatalı deneme. 4 dk 40 sn sonra yeniden deneyin.'),
      findsOneWidget,
    );
  });

  testWidgets('prompt method shows waiting countdown', (t) async {
    await startStream(t);
    session.elevateGate = Completer<void>();
    await requireElevation(t, ElevationMethod.prompt);
    await t.pump();
    expect(find.text("PC'de onay bekleniyor… 60 sn"), findsOneWidget);
    expect(session.screenCalls.last, 'elevate:null');
    await t.pump(const Duration(seconds: 1));
    expect(find.text("PC'de onay bekleniyor… 59 sn"), findsOneWidget);
    session.elevateErrors.add(
      const RcRemoteException('permission_denied', 'red', {
        'reason': 'rejected',
      }),
    );
    session.elevateGate!.complete();
    await settle(t);
    expect(find.textContaining('PC\'de onay bekleniyor'), findsNothing);
    expect(
      find.text("Yönetici kontrolü için onay gerekli · PC'de reddedildi"),
      findsOneWidget,
    );
  });

  testWidgets('stopped event returns to tab with reason', (t) async {
    await startStream(t);
    session.screenEventsCtl.add(const ScreenStopped('helper_exit'));
    await settle(t);
    expect(find.byKey(const Key('fakeVideo')), findsNothing);
    expect(find.text('Yayını başlat'), findsOneWidget);
    expect(find.text("PC'deki ekran yardımcısı kapandı"), findsOneWidget);
    expect(peer.closed, isTrue);
    expect(session.screenCalls, isNot(contains('stop')));
  });

  testWidgets('stop button stops stream and releases', (t) async {
    await startStream(t);
    await t.tap(find.text('Durdur'));
    await settle(t);
    expect(session.screenCalls.last, 'stop');
    expect(peer.sentJson.last, {'t': 'releaseAll'});
    expect(find.text('Yayın durduruldu'), findsOneWidget);
  });

  testWidgets('app paused stops stream and releases keys', (t) async {
    await startStream(t);
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(t);
    expect(peer.sentJson.last, {'t': 'releaseAll'});
    expect(session.screenCalls.last, 'stop');
    // Arka plandayken kare çizilmez; görünür olunca neden gösterilir.
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(t);
    expect(
      find.text('Uygulama arka plana geçtiği için yayın durdu'),
      findsOneWidget,
    );
  });

  testWidgets('start error shown in view', (t) async {
    await openPanel(t);
    session.screenStartError = const RcRemoteException(
      'unavailable',
      'meşgul',
      {'reason': 'busy'},
    );
    await t.tap(find.text('Ekran'));
    await settle(t);
    await t.tap(find.text('Yayını başlat'));
    await settle(t);
    expect(find.text('Başka bir ekran yayını sürüyor'), findsOneWidget);
  });

  test('latency sums half rtt, jitter buffer and decode', () {
    expect(
      latencyMs(
        roundTripTime: 0.010,
        jitterBufferDelay: 3.0,
        jitterBufferEmittedCount: 100,
        totalDecodeTime: 0.5,
        framesDecoded: 100,
      ),
      40,
    );
    expect(latencyMs(), 0);
    expect(latencyMs(jitterBufferDelay: 1, jitterBufferEmittedCount: 0), 0);
  });

  testWidgets('leaving while start is pending stops the late stream', (
    t,
  ) async {
    await openPanel(t);
    session.startGate = Completer<void>();
    await t.tap(find.text('Ekran'));
    await settle(t);
    await t.tap(find.text('Yayını başlat'));
    await t.pump();
    await t.pump();
    expect(session.screenCalls, ['start:0:medium']);
    await t.binding.handlePopRoute();
    await settle(t);
    session.startGate!.complete();
    await settle(t);
    final i = session.screenCalls.indexOf('started');
    expect(i, isNonNegative);
    expect(
      session.screenCalls.sublist(i),
      contains('stop'),
      reason: 'ajan teklifi geldikten sonra yayın durdurulmalı',
    );
    expect(session.screenCalls, isNot(contains(startsWith('answer'))));
  });

  List<String> mockSystemUi(WidgetTester t) {
    final modes = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
          modes.add(call.arguments as String);
        }
        return null;
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    return modes;
  }

  testWidgets('fullscreen hides top bar and keeps keys bar', (t) async {
    final modes = mockSystemUi(t);
    await startStream(t);
    await t.tap(find.byTooltip('Tam ekran'));
    await settle(t);
    expect(modes.last, 'SystemUiMode.immersiveSticky');
    expect(find.text('Durdur'), findsNothing);
    expect(find.text('Esc'), findsOneWidget);
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    expect(find.byTooltip('Menü'), findsOneWidget);
  });

  testWidgets('menu button shows controls in fullscreen', (t) async {
    final modes = mockSystemUi(t);
    await startStream(t);
    await t.tap(find.byTooltip('Tam ekran'));
    await settle(t);
    await t.tap(find.byTooltip('Menü'));
    await settle(t);
    expect(find.text('Durdur'), findsOneWidget);
    await t.tap(find.byTooltip('Tam ekrandan çık'));
    await settle(t);
    expect(modes.last, 'SystemUiMode.edgeToEdge');
    expect(find.text('Durdur'), findsOneWidget);
    expect(find.byTooltip('Menü'), findsNothing);
  });

  testWidgets('leaving fullscreen view restores system ui', (t) async {
    final modes = mockSystemUi(t);
    await startStream(t);
    await t.tap(find.byTooltip('Tam ekran'));
    await settle(t);
    await t.tap(find.byTooltip('Menü'));
    await settle(t);
    await t.tap(find.text('Durdur'));
    await settle(t);
    expect(find.text('Yayını başlat'), findsOneWidget);
    expect(modes.last, 'SystemUiMode.edgeToEdge');
  });

  testWidgets('admin connect passes hideIndicator and asks approval', (
    t,
  ) async {
    await openPanel(t);
    await t.tap(find.text('Ekran'));
    await settle(t);
    await t.tap(find.text('Yönetici olarak bağlan'));
    await t.pump();
    await t.tap(find.text('Yayını başlat'));
    await settle(t);
    expect(session.screenCalls.first, 'start:0:medium:hidden');
    session.screenEventsCtl.add(
      const ScreenElevationRequired(
        ElevationReason.adminSession,
        ElevationMethod.password,
      ),
    );
    await settle(t);
    expect(find.text('Yönetici kontrolü'), findsOneWidget);
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    await t.enterText(find.byKey(const Key('elevationPassword')), 'gizli');
    await t.tap(find.text('Onayla'));
    await settle(t);
    session.screenEventsCtl.add(const ScreenElevated());
    await settle(t);
    expect(find.text("PC'deki gösterge kapatıldı"), findsOneWidget);
  });

  testWidgets('indicator not allowed error shown', (t) async {
    await openPanel(t);
    session.screenStartError = const RcRemoteException(
      'permission_denied',
      'izin yok',
      {'reason': 'indicator_not_allowed'},
    );
    await t.tap(find.text('Ekran'));
    await settle(t);
    await t.tap(find.text('Yönetici olarak bağlan'));
    await t.pump();
    await t.tap(find.text('Yayını başlat'));
    await settle(t);
    expect(
      find.textContaining('göstergeyi gizlemeye izin vermiyor'),
      findsOneWidget,
    );
  });
}
