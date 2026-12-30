import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'a11y_pages.dart' show pumpShell;
import 'fakes.dart';

Capabilities padCaps() => Capabilities(
  states: {...caps().states, Cap.gamepadControl: CapabilityState.available},
  sessionActive: true,
  user: 'ali',
);

int buttons(Uint8List m) => ByteData.sublistView(m).getUint16(6, Endian.little);

class Rig {
  final session = FakeAgentSession(capabilities: padCaps());
  final device = FakePadDevice();
  final prefs = FakePrefsStore();
  final peers = <FakeGamepadPeer>[];
  FakeGamepadPeer get peer => peers.last;

  Future<void> open(
    WidgetTester t, {
    AppPrefs saved = const AppPrefs(),
    Size size = const Size(400, 1400),
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      app(
        DeviceHarness(agent('pc-1'), section: DeviceSection.gamepad),
        store: FakeStore([agent('pc-1')]),
        gateway: FakeGateway(sessions: [session]),
        padDevice: device,
        prefs: saved,
        prefsStore: prefs,
        gamepadPeer: () {
          final p = FakeGamepadPeer();
          peers.add(p);
          return p;
        },
      ),
    );
    await settle(t);
  }

  /// Kolu açar; ekran yataya döner.
  Future<void> play(WidgetTester t) async {
    await t.tap(find.text('Kolu aç'));
    t.view.physicalSize = const Size(760, 360);
    await settle(t);
  }

  Offset at(WidgetTester t, PadControl c, [PadProfile p = PadProfile.general]) {
    final box = t.getRect(find.byKey(const Key('padSurface')));
    return box.topLeft + PadLayout.preset(p).rects(box.size)[c]!.center;
  }
}

void main() {
  late Rig r;
  setUp(() => r = Rig());

  test('bölüm yalnız telefondaki kumandada ve Windows cihazda', () {
    bool has(String platform, bool? pc) => visibleSections(
      padCaps(),
      platform,
      pc: pc,
    ).any((s) => s.def.id == DeviceSection.gamepad);
    expect(has('windows', false), isTrue);
    expect(has('windows', true), isFalse);
    expect(has('windows', null), isTrue);
    expect(has('android', false), isFalse);
  });

  group('sayfa', () {
    testWidgets('sürücü yok: nasıl kurulacağı; kurulunca açılır', (t) async {
      r.session.padStatus = const GamepadStatus(driver: PadDriver.missing);
      await r.open(t);
      expect(find.text('PC\'de kol sürücüsü kurulu değil'), findsOneWidget);
      expect(find.textContaining('bölümünden sürücüyü kurun'), findsOneWidget);
      FilledButton open() => t.widget(
        find.ancestor(
          of: find.text('Kolu aç'),
          matching: find.byWidgetPredicate((w) => w is FilledButton),
        ),
      );
      expect(open().onPressed, isNull);
      r.session.padStatus = const GamepadStatus(
        driver: PadDriver.ready,
        backend: 'viiper',
      );
      await t.tap(find.text('Yeniden denetle'));
      await settle(t);
      expect(find.text('Kol sürücüsü hazır'), findsOneWidget);
      expect(open().onPressed, isNotNull);
    });

    testWidgets('dolu ve ağa açık sürücü nedeniyle yazılır', (t) async {
      r.session.padStatus = const GamepadStatus(
        driver: PadDriver.ready,
        inUse: 4,
      );
      await r.open(t);
      expect(find.textContaining('en çok 4 kol'), findsOneWidget);
      r.session.padStatus = const GamepadStatus(
        driver: PadDriver.error,
        problem: 'exposed',
      );
      await t.tap(find.text('Yeniden denetle'));
      await settle(t);
      expect(find.textContaining('başka cihazlara açık'), findsOneWidget);
    });

    testWidgets('kopyala, düzenle, kaydet, sil', (t) async {
      await r.open(t);
      await t.tap(find.text('Yarış'));
      await settle(t);
      await t.tap(find.text('Seçili düzeni kopyala'));
      await settle(t);
      await t.enterText(find.byType(TextField), 'Ralli');
      await t.pump();
      t.view.physicalSize = const Size(760, 360);
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(find.byType(LayoutEditorScreen), findsOneWidget);
      await t.tap(find.byTooltip('Sağa taşı'));
      await t.pump();
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(find.text('Düzen kaydedildi.'), findsOneWidget);
      await t.tap(find.byTooltip('Geri'));
      t.view.physicalSize = const Size(400, 1400);
      await settle(t);
      final c = ProviderScope.containerOf(t.element(find.byType(GamepadPage)));
      final saved = c.read(appPrefsProvider);
      expect(saved.padLayouts.single.name, 'Ralli');
      expect(saved.padLayoutId, saved.padLayouts.single.id);
      expect(
        saved.padLayouts.single.places[PadControl.a]!.x,
        closeTo(.76, .001),
      );
      await t.tap(find.byTooltip('Ralli seçenekleri'));
      await settle(t);
      await t.tap(find.text('Sil'));
      await settle(t);
      await t.tap(find.widgetWithText(FilledButton, 'Sil'));
      await settle(t);
      expect(c.read(appPrefsProvider).padLayouts, isEmpty);
    });

    testWidgets('düzenleyici: kaydetmeden çıkarken sorar', (t) async {
      final mine = PadLayout.preset(PadProfile.general)
          .copyWith(id: 'k', name: 'Oyun');
      await r.open(
        t,
        saved: AppPrefs(padLayouts: [mine], padLayoutId: 'k'),
      );
      await t.tap(find.byTooltip('Oyun seçenekleri'));
      await settle(t);
      t.view.physicalSize = const Size(760, 360);
      await t.tap(find.text('Düzenle'));
      await settle(t);
      // Tuvalde B'yi sürükle: küçültülmüş alanda da parmağı izler.
      final box = t.getRect(find.byKey(const Key('padEditorCanvas')));
      const area = Size(760, 360);
      final k = box.width / area.width;
      final b = box.topLeft + mine.rects(area)[PadControl.b]!.center * k;
      await t.dragFrom(b, const Offset(-60, 0));
      await t.pump();
      expect(find.text('B'), findsOneWidget);
      // İkinci parmak sürüklenen parçayı oynatmaz.
      final canvas = find.byKey(const Key('padEditorCanvas'));
      double x() =>
          (t
                      .widget<CustomPaint>(
                        find
                            .descendant(
                              of: canvas,
                              matching: find.byType(CustomPaint),
                            )
                            .first,
                      )
                      .painter!
                  as PadPainter)
              .layout
              .places[PadControl.b]!
              .x;
      final g1 = await t.startGesture(b - const Offset(60, 0), pointer: 11);
      final g2 = await t.startGesture(box.center, pointer: 12);
      final before = x();
      await g2.moveBy(const Offset(40, 0));
      await t.pump();
      expect(x(), before);
      await g2.up();
      await g1.moveBy(const Offset(-20, 0));
      await t.pump();
      expect(x(), lessThan(before));
      await g1.up();
      await t.tap(find.byTooltip('Geri'));
      await settle(t);
      expect(find.text('Değişiklikler kaydedilmedi'), findsOneWidget);
      await t.tap(find.text('Kaydetmeden çık'));
      await settle(t);
      expect(find.byType(LayoutEditorScreen), findsNothing);
      final c = ProviderScope.containerOf(t.element(find.byType(GamepadPage)));
      expect(c.read(appPrefsProvider).padLayouts, [mine]);
    });
  });

  group('kol', () {
    testWidgets('açılır, durumu yollar, 100 ms\'de bir yineler', (t) async {
      final orientations = <Object?>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (c) async {
          if (c.method == 'SystemChrome.setPreferredOrientations') {
            orientations.add(c.arguments);
          }
          return null;
        },
      );
      await r.open(t);
      orientations.clear(); // önceki testin bekleyen isteği
      await r.play(t);
      expect(r.session.padCalls, ['status', 'start', 'answer:1']);
      expect(find.text('1. oyuncu'), findsOneWidget);
      expect(r.device.keepOn, [true]);
      expect((orientations.single! as List).length, 2);

      r.peer.sent.clear();
      final g = await t.startGesture(r.at(t, PadControl.a));
      expect(buttons(r.peer.sent.single), PadButton.a.bit);
      await t.pump(const Duration(milliseconds: 40));
      expect(r.peer.sent, hasLength(3), reason: 'iki yineleme');
      r.peer.sent.clear();
      await t.pump(const Duration(seconds: 1));
      expect(r.peer.sent.length, inInclusiveRange(9, 11));
      expect(r.peer.sent.map(buttons).toSet(), {PadButton.a.bit});
      await g.up();
      expect(buttons(r.peer.sent.last), 0);

      // Geri tuşu önce menüyü açar.
      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.text('Oyuna dön'), findsOneWidget);
      await t.tap(find.text('Kolu kapat'));
      t.view.physicalSize = const Size(400, 1400);
      await settle(t);
      expect(r.session.padCalls, contains('stop:1'));
      expect(r.peer.closed, isTrue);
      expect(r.device.keepOn, [true, false]);
      // Dik, yan sol ve yan sağ: yön telefonun ayarına bırakılır.
      expect(orientations.last, hasLength(3));
    });

    testWidgets('açılırken çıkılırsa PC\'de sahipsiz kol kalmaz', (t) async {
      r.session.padGate = Completer();
      await r.open(t);
      await r.play(t);
      expect(find.text('Bağlanıyor…'), findsOneWidget);
      await t.binding.handlePopRoute();
      await settle(t);
      await t.tap(find.text('Kolu kapat'));
      t.view.physicalSize = const Size(400, 1400);
      await settle(t);
      r.session.padGate!.complete();
      await settle(t);
      expect(r.session.padCalls, contains('stop:1'));
      expect(r.peers, isEmpty);
    });

    testWidgets('arka planda düğmeler bırakılır, dönünce kol açılır', (
      t,
    ) async {
      await r.open(t, saved: const AppPrefs(padLayoutId: 'race'));
      await r.play(t);
      expect(r.device.motionCtl.hasListener, isTrue);
      await t.startGesture(r.at(t, PadControl.a, PadProfile.race));
      final first = r.peer;
      expect(buttons(first.sent.last), PadButton.a.bit);
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await t.pump();
      expect(buttons(first.sent.last), 0);
      expect(r.session.padCalls, contains('stop:1'));
      expect(r.device.motionCtl.hasListener, isFalse);
      for (final s in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await settle(t);
      expect(r.session.padCalls.last, 'answer:2');
      expect(r.device.motionCtl.hasListener, isTrue);
      expect(find.text('1. oyuncu'), findsOneWidget);
    });

    testWidgets('WebRTC koparsa yeniden bağlanır', (t) async {
      await r.open(t);
      await r.play(t);
      r.peer.stateCtl.add(PeerState.failed);
      await t.pump();
      await t.pump();
      expect(find.textContaining('yeniden deneniyor'), findsOneWidget);
      await t.pump(const Duration(seconds: 1));
      await settle(t);
      expect(r.peers, hasLength(2));
      expect(find.text('1. oyuncu'), findsOneWidget);
    });

    testWidgets('basılı tutulan düğme yeniden bağlanınca gider', (t) async {
      await r.open(t);
      await r.play(t);
      await t.startGesture(r.at(t, PadControl.a));
      r.peer.stateCtl.add(PeerState.failed);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await settle(t);
      expect(r.peers, hasLength(2));
      expect(r.peer.sent.map(buttons).toSet(), {PadButton.a.bit});
    });

    testWidgets('dokunurken alan değişirse düğme bırakılır', (t) async {
      await r.open(t);
      await r.play(t);
      final g = await t.startGesture(r.at(t, PadControl.a));
      expect(buttons(r.peer.sent.last), PadButton.a.bit);
      t.view.physicalSize = const Size(600, 330);
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(buttons(r.peer.sent.last), 0);
      await g.up();
    });

    testWidgets('uçuş: düz duruş kol bağlanınca alınır', (t) async {
      r.session.padGate = Completer();
      await r.open(t, saved: const AppPrefs(padLayoutId: 'flight'));
      await r.play(t);
      r.device.motionCtl.add(const GravitySample(0, 0, 9.8)); // yatık
      await t.pump();
      r.session.padGate!.complete();
      await settle(t);
      r.device.motionCtl.add(const GravitySample(0, 9.8, 0)); // dik
      await t.pump();
      int ly() =>
          ByteData.sublistView(r.peer.sent.last).getInt16(12, Endian.little);
      expect(ly(), 0);
      r.device.motionCtl.add(const GravitySample(0, 7, 7));
      await t.pump();
      expect(ly(), 32767);
    });

    testWidgets('PC kolu çıkarırsa ve kol açılamazsa nedeni yazılır', (
      t,
    ) async {
      await r.open(t);
      await r.play(t);
      r.session.padStoppedCtl.add(const GamepadStopped('eski', 'driver'));
      await t.pump();
      expect(find.text('1. oyuncu'), findsOneWidget);
      r.session.padStoppedCtl.add(const GamepadStopped('1', 'driver'));
      await settle(t);
      expect(find.text('Kol sürücüsü PC\'de durdu.'), findsOneWidget);
      r.session.padStartError = RcRemoteException(
        RcErrorCode.unavailable,
        'x',
        const {'reason': 'limit'},
      );
      await t.tap(find.text('Yeniden bağlan'));
      await settle(t);
      expect(find.textContaining('en çok 4 kol'), findsOneWidget);
      // Kol kapalıyken geri tuşu doğrudan çıkar.
      await t.binding.handlePopRoute();
      t.view.physicalSize = const Size(400, 1400);
      await settle(t);
      expect(find.byType(GamepadScreen), findsNothing);
    });

    testWidgets('titreşim: yinelenir, susunca ve ayar kapalıyken durur', (
      t,
    ) async {
      await r.open(t);
      await r.play(t);
      const v = PadRumble(200, 0);
      for (var i = 0; i < 6; i++) {
        r.peer.rumbleCtl.add(v);
        await t.pump(const Duration(milliseconds: 150));
      }
      expect(r.device.vibrations.length, inInclusiveRange(2, 3));
      await t.pump(const Duration(milliseconds: 500));
      expect(r.device.vibrations.last, PadRumble.off);
      final n = r.device.vibrations.length;
      ProviderScope.containerOf(t.element(find.byType(GamepadScreen)))
          .read(appPrefsProvider.notifier)
          .changeQuietly((p) => p.copyWith(padVibration: false));
      await t.pump();
      r.peer.rumbleCtl.add(v);
      await t.pump();
      expect(r.device.vibrations, hasLength(n));
    });

    testWidgets('algılayıcı yoksa yarışta sol çubuk belirir', (t) async {
      r.device.motionAvailable = false;
      await r.open(t, saved: const AppPrefs(padLayoutId: 'race'));
      await r.play(t);
      expect(find.textContaining('algılayıcısı yok'), findsOneWidget);
      expect(find.semantics.byLabel('Sol çubuk'), findsOneWidget);
      expect(r.device.motionCtl.hasListener, isFalse);
    });

    testWidgets('eğmek çubuğu oynatır', (t) async {
      await r.open(t, saved: const AppPrefs(padLayoutId: 'race'));
      await r.play(t);
      r.device.motionCtl.add(const GravitySample(-9.8, 0, 0));
      await t.pump();
      final d = ByteData.sublistView(r.peer.sent.last);
      expect(d.getInt16(10, Endian.little), 32767);
    });
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('yatay: taşma yok, karşıtlık ve dokunma alanı (yazı $scale)', (
      t,
    ) async {
      final handle = t.ensureSemantics();
      final nav = await pumpShell(
        t,
        phone: true,
        size: const Size(640, 330),
        textScale: scale,
      );
      nav.openDevice('pc');
      await settle(t);
      final navigator = t.state<NavigatorState>(find.byType(Navigator).first);
      Future<void> check(String name) async {
        await settle(t);
        expect(t.takeException(), isNull, reason: name);
        await expectLater(t, meetsGuideline(textContrastGuideline));
        await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(
          t,
          meetsGuideline(
            const MinimumTapTargetGuideline(
              size: Size(43.9, 43.9),
              link: 'ADR-0036',
            ),
          ),
        );
      }

      for (final p in PadProfile.values) {
        final l = PadLayout.preset(p);
        unawaited(
          navigator.push(
            MaterialPageRoute<void>(
              builder: (_) => GamepadScreen(deviceId: 'pc', layout: l),
            ),
          ),
        );
        await check('kol ${p.name}');
        navigator.pop();
        await settle(t);
        unawaited(
          navigator.push(
            MaterialPageRoute<void>(
              builder: (_) => LayoutEditorScreen(layout: l.copyWith(name: 'x')),
            ),
          ),
        );
        await check('düzenleyici ${p.name}');
        await t.tap(find.byTooltip('Düzen ayarları'));
        await check('ayarlar ${p.name}');
        await t.tap(find.text('Tamam'));
        await settle(t);
        navigator.pop();
        await settle(t);
      }
      handle.dispose();
    });
  }
}
