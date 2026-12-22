import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

class FakePcAudio implements PcAudioPlayer {
  final calls = <String>[];
  final controller = StreamController<PcAudioState>.broadcast();
  Object? error;
  @override
  Stream<PcAudioState> get events => controller.stream;
  @override
  Future<void> start(
    PairedAgent agent, {
    required int bufferMs,
    required bool low,
  }) async {
    calls.add('start ${agent.host} $bufferMs $low');
    if (error case final e?) throw e;
  }

  @override
  Future<void> stop() async => calls.add('stop');
}

void main() {
  late FakePcAudio player;
  setUp(() => player = FakePcAudio());

  Future<void> pump(
    WidgetTester tester, {
    CapabilityState cap = CapabilityState.available,
    bool options = false,
  }) => tester.pumpWidget(
    ProviderScope(
      overrides: [
        pcAudioPlayerProvider.overrideWithValue(player),
        appPrefsStoreProvider.overrideWithValue(FakePrefsStore()),
        pairedAgentStoreProvider.overrideWithValue(FakeStore([agent('pc')])),
      ],
      child: RcApp(
        home: Scaffold(
          body: PcAudioBox(
            deviceId: 'pc',
            options: options,
            caps: Capabilities(
              states: {Cap.audioStream: cap},
              sessionActive: true,
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('açılır, durumu yazar, kapanır', (tester) async {
    await pump(tester);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.pump();
    expect(player.calls, hasLength(1));
    expect(player.calls.single, startsWith('start '));
    expect(find.textContaining('izin sorulursa'), findsOneWidget);
    for (final (s, e, text) in [
      (PcAudioStatus.playing, null, 'Bu telefonda çalıyor'),
      (PcAudioStatus.reconnecting, null, 'Bağlantı koptu, yeniden deneniyor…'),
      (PcAudioStatus.failed, 'denied', 'Bilgisayarda izin verilmedi'),
      (PcAudioStatus.failed, 'x', 'Bilgisayarın sesi alınamadı'),
    ]) {
      player.controller.add(PcAudioState(deviceId: 'pc', status: s, error: e));
      await tester.pump();
      await tester.pump();
      expect(find.text(text), findsOneWidget);
    }
    // Başarısız olunca anahtar kapalıdır; yeniden açılabilir.
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(player.calls.last, 'stop');
  });

  testWidgets('uygulama kapalıyken süren dinleme açık görünür', (tester) async {
    await pump(tester);
    player.controller.add(
      PcAudioState.fromEvent(const {
        'deviceId': 'pc',
        'status': 'playing',
        'code': null,
      }),
    );
    await tester.pump();
    await tester.pump();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    // Başka bilgisayar dinleniyorsa bu kutu kapalıdır.
    player.controller.add(
      const PcAudioState(deviceId: 'pc2', status: PcAudioStatus.playing),
    );
    await tester.pump();
    await tester.pump();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(PcAudioState.fromEvent('x').active, isFalse);
  });

  testWidgets('başlatılamazsa hata yazar', (tester) async {
    player.error = PlatformException(code: 'x');
    await pump(tester);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.pump();
    expect(find.text('Bilgisayarın sesi alınamadı'), findsOneWidget);
  });

  testWidgets('kalite dinlerken değişince yayın yeniden açılır', (
    tester,
  ) async {
    await pump(tester, options: true);
    await tester.tap(find.text('Az veri kullan'));
    await tester.pumpAndSettle();
    expect(player.calls, isEmpty); // dinlenmiyorken yalnız kaydedilir
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(player.calls.last, endsWith(' 120 true'));
    await tester.tap(find.text('Az veri kullan'));
    await tester.pumpAndSettle();
    expect(player.calls, hasLength(2));
    expect(player.calls.last, endsWith(' 120 false'));
  });

  testWidgets('oturum yoksa anahtar yoktur', (tester) async {
    await pump(tester, cap: CapabilityState.noSession);
    expect(find.byType(Switch), findsNothing);
  });
}
