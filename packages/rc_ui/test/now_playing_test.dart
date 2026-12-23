import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

const _all = PlayerControls(
  play: true,
  pause: true,
  next: true,
  previous: true,
  seek: true,
);

NowPlaying _song({
  String title = 'Şarkı',
  MediaStatus status = MediaStatus.playing,
  int at = 60,
  int total = 200,
  PlayerControls controls = _all,
  String? art,
}) => NowPlaying(
  title: title,
  artist: 'Sanatçı',
  album: 'Albüm',
  status: status,
  position: Duration(seconds: at),
  duration: Duration(seconds: total),
  controls: controls,
  art: art,
);

void main() {
  final a = agent('pc-1');

  FakeAgentSession session(NowPlaying m, {bool cap = true}) => FakeAgentSession(
    capabilities: caps(extra: {if (cap) Cap.mediaNowPlaying}),
  )..media = m;

  Future<void> open(
    WidgetTester t,
    FakeAgentSession s, {
    DeviceSection section = DeviceSection.audio,
    double scale = 1,
  }) async {
    tall(t);
    t.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(
      app(
        DeviceHarness(a, section: section),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s]),
      ),
    );
    await settle(t);
  }

  Slider seekBar(WidgetTester t) => t.widget<Slider>(
    find.descendant(
      of: find.byType(NowPlayingCard),
      matching: find.byType(Slider),
    ),
  );

  test('süre biçimi', () {
    expect(formatTrackTime(const Duration(seconds: 61)), '1:01');
    expect(formatTrackTime(const Duration(seconds: 3661)), '1:01:01');
  });

  testWidgets('parça bilgisi ve düğmeler', (t) async {
    final s = session(_song());
    await open(t, s);
    expect(find.text('Şarkı'), findsOneWidget);
    expect(find.text('Sanatçı · Albüm'), findsOneWidget);
    expect(find.text('3:20'), findsOneWidget);
    expect(find.byTooltip('Durdur'), findsNothing); // eski düğmelerin yerinde
    await t.tap(find.byTooltip('Sonraki'));
    await settle(t);
    s.media = _song(status: MediaStatus.paused);
    await t.tap(find.byTooltip('Duraklat'));
    await t.pump(const Duration(milliseconds: 500));
    await settle(t);
    await t.tap(find.byTooltip('Oynat'));
    await settle(t);
    expect(s.calls.where((c) => c.startsWith('control')), [
      'control:next:null',
      'control:pause:null',
      'control:play:null',
    ]);
  });

  testWidgets('konum çalarken ilerler, dururken ilerlemez', (t) async {
    final s = session(_song(at: 60));
    await open(t, s);
    final before = seekBar(t).value;
    await t.pump(const Duration(seconds: 1));
    expect(seekBar(t).value, before + 1000);
    s.media = _song(at: 90, status: MediaStatus.paused);
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    expect(seekBar(t).value, 90000);
    await t.pump(const Duration(seconds: 1));
    expect(seekBar(t).value, 90000);
  });

  testWidgets('sarınca eski konuma geri sıçramaz', (t) async {
    final s = session(_song(at: 10, status: MediaStatus.paused));
    await open(t, s);
    seekBar(t).onChangeEnd!(150000);
    await t.pump();
    expect(s.calls.last, 'control:seek:150');
    await t.pump(
      const Duration(seconds: 2),
    ); // oynatıcı hâlâ 10. saniyeyi bildiriyor
    await t.pump();
    expect(seekBar(t).value, 150000);
    // Duraklatılmış oynatıcı yeni konumu bildirmez: ne kadar sürerse sürsün beklenir.
    for (var i = 0; i < 8; i++) {
      s.media = _song(at: 10, status: MediaStatus.paused);
      await t.pump(const Duration(seconds: 2));
      await t.pump();
    }
    expect(seekBar(t).value, 150000);
    s.media = _song(at: 152);
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    expect(seekBar(t).value, closeTo(152000, 1000));
  });

  testWidgets('çalarken sarma tutmadıysa gerçek konuma dönülür', (t) async {
    final s = session(_song(at: 10));
    await open(t, s);
    seekBar(t).onChangeEnd!(150000);
    for (var i = 0; i < 6; i++) {
      s.media = _song(at: 12 + 2 * i);
      await t.pump(const Duration(seconds: 2));
      await t.pump();
    }
    expect(seekBar(t).value, lessThan(30000));
  });

  testWidgets('sürüklerken sarma kapanırsa çubuk donmaz', (t) async {
    final s = session(_song(at: 10, status: MediaStatus.paused));
    await open(t, s);
    seekBar(t).onChanged!(150000);
    await t.pump();
    expect(seekBar(t).value, 150000);
    s.media = _song(
      at: 20,
      status: MediaStatus.paused,
      controls: const PlayerControls(play: true),
    );
    await t.pump(kNowPlayingInterval);
    await t.pump();
    expect(seekBar(t).value, 20000);
  });

  testWidgets('bağlantı koparken eski parça kalmaz, kart hata vermez', (
    t,
  ) async {
    final s = session(_song());
    await open(t, s);
    s.drop();
    await t.pump();
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('oynatıcının kabul etmediği işlemler kapalı', (t) async {
    await open(
      t,
      session(_song(controls: const PlayerControls(pause: true), total: 0)),
    );
    IconButton b(String tip) => t.widget<IconButton>(
      find.ancestor(of: find.byTooltip(tip), matching: find.byType(IconButton)),
    );
    expect(b('Sonraki').onPressed, isNull);
    expect(b('Önceki').onPressed, isNull);
    expect(b('Duraklat').onPressed, isNotNull);
    expect(
      find.descendant(
        of: find.byType(NowPlayingCard),
        matching: find.byType(Slider),
      ),
      findsNothing,
    );
  });

  testWidgets('medya yokken, hata olunca ve eski ajanda bugünkü düğmeler', (
    t,
  ) async {
    final s = session(const NowPlaying(active: false));
    await open(t, s);
    expect(find.byType(NowPlayingCard), findsNothing);
    expect(find.byTooltip('Oynat/Duraklat'), findsOneWidget);
    s.media = _song();
    await t.pump(kNowPlayingInterval);
    await settle(t);
    expect(find.byType(NowPlayingCard), findsOneWidget);
    s.mediaError = const RcRemoteException('unavailable', 'yok');
    await t.pump(kNowPlayingInterval);
    await settle(t);
    expect(find.byType(NowPlayingCard), findsNothing);
    expect(find.byTooltip('Oynat/Duraklat'), findsOneWidget);
  });

  testWidgets('eski ajanda okunmaz', (t) async {
    await open(t, session(_song(), cap: false));
    expect(find.byType(NowPlayingCard), findsNothing);
    expect(find.byTooltip('Oynat/Duraklat'), findsOneWidget);
  });

  testWidgets('kapak bir kez istenir; alınamazsa simge', (t) async {
    final s = session(_song(art: 'a1'))
      ..art = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
      );
    await open(t, s);
    await t.pump(kNowPlayingInterval);
    await settle(t);
    expect(s.calls.where((c) => c == 'art:a1'), hasLength(1));
    expect(find.byType(Image), findsOneWidget);
    s
      ..art = null
      ..media = _song(art: 'a2');
    await t.pump(kNowPlayingInterval);
    await settle(t);
    expect(find.byIcon(Icons.music_note), findsOneWidget);
  });

  testWidgets('Genel bakışta görünür; büyük yazıda taşmaz', (t) async {
    await open(
      t,
      session(_song(title: 'Çok uzun bir şarkı adı ' * 8)),
      section: DeviceSection.overview,
      scale: 2,
    );
    expect(find.byType(NowPlayingCard), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
