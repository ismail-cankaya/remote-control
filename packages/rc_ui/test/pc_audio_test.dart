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
  final controller = StreamController<(PcAudioStatus, String?)>.broadcast();
  Object? error;
  @override
  Stream<(PcAudioStatus, String?)> get events => controller.stream;
  @override
  Future<void> start(PairedAgent agent) async {
    calls.add('start ${agent.host}');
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
  }) => tester.pumpWidget(
    ProviderScope(
      overrides: [
        pcAudioPlayerProvider.overrideWithValue(player),
        pairedAgentStoreProvider.overrideWithValue(FakeStore([agent('pc')])),
      ],
      child: RcApp(
        home: Scaffold(
          body: PcAudioBox(
            deviceId: 'pc',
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
      player.controller.add((s, e));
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

  testWidgets('başlatılamazsa hata yazar', (tester) async {
    player.error = PlatformException(code: 'x');
    await pump(tester);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.pump();
    expect(find.text('Bilgisayarın sesi alınamadı'), findsOneWidget);
  });

  testWidgets('oturum yoksa anahtar yoktur', (tester) async {
    await pump(tester, cap: CapabilityState.noSession);
    expect(find.byType(Switch), findsNothing);
  });
}
