import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/screen/screen_top_bar.dart';

import 'fake_admin.dart';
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
    Cap.screenRecord: view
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

  Future<void> openPanel(
    WidgetTester t, {
    bool view = true,
    AdminGateway? admin,
    AppPrefs prefs = const AppPrefs(),
    FakePrefsStore? prefsStore,
    FakeTray? tray,
    bool adminMode = false,
    bool remote = false,
    QuickApprover? approver,
  }) async {
    t.view.physicalSize = const Size(1000, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final base = screenCaps(view: view);
    session = FakeAgentSession(
      capabilities: Capabilities(
        states: {
          ...base.states,
          if (adminMode) Cap.adminElevation: CapabilityState.available,
          if (remote) Cap.adminRemote: CapabilityState.available,
        },
        sessionActive: base.sessionActive,
        user: base.user,
      ),
    );
    peer = FakeScreenPeer();
    await t.pumpWidget(
      app(
        DeviceHarness(a),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [session]),
        screenPeer: () => peer,
        downloadSink: FakeDownloadSink(Directory.systemTemp),
        admin: admin,
        prefs: prefs,
        prefsStore: prefsStore,
        tray: tray,
        approver: approver,
      ),
    );
    await settle(t);
  }

  Future<void> startStream(
    WidgetTester t, {
    FakeTray? tray,
    bool adminMode = false,
    AppPrefs prefs = const AppPrefs(),
    QuickApprover? approver,
  }) async {
    await openPanel(
      t,
      tray: tray,
      adminMode: adminMode,
      prefs: prefs,
      approver: approver,
    );
    await t.tap(find.text('Ekran'));
    await settle(t);
    await t.tap(find.text('Yayını başlat'));
    await settle(t);
  }

  testWidgets('kayıt: önce cihaza bildirilir, süre görünür, durunca söylenir', (
    t,
  ) async {
    await startStream(t);
    session.recordError = const RcRemoteException('unavailable', 'yok', {
      'reason': 'no_indicator',
    });
    await t.tap(find.byTooltip('Ekranı kaydet'));
    await settle(t);
    expect(find.textContaining('"kaydediliyor" yazısını'), findsOneWidget);
    expect(find.byTooltip('Ekranı kaydet'), findsOneWidget);

    session.recordError = null;
    await t.tap(find.byTooltip('Ekranı kaydet'));
    await settle(t);
    expect(session.screenCalls.last, 'record:true');
    expect(find.text('00:00'), findsOneWidget);

    await t.tap(find.byTooltip('Kaydı durdur ve kaydet'));
    await t.pump();
    expect(session.screenCalls.last, 'record:false');
    peer.recordCtl.add(null); // ajan kanalı kapattı
    await settle(t);
    expect(find.byTooltip('Ekranı kaydet'), findsOneWidget);
    await t.pump(const Duration(seconds: 12)); // sıradaki bildirimler
    await settle(t);
    await t.pump(kRecordDrain);
  });

  testWidgets('yayın bitince süren kayıt da biter', (t) async {
    await startStream(t);
    await t.tap(find.byTooltip('Ekranı kaydet'));
    await settle(t);
    session.screenEventsCtl.add(const ScreenStopped('ice'));
    await settle(t);
    expect(session.screenCalls, isNot(contains('record:false')));
    expect(peer.closed, isTrue);
  });

  testWidgets('hiç kare gelmezse siyah ekran yerine açıklama', (t) async {
    await startStream(t);
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    await t.pump(kScreenNoVideoAfter);
    expect(find.textContaining('görüntü gelmiyor'), findsOneWidget);
    peer.statsCtl.add(const ScreenStats(fps: 30, latencyMs: 40));
    await settle(t);
    expect(find.textContaining('görüntü gelmiyor'), findsNothing);
    // Bir kez kare geldiyse duran görüntü uyarı sayılmaz.
    peer.statsCtl.add(const ScreenStats(fps: 0, latencyMs: 40));
    await t.pump(kScreenNoVideoAfter * 2);
    expect(find.textContaining('görüntü gelmiyor'), findsNothing);
  });

  group('ayarlar', () {
    Future<void> start(
      WidgetTester t,
      AppPrefs prefs, {
      FakePrefsStore? store,
      String? pick,
    }) async {
      await openPanel(t, prefs: prefs, prefsStore: store);
      await t.tap(find.text('Ekran'));
      await settle(t);
      if (pick != null) {
        await t.tap(find.text(pick));
        await settle(t);
      }
      await t.tap(find.text('Yayını başlat'));
      await settle(t);
    }

    testWidgets('kalite: cihaza özel, sonra varsayılan', (t) async {
      await start(
        t,
        const AppPrefs(
          quality: ScreenQuality.high,
          deviceQuality: {'pc-1': ScreenQuality.low},
        ),
      );
      expect(session.screenCalls.first, 'start:0:low');
      await t.pumpWidget(const SizedBox());
      await start(t, const AppPrefs(quality: ScreenQuality.high));
      expect(session.screenCalls.first, 'start:0:high');
    });

    testWidgets('ekrandaki seçim yalnız o yayını etkiler', (t) async {
      final store = FakePrefsStore();
      await start(t, const AppPrefs(), store: store, pick: 'Yüksek');
      expect(session.screenCalls.first, 'start:0:high');
      final c = ProviderScope.containerOf(t.element(find.byType(RcApp)));
      expect(c.read(appPrefsProvider).quality, ScreenQuality.medium);
      expect(c.read(appPrefsProvider).deviceQuality, isEmpty);
    });

    testWidgets('tam ekran başlat', (t) async {
      await start(t, const AppPrefs(startFullscreen: true));
      expect(find.byType(ScreenTopBar), findsNothing);
      expect(find.byTooltip('Menü'), findsOneWidget);
      // Çıkılınca kendiliğinden geri dönmez.
      await t.tap(find.byTooltip('Menü'));
      await settle(t);
      await t.tap(find.text('Tam ekrandan çık'));
      await settle(t);
      expect(find.byType(ScreenTopBar), findsOneWidget);
    });

    testWidgets('yayın bilgisi gizlenir', (t) async {
      for (final show in [true, false]) {
        await start(t, AppPrefs(showStats: show));
        peer.statsCtl.add(const ScreenStats(fps: 30, latencyMs: 42));
        await t.pump();
        await t.pump();
        expect(
          find.textContaining('fps'),
          show ? findsOneWidget : findsNothing,
        );
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('dokunma şekli ilk kip olur, değişince hatırlanır', (t) async {
      final store = FakePrefsStore();
      await start(
        t,
        const AppPrefs(touchMode: TouchMode.touchpad),
        store: store,
      );
      final bar = find.byType(ScreenTopBar);
      expect(t.widget<ScreenTopBar>(bar).touchMode, TouchMode.touchpad);
      t.widget<ScreenTopBar>(bar).onMode(TouchMode.direct);
      await settle(t);
      expect(t.widget<ScreenTopBar>(bar).touchMode, TouchMode.direct);
      expect(store.last.touchMode, TouchMode.direct);
    });

    testWidgets('üst çubuk temanın kahraman renginde', (t) async {
      await start(t, const AppPrefs(theme: RcThemeId.forest));
      final c = RcColors.of(t.element(find.byType(ScreenTopBar)));
      final m = t.widget<Material>(
        find
            .descendant(
              of: find.byType(ScreenTopBar),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(m.color, c.hero);
    });
  });

  testWidgets('screen tab hidden without screen.view', (t) async {
    await openPanel(t, view: false);
    expect(find.text('Ekran'), findsNothing);
  });

  testWidgets("bu PC'nin kendi ekranı başlatılamaz", (t) async {
    await openPanel(t, admin: adminOf('pc-1'));
    await t.tap(find.text('Ekran'));
    await settle(t);
    expect(
      find.text("Bu PC'nin kendi ekranı kontrol edilemez."),
      findsOneWidget,
    );
    await t.tap(find.text('Yayını başlat'));
    await settle(t);
    expect(session.screenCalls, isEmpty);
    expect(find.byKey(const Key('fakeVideo')), findsNothing);
  });

  testWidgets('başka bir PC başlatılabilir', (t) async {
    await openPanel(t, admin: adminOf('pc-2'));
    await t.tap(find.text('Ekran'));
    await settle(t);
    expect(find.textContaining('kendi ekranı'), findsNothing);
    await t.tap(find.text('Yayını başlat'));
    await settle(t);
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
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

  testWidgets('mouse side buttons are forwarded', (t) async {
    await startStream(t);
    final g = await t.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kBackMouseButton,
    );
    await g.down(t.getCenter(find.byKey(const Key('screenVideo'))));
    await g.up();
    await t.pump();
    expect(peer.sentJson.sublist(1), [
      {'t': 'button', 'b': 'back', 'down': true},
      {'t': 'button', 'b': 'back', 'down': false},
    ]);
  });

  List<Map<String, Object?>> buttons() => [
    for (final j in peer.sentJson)
      if (j['t'] == 'button') j,
  ];

  Future<TestGesture> dragOnVideo(WidgetTester t) async {
    final c = t.getCenter(find.byKey(const Key('screenVideo')));
    final g = await t.startGesture(c);
    await g.moveTo(c + const Offset(40, 0));
    await t.pump();
    expect(buttons(), [
      {'t': 'button', 'b': 'left', 'down': true},
    ]);
    return g;
  }

  testWidgets('switching touch mode mid-drag releases left button', (t) async {
    await startStream(t);
    final g = await dragOnVideo(t);
    await t.tap(find.byTooltip('Doğrudan'));
    await t.pump();
    expect(buttons().last, {'t': 'button', 'b': 'left', 'down': false});
    await g.up();
    await t.pump();
    expect(
      buttons(),
      hasLength(2),
      reason: 'parmak kalkınca ikinci bırakma yok',
    );
  });

  testWidgets('stop mid-drag releases left button', (t) async {
    await startStream(t);
    final g = await dragOnVideo(t);
    await t.tap(find.text('Durdur'));
    await settle(t);
    expect(buttons().last, {'t': 'button', 'b': 'left', 'down': false});
    await g.up();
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

  testWidgets('kısayol tuşları gizlenir, kilitli Ctrl bırakılır, hatırlanır', (
    t,
  ) async {
    final store = FakePrefsStore();
    await openPanel(t, prefsStore: store);
    await t.tap(find.text('Ekran'));
    await settle(t);
    await t.tap(find.text('Yayını başlat'));
    await settle(t);
    await t.tap(find.text('Ctrl'));
    await t.pump();
    await t.tap(find.text('Ctrl'));
    await t.pump();
    expect(peer.sentJson.last, {
      't': 'key',
      'code': 'ControlLeft',
      'down': true,
    });
    await t.tap(find.byTooltip('Kısayol tuşlarını gizle'));
    await settle(t);
    expect(find.text('Esc'), findsNothing);
    expect(peer.sentJson.last, {
      't': 'key',
      'code': 'ControlLeft',
      'down': false,
    });
    expect(store.last.showKeysBar, isFalse);
    // Tam ekranda da gizli; menüden geri gelir.
    await t.tap(find.byTooltip('Tam ekran'));
    await settle(t);
    expect(find.text('Esc'), findsNothing);
    await t.tap(find.byTooltip('Menü'));
    await settle(t);
    await t.tap(find.byTooltip('Kısayol tuşlarını göster'));
    await settle(t);
    expect(find.text('Esc'), findsOneWidget);
    expect(store.last.showKeysBar, isTrue);
  });

  testWidgets('gizli kısayol tuşları yeni yayında da gizli', (t) async {
    await openPanel(t, prefs: const AppPrefs(showKeysBar: false));
    await t.tap(find.text('Ekran'));
    await settle(t);
    await t.tap(find.text('Yayını başlat'));
    await settle(t);
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    expect(find.text('Esc'), findsNothing);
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
    expect(find.text('Yönetici Modu'), findsOneWidget);
    await t.enterText(find.byKey(const Key('elevationPassword')), 'gizli');
    await t.tap(find.text('Onayla'));
    await settle(t);
    expect(session.screenCalls.last, 'elevate:gizli');
    expect(find.text('Yönetici Modu'), findsNothing);
    session.screenEventsCtl.add(const ScreenElevated());
    await settle(t);
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
  });

  for (final signature in ['imza', null]) {
    testWidgets('canlı ekranda parmak izi: ${signature ?? 'vazgeçildi'}', (
      t,
    ) async {
      final f = FakeApprover()
        ..keys.add('pc-1')
        ..signature = signature;
      await startStream(
        t,
        adminMode: true,
        approver: f,
        prefs: const AppPrefs(approveBy: ApproveBy.any),
      );
      session.elevation.key = true;
      await requireElevation(t);
      await settle(t);
      expect(f.signed.single, startsWith('rc-elevation\npc-1\n'));
      final pw = find.byKey(const Key('elevationPassword'));
      if (signature != null) {
        expect(pw, findsNothing);
        expect(session.elevation.active, isTrue);
      } else {
        await t.enterText(pw, FakeElevation.password);
        await t.tap(find.text('Onayla'));
        await settle(t);
        expect(session.elevation.calls.last, startsWith('key:QUJD'));
      }
      expect(session.screenCalls.last, startsWith('elevate:'));
      session.screenEventsCtl.add(const ScreenElevated());
      await settle(t);
      expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    });
  }

  testWidgets('onay penceresi uygulamayı duraklatırsa yayın sürer', (t) async {
    final gate = Completer<void>();
    final f = FakeApprover()
      ..keys.add('pc-1')
      ..gate = gate;
    await startStream(
      t,
      adminMode: true,
      approver: f,
      prefs: const AppPrefs(approveBy: ApproveBy.any),
    );
    session.elevation.key = true;
    await requireElevation(t);
    void life(AppLifecycleState s) =>
        t.binding.handleAppLifecycleStateChanged(s);
    life(AppLifecycleState.inactive);
    life(AppLifecycleState.hidden);
    life(AppLifecycleState.paused);
    await t.pump();
    life(AppLifecycleState.hidden);
    life(AppLifecycleState.inactive);
    life(AppLifecycleState.resumed);
    gate.complete();
    await settle(t);
    session.screenEventsCtl.add(const ScreenElevated());
    await settle(t);
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    expect(session.elevation.active, isTrue);
  });

  testWidgets('süre sınırı olan bilgisayarda yönetici hesabı sorulur', (
    t,
  ) async {
    await startStream(t, adminMode: true);
    session.elevation.accountRequired = true;
    await requireElevation(t, ElevationMethod.prompt);
    await settle(t);
    await t.enterText(find.byKey(const Key('elevationAccount')), 'yonetici');
    await t.enterText(find.byKey(const Key('elevationPassword')), 'gizli');
    await t.tap(find.text('Onayla'));
    await settle(t);
    expect(session.elevation.calls.last, 'begin:yonetici:gizli');
    expect(session.screenCalls.last, 'elevate:null');
    expect(find.text('Yönetici Modu'), findsNothing);
  });

  testWidgets('secure desktop without approval hides video', (t) async {
    await startStream(t);
    session.screenEventsCtl.add(const ScreenDesktopChanged(true));
    await settle(t);
    expect(find.byKey(const Key('fakeVideo')), findsNothing);
    expect(find.textContaining('yönetici sorusu açık'), findsOneWidget);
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
      find.text(
        'Çok fazla yanlış deneme oldu. 4 dk 40 sn sonra yeniden deneyin.',
      ),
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

  testWidgets('pencere saat yanına inince yayın durur', (t) async {
    final tray = FakeTray();
    await startStream(t, tray: tray);
    expect(session.screenCalls.last, isNot('stop'));
    tray.hidden_.add(null);
    await settle(t);
    expect(session.screenCalls.last, 'stop');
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
    await t.tap(find.text('Tam ekrandan çık'));
    await settle(t);
    expect(modes.last, 'SystemUiMode.edgeToEdge');
    expect(find.text('Durdur'), findsOneWidget);
    expect(find.byTooltip('Menü'), findsNothing);
  });

  testWidgets(
    'tam ekranda ilk geri yalnız tam ekrandan çıkar, ikincisi kapatır',
    (t) async {
      final modes = mockSystemUi(t);
      await startStream(t);
      await t.tap(find.byTooltip('Tam ekran'));
      await settle(t);
      await t.binding.handlePopRoute();
      await settle(t);
      expect(modes.last, 'SystemUiMode.edgeToEdge');
      expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
      expect(find.text('Durdur'), findsOneWidget);
      expect(session.screenCalls, isNot(contains('stop')));
      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.byKey(const Key('fakeVideo')), findsNothing);
      expect(session.screenCalls, contains('stop'));
    },
  );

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
    expect(find.text('Yönetici Modu'), findsOneWidget);
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    await t.enterText(find.byKey(const Key('elevationPassword')), 'gizli');
    await t.tap(find.text('Onayla'));
    await settle(t);
    session.screenEventsCtl.add(const ScreenElevated());
    await settle(t);
    expect(find.text("PC'deki gösterge kapatıldı"), findsOneWidget);
  });

  testWidgets('3.0: parola yayından önce sorulur; vazgeçilirse yayın başlamaz; '
      'süre dolunca yayın sürer', (t) async {
    await openPanel(t, adminMode: true);
    await t.tap(find.text('Ekran'));
    await settle(t);
    await t.tap(find.text('Yönetici olarak bağlan'));
    await t.pump();
    await t.tap(find.text('Yayını başlat'));
    await settle(t);
    expect(session.screenCalls, isEmpty);
    await t.tap(find.text('İptal'));
    await settle(t);
    expect(session.screenCalls, isEmpty);

    await t.tap(find.text('Yayını başlat'));
    await settle(t);
    await t.enterText(find.byKey(const Key('elevationPassword')), 'gizli');
    await t.tap(find.text('Onayla'));
    await settle(t);
    expect(session.screenCalls.first, 'start:0:medium:hidden');
    peer.stateCtl.add(PeerState.connected);
    session.screenEventsCtl.add(const ScreenElevated());
    await settle(t);
    session.elevation.set(false);
    await settle(t);
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    expect(session.screenCalls, isNot(contains('stop')));
    expect(find.text('Yönetici Modu kapandı. Yayın sürüyor'), findsWidgets);
    session.screenEventsCtl.add(
      const ScreenElevationRequired(
        ElevationReason.elevatedWindow,
        ElevationMethod.password,
      ),
    );
    await settle(t);
    expect(find.byKey(const Key('elevationPassword')), findsOneWidget);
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
      find.textContaining('bu yazıyı gizlemeye izin vermiyor'),
      findsOneWidget,
    );
    // Yayın buradan göstergeyle açılır; gösterge kapandı denmez.
    session.screenStartError = null;
    await t.tap(find.text('Göstergeyle başlat'));
    await settle(t);
    expect(session.screenCalls.last, startsWith('answer'));
    expect(session.screenCalls, contains('start:0:medium'));
    session.screenEventsCtl.add(const ScreenElevated());
    await settle(t);
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    expect(find.text("PC'deki gösterge kapatıldı"), findsNothing);
  });

  group('Yönetici Modu açıkken gösterge (ADR-0029)', () {
    Future<void> open(WidgetTester t, {required bool allowed}) async {
      await openPanel(t, adminMode: true, remote: true);
      session.elevation.set(true);
      session.admin.events_.add(
        RcEvent('admin.settings.changed', {
          'elevationMethod': 'password',
          'allowHiddenIndicator': allowed,
        }),
      );
      await t.tap(find.text('Ekran'));
      await settle(t);
      session.admin.events_.add(
        RcEvent('admin.settings.changed', {
          'elevationMethod': 'password',
          'allowHiddenIndicator': allowed,
        }),
      );
      await settle(t);
    }

    SwitchListTile row(WidgetTester t) => t.widget(find.byType(SwitchListTile));

    testWidgets('izin varsa göstergesiz bağlanma seçili gelir', (t) async {
      await open(t, allowed: true);
      expect(row(t).value, isTrue);
      await t.tap(find.text('Yayını başlat'));
      await settle(t);
      expect(session.screenCalls.first, 'start:0:medium:hidden');
    });

    testWidgets('kullanıcı seçimi kaldırabilir', (t) async {
      await open(t, allowed: true);
      await t.tap(find.text('Yönetici olarak bağlan'));
      await settle(t);
      await t.tap(find.text('Yayını başlat'));
      await settle(t);
      expect(session.screenCalls.first, 'start:0:medium');
    });

    testWidgets('Yönetici Modu kapalıyken izin tek başına seçtirmez', (
      t,
    ) async {
      await open(t, allowed: true);
      session.elevation.set(false);
      await settle(t);
      expect(row(t).value, isFalse);
    });

    testWidgets('izin yoksa seçilemez, nedeni yazar ve yayın yine açılır', (
      t,
    ) async {
      await open(t, allowed: false);
      expect(row(t).onChanged, isNull);
      expect(find.textContaining('Bilgisayarda izin kapalı'), findsOneWidget);
      await t.tap(find.text('Yayını başlat'));
      await settle(t);
      expect(session.screenCalls.first, 'start:0:medium');
      expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    });
  });

  group('connection drop', () {
    late FakeAgentSession s1;
    late FakeAgentSession s2;
    late List<FakeScreenPeer> peers;

    Future<void> liveOnMonitor2High(WidgetTester t) async {
      t.view.physicalSize = const Size(1000, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      s1 = FakeAgentSession(capabilities: screenCaps());
      s2 = FakeAgentSession(capabilities: screenCaps());
      peers = [];
      await t.pumpWidget(
        app(
          DeviceHarness(a),
          store: FakeStore([a]),
          gateway: FakeGateway(sessions: [s1, s2]),
          screenPeer: () {
            final p = FakeScreenPeer();
            peers.add(p);
            return p;
          },
        ),
      );
      await settle(t);
      await t.tap(find.text('Ekran'));
      await settle(t);
      await t.tap(find.text('Monitör 2 · 1280×1024'));
      await t.tap(find.text('Yüksek'));
      await t.tap(find.text('Yayını başlat'));
      await settle(t);
      expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    }

    testWidgets('restarts once with same monitor and quality', (t) async {
      await liveOnMonitor2High(t);
      s1.drop();
      await t.pump();
      await t.pump();
      expect(find.text('Bağlantı koptu, yeniden bağlanıyor…'), findsOneWidget);
      expect(peers.first.closed, isTrue);
      await t.pump(const Duration(seconds: 1));
      await settle(t);
      expect(s2.screenCalls, ['start:1:high', 'answer:v=0 cevap']);
      expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
      expect(peers, hasLength(2));
    });

    testWidgets('agent still busy with old stream: restart retries', (t) async {
      await liveOnMonitor2High(t);
      // Ajan eski bağlantının yayınını henüz kapatmadı (ICE zaman aşımı ~10 sn).
      s2.screenStartError = const RcRemoteException('unavailable', 'Meşgul', {
        'reason': 'busy',
      });
      s1.drop();
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      // settle değil: dönen gösterge pumpAndSettle'ı deneme süresinin ötesine sarar.
      for (var i = 0; i < 5; i++) {
        await t.pump();
      }
      expect(find.text('Yayın kesildi'), findsNothing);
      expect(s2.screenCalls.where((c) => c.startsWith('start')), hasLength(1));
      await t.pump(const Duration(seconds: 2));
      await t.pump();
      expect(s2.screenCalls.where((c) => c.startsWith('start')), hasLength(2));
      s2.screenStartError = null; // eski yayın kapandı
      await t.pump(const Duration(seconds: 2));
      await settle(t);
      expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    });

    testWidgets('busy restart gives up after 20 s', (t) async {
      await liveOnMonitor2High(t);
      s2.screenStartError = const RcRemoteException('unavailable', 'Meşgul', {
        'reason': 'busy',
      });
      s1.drop();
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(seconds: 2));
      }
      await settle(t);
      expect(find.text('Yayın kesildi'), findsOneWidget);
      final starts = s2.screenCalls.where((c) => c.startsWith('start')).length;
      await t.pump(const Duration(minutes: 1));
      expect(s2.screenCalls.where((c) => c.startsWith('start')).length, starts);
    });

    testWidgets('failed restart offers manual restart', (t) async {
      await liveOnMonitor2High(t);
      s2.screenStartError = const RcRemoteException(
        'internal',
        'Kodlayıcı yok',
      );
      s1.drop();
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await settle(t);
      expect(find.text('Yayın kesildi'), findsOneWidget);
      expect(find.text('Yeniden başlat'), findsOneWidget);
      await t.pump(const Duration(minutes: 1));
      // Kendiliğinden yalnız bir kez (başarısız başlatma kendi `stop`'unu gönderir).
      expect(s2.screenCalls.where((c) => c.startsWith('start')), [
        'start:1:high',
      ]);
      s2.screenStartError = null;
      await t.tap(find.text('Yeniden başlat'));
      await settle(t);
      expect(s2.screenCalls.where((c) => c != 'stop'), [
        'start:1:high',
        'start:1:high',
        'answer:v=0 cevap',
      ]);
      expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    });
  });

  testWidgets('drop while starting restarts after reconnect', (t) async {
    t.view.physicalSize = const Size(1000, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final gate = Completer<void>();
    final s1 = FakeAgentSession(capabilities: screenCaps())
      ..startGate = gate
      ..screenStartError = const RcConnectionClosedException();
    final s2 = FakeAgentSession(capabilities: screenCaps());
    await t.pumpWidget(
      app(
        DeviceHarness(a),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s1, s2]),
        screenPeer: FakeScreenPeer.new,
      ),
    );
    await settle(t);
    await t.tap(find.text('Ekran'));
    await settle(t);
    await t.tap(find.text('Yayını başlat'));
    await t.pump();
    // Başlatma sürerken bağlantı kopar; süren istek kapanma hatasıyla biter.
    s1.drop();
    await t.pump();
    gate.complete();
    await t.pump();
    await t.pump();
    expect(find.text('Bağlantı koptu, yeniden bağlanıyor…'), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    await settle(t);
    expect(s2.screenCalls, ['start:0:medium', 'answer:v=0 cevap']);
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
  });

  group('android', () {
    Future<void> openAndroid(WidgetTester t, {bool gate = false}) async {
      t.view.physicalSize = const Size(1000, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      session =
          FakeAgentSession(
              info: androidInfo,
              capabilities: Capabilities(
                states: {
                  ...androidCaps().states,
                  Cap.screenView: CapabilityState.available,
                  Cap.screenControl: CapabilityState.available,
                },
                sessionActive: true,
              ),
            )
            ..monitors = const [
              MonitorInfo(
                index: 0,
                name: 'Telefon ekranı',
                x: 0,
                y: 0,
                width: 1080,
                height: 2400,
                primary: true,
              ),
            ]
            ..screenOffer = const ScreenOffer(
              sdp: 'v=0 teklif',
              encoder: 'h264_hw',
              width: 864,
              height: 1920,
              fps: 30,
            );
      if (gate) session.startGate = Completer<void>();
      peer = FakeScreenPeer();
      await t.pumpWidget(
        app(
          DeviceHarness(a),
          store: FakeStore([a]),
          gateway: FakeGateway(sessions: [session]),
          screenPeer: () => peer,
        ),
      );
      await settle(t);
      await t.tap(find.text('Ekran'));
      await settle(t);
    }

    Future<void> startAndroid(WidgetTester t) async {
      await openAndroid(t);
      await t.tap(find.text('Yayını başlat'));
      await settle(t);
    }

    testWidgets('tab hides admin connect and monitors', (t) async {
      await openAndroid(t);
      expect(find.text('Yönetici olarak bağlan'), findsNothing);
      expect(find.textContaining('Monitör'), findsNothing);
    });

    testWidgets('consent pending shown until offer', (t) async {
      await openAndroid(t, gate: true);
      await t.tap(find.text('Yayını başlat'));
      await t.pump();
      await t.pump();
      session.screenEventsCtl.add(const ScreenConsentPending(true));
      await t.pump();
      await t.pump();
      expect(find.text('Telefonda onay bekleniyor'), findsOneWidget);
      expect(find.text('Otomatik onay deneniyor…'), findsOneWidget);
      session.startGate!.complete();
      await settle(t);
      expect(find.text('Telefonda onay bekleniyor'), findsNothing);
      expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    });

    testWidgets('side bar actions', (t) async {
      await startAndroid(t);
      for (final label in [
        'Geri',
        'Ana ekran',
        'Son uygulamalar',
        'Bildirimler',
        'Kilitle',
      ]) {
        await t.tap(find.byTooltip(label));
        await t.pump();
      }
      expect(session.calls, [
        'global:back',
        'global:home',
        'global:recents',
        'global:notifications',
        'lock',
      ]);
    });

    testWidgets('no special keys or touch mode toggle', (t) async {
      await startAndroid(t);
      expect(find.byType(SpecialKeysBar), findsNothing);
      expect(find.byTooltip('Doğrudan'), findsNothing);
      expect(find.byTooltip('Touchpad'), findsNothing);
    });

    testWidgets('typed character goes as text', (t) async {
      await startAndroid(t);
      await t.tapAt(t.getCenter(find.byKey(const Key('screenVideo'))));
      await t.pump();
      peer.sent.clear();
      await t.sendKeyEvent(LogicalKeyboardKey.keyA, character: 'a');
      await t.sendKeyEvent(LogicalKeyboardKey.backspace);
      await t.pump();
      expect(peer.sentJson, [
        {'t': 'text', 's': 'a'},
        {'t': 'key', 'code': 'Backspace', 'down': true},
        {'t': 'key', 'code': 'Backspace', 'down': false},
      ]);
    });

    testWidgets('touch long press holds instead of right click', (t) async {
      await startAndroid(t);
      final g = await t.startGesture(
        t.getCenter(find.byKey(const Key('screenVideo'))),
      );
      await t.pump(const Duration(milliseconds: 800));
      await g.up();
      await t.pump();
      final bs = [
        for (final j in peer.sentJson)
          if (j['t'] == 'button') j,
      ];
      expect(bs, [
        {'t': 'button', 'b': 'left', 'down': true},
        {'t': 'button', 'b': 'left', 'down': false},
      ]);
    });

    testWidgets('resized updates mapping', (t) async {
      await startAndroid(t);
      session.screenEventsCtl.add(const ScreenResized(1920, 864));
      await t.pump();
      await t.pump();
      peer.sent.clear();
      // Yatay videoda alanın ortası videonun da ortası; dikey videoda (864×1920) sol
      // kenara yakın bir nokta yatayda içeride kalır.
      final r = t.getRect(find.byKey(const Key('screenVideo')));
      await t.tapAt(Offset(r.left + r.width * 0.25, r.center.dy));
      await t.pump();
      final mv = peer.sentJson.firstWhere((j) => j['t'] == 'move');
      expect(mv['x'] as double, closeTo(0.25, 0.01));
      expect(mv['y'] as double, closeTo(0.5, 0.01));
    });

    testWidgets('consent denied, timeout and revoked texts', (t) async {
      await openAndroid(t);
      session.screenStartError = const RcRemoteException(
        'permission_denied',
        'reddedildi',
        {'reason': 'consent_denied'},
      );
      await t.tap(find.text('Yayını başlat'));
      await settle(t);
      expect(
        find.text('Telefonda ekran kaydı onayı reddedildi.'),
        findsOneWidget,
      );
      final l10n = RcLocalizations.of(t.element(find.byType(ScreenViewScreen)));
      expect(
        describeScreenError(
          l10n,
          const RcRemoteException('permission_denied', 'x', {
            'reason': 'consent_timeout',
          }),
        ),
        'Telefonda 60 saniye içinde onay verilmedi.',
      );
      expect(
        describeStopReason(l10n, 'projection_revoked'),
        'Ekran paylaşımı telefonda durduruldu.',
      );
    });
  });
}
