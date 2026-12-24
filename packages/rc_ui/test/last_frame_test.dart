import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

Future<Uint8List> png(int w, int h) async {
  final r = ui.PictureRecorder();
  Canvas(r).drawColor(Colors.teal, BlendMode.src);
  final image = await r.endRecording().toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void main() {
  late FakeScreenPeer peer;
  late FakeAgentSession session;

  Future<ProviderContainer> open(
    WidgetTester t, {
    AppPrefs prefs = const AppPrefs(),
    int w = 1280,
    int h = 720,
  }) async {
    tall(t);
    peer = FakeScreenPeer();
    peer.frame = (await t.runAsync(() => png(w, h)))!;
    session = FakeAgentSession(
      capabilities: caps(extra: {Cap.screenView, Cap.screenControl}),
    );
    final a = agent('pc-1');
    await t.pumpWidget(
      app(
        DeviceHarness(a),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [session]),
        screenPeer: () => peer,
        prefs: prefs,
      ),
    );
    await settle(t);
    return ProviderScope.containerOf(t.element(find.byType(DeviceHarness)));
  }

  /// Yayını açar, [during] çalışır, kullanıcı kapatır.
  Future<void> stream(
    WidgetTester t,
    ProviderContainer c, {
    int fps = 30,
    bool leave = false,
    String reason = 'client',
    void Function(ScreenSessionNotifier n)? during,
  }) async {
    final sub = c.listen(screenSessionProvider('pc-1'), (_, _) {});
    final n = c.read(screenSessionProvider('pc-1').notifier);
    await n.start();
    await t.pump();
    peer.statsCtl.add(ScreenStats(fps: fps, latencyMs: 20));
    await t.pump();
    during?.call(n);
    await t.pump();
    if (leave) {
      sub.close();
      // Kapanış sahte saatte ilerler, kare gerçek zamanda çözülür.
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 10));
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
    }
    await t.runAsync(() async {
      if (!leave) await n.stop(reason);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    sub.close();
    await settle(t);
  }

  LastFrame? frame(ProviderContainer c) => c.read(lastFramesProvider)['pc-1'];

  testWidgets('kapanan yayının karesi küçülür, kutuda saatiyle görünür', (
    t,
  ) async {
    final c = await open(t);
    expect(find.byType(RawImage), findsNothing);
    await stream(t, c);
    expect(frame(c)!.image.width, kLastFrameWidth);
    expect(frame(c)!.image.height, 90);
    expect(find.byType(RawImage), findsOneWidget);
    expect(find.textContaining('Son görüntü ·'), findsOneWidget);
    expect(peer.closed, isTrue);
    expect(peer.captures, 1);
    // Kutu yayın başlatmaz.
    expect(session.screenCalls.where((c) => c.startsWith('start:')).length, 1);
  });

  testWidgets('sayfadan çıkınca kapanan yayının karesi de saklanır', (t) async {
    final c = await open(t);
    await stream(t, c, leave: true);
    expect(peer.closed, isTrue);
    expect(frame(c), isNotNull);
  });

  testWidgets('arka plana geçince ya da kopunca kare beklenmez', (t) async {
    final c = await open(t);
    await stream(t, c, reason: kStopPaused);
    await stream(t, c, reason: 'ice');
    expect(peer.captures, 0);
  });

  testWidgets('dik telefon karesi kırpılmaz', (t) async {
    final c = await open(t, w: 720, h: 1280);
    await stream(t, c);
    expect(t.widget<RawImage>(find.byType(RawImage)).fit, BoxFit.contain);
  });

  testWidgets('eşleşme kaldırılınca ve ayar kapanınca silinir', (t) async {
    final c = await open(t);
    await stream(t, c);
    await c
        .read(appPrefsProvider.notifier)
        .change((p) => p.copyWith(screenLastFrame: false));
    await settle(t);
    expect(frame(c), isNull);
    await stream(t, c);
    expect(frame(c), isNull, reason: 'ayar kapalı');
    await c
        .read(appPrefsProvider.notifier)
        .change((p) => p.copyWith(screenLastFrame: true));
    await stream(t, c);
    expect(frame(c), isNotNull);
    await c.read(pairedAgentsProvider.notifier).remove('pc-1');
    await settle(t);
    expect(frame(c), isNull);
  });

  for (final (name, event) in [
    ('güvenli ekran', const ScreenDesktopChanged(true)),
    (
      'yönetici penceresi',
      const ScreenElevationRequired(
        ElevationReason.elevatedWindow,
        ElevationMethod.password,
      ),
    ),
    ('yönetici denetimi', const ScreenElevated()),
  ]) {
    testWidgets('$name göründüyse kare alınmaz', (t) async {
      final c = await open(t);
      await stream(
        t,
        c,
        during: (n) {
          session.screenEventsCtl.add(event);
          // Pencere kapansa da o yayının karesi alınmaz.
          session.screenEventsCtl.add(const ScreenDesktopChanged(false));
        },
      );
      expect(peer.captures, 0);
      expect(frame(c), isNull);
    });
  }

  testWidgets('görüntü akmıyorsa ya da bozuksa çizim kalır', (t) async {
    final c = await open(t);
    await stream(t, c, fps: 0);
    expect(peer.captures, 0);
    peer.frame = Uint8List.fromList([1, 2, 3]);
    await stream(t, c);
    expect(peer.captures, 1);
    expect(frame(c), isNull);
  });
}
