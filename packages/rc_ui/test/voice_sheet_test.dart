import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/voice/voice_sheet.dart';

import 'fakes.dart';

class FakeSpeech implements SpeechInput {
  final locales = <String>[];
  var stops = 0;
  late StreamController<SpeechEvent> ctl;

  @override
  Stream<SpeechEvent> listen(String locale) {
    locales.add(locale);
    ctl = StreamController(onCancel: () => stops++);
    return ctl.stream;
  }

  void say(String text, [List<String> more = const []]) {
    ctl.add(SpeechDone([text, ...more]));
    unawaited(ctl.close());
  }

  void fail(SpeechProblem p) {
    ctl.add(SpeechFailed(p));
    unawaited(ctl.close());
  }
}

void main() {
  late FakeSpeech speech;
  late FakeAgentSession session;

  Capabilities voiceCaps([Map<String, CapabilityState> more = const {}]) =>
      Capabilities(
        states: {
          ...caps().states,
          for (final c in [
            Cap.powerLock,
            Cap.powerShutdown,
            Cap.audioVolume,
            Cap.audioMedia,
            Cap.appLaunch,
          ])
            c: CapabilityState.available,
          ...more,
        },
        sessionActive: true,
        user: 'İsmail',
      );

  Future<void> open(
    WidgetTester t, {
    List<PairedAgent>? agents,
    Capabilities? capabilities,
    AppPrefs prefs = const AppPrefs(),
  }) async {
    speech = FakeSpeech();
    session = FakeAgentSession(capabilities: capabilities ?? voiceCaps());
    await t.pumpWidget(
      app(
        const Scaffold(body: VoiceButton()),
        store: FakeStore(agents ?? [agent('pc-1', name: 'Salon PC')]),
        gateway: FakeGateway(sessions: [session]),
        speech: speech,
        prefs: prefs,
      ),
    );
    await settle(t);
    await t.tap(find.byTooltip('Sesli komut'));
    await settle(t);
  }

  testWidgets('söylenen kilit hemen yapılır, dinlerken yazı görünür', (
    t,
  ) async {
    await open(t);
    expect(find.text('Dinliyorum…'), findsOneWidget);
    expect(speech.locales, ['tr-TR']);
    speech.ctl.add(const SpeechPartial('bilgisayarı'));
    await settle(t);
    expect(find.text('"bilgisayarı"'), findsOneWidget);
    // İlk olasılık anlaşılmazsa sonraki denenir.
    speech.say('bilgisayarı kilit', ['bilgisayarı kilitle']);
    await settle(t);
    expect(session.calls, contains('lock'));
    expect(find.text('Kilitlendi'), findsOneWidget);
    expect(find.text('Salon PC'), findsOneWidget);
  });

  testWidgets('kapatma sorulmadan yapılmaz; vazgeçilebilir', (t) async {
    await open(t);
    speech.say("Salon PC'yi kapat");
    await settle(t);
    expect(find.textContaining('Kapat — Salon PC'), findsOneWidget);
    expect(session.calls.where((c) => c.startsWith('shutdown')), isEmpty);
    await t.tap(find.widgetWithText(FilledButton, 'Kapat'));
    await settle(t);
    expect(session.calls.where((c) => c.startsWith('shutdown')), hasLength(1));
    expect(find.textContaining('30 saniye sonra kapanacak'), findsOneWidget);
  });

  testWidgets('İptal kapatmayı göndermez', (t) async {
    await open(t);
    speech.say('bilgisayarı kapat');
    await settle(t);
    await t.tap(find.text('İptal'));
    await settle(t);
    expect(find.byType(VoiceSheet), findsNothing);
    expect(session.calls.where((c) => c.startsWith('shutdown')), isEmpty);
  });

  testWidgets('ses ayarı; yeniden söylenir', (t) async {
    await open(t);
    speech.say('sesi yüzde 30 yap');
    await settle(t);
    expect(session.calls, contains('setVolume:30'));
    expect(find.text('Ses %30'), findsOneWidget);
    await t.tap(find.text('Yeniden söyle'));
    await settle(t);
    speech.say('sesi 10 kıs');
    await settle(t);
    expect(session.calls, contains('setVolume:20'));
  });

  testWidgets('hangi cihaz olduğu belli değilse sorulur', (t) async {
    await open(
      t,
      agents: [
        agent('pc-1', name: 'Salon PC'),
        agent('pc-2', name: 'Ofis'),
        agent('tel', name: 'Telefon').copyWith(platform: 'android'),
      ],
    );
    speech.say('bilgisayarı kilitle');
    await settle(t);
    expect(find.text('Hangi cihazda?'), findsOneWidget);
    expect(find.text('Telefon'), findsNothing);
    expect(session.calls, isNot(contains('lock')));
    await t.tap(find.text('Ofis'));
    await settle(t);
    expect(session.calls, contains('lock'));
  });

  testWidgets('anlaşılmayan, yapılamayan ve hata açıklanır', (t) async {
    await open(
      t,
      capabilities: voiceCaps({Cap.powerLock: CapabilityState.unsupported}),
    );
    speech.say('bugün hava nasıl');
    await settle(t);
    expect(find.text('Bu komutu tanımıyorum.'), findsOneWidget);
    await t.tap(find.text('Yeniden söyle'));
    await settle(t);
    speech.say('kilitle');
    await settle(t);
    expect(find.text('Salon PC bunu yapamıyor.'), findsOneWidget);
    await t.tap(find.text('Yeniden söyle'));
    await settle(t);
    speech.fail(SpeechProblem.permission);
    await settle(t);
    expect(find.textContaining('mikrofon izni gerekir'), findsOneWidget);
  });

  testWidgets('pencere kapanınca mikrofon kapanır', (t) async {
    await open(t);
    expect(speech.stops, 0);
    await t.tap(find.text('İptal'));
    await settle(t);
    expect(speech.stops, 1);
  });

  testWidgets('ekranı göster, ekran bölümünü açar', (t) async {
    await open(t);
    final c = ProviderScope.containerOf(t.element(find.byType(VoiceButton)));
    speech.say('ekranı göster');
    await settle(t);
    expect(c.read(navProvider).deviceId, 'pc-1');
    expect(c.read(navProvider).section, DeviceSection.screen);
    expect(find.byType(VoiceSheet), findsNothing);
  });

  testWidgets('konuşma tanıma yoksa düğme yok', (
    t,
  ) async {
    await t.pumpWidget(
      app(const Scaffold(body: VoiceButton()), store: FakeStore([agent('a')])),
    );
    await settle(t);
    expect(find.byType(IconButton), findsNothing);
  });

  test('kanal: olaylar aktarılır, bitince dinleme kapanır', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const ch = MethodChannel('rc/voice');
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];
    m.setMockMethodCallHandler(ch, (c) async {
      calls.add('${c.method}:${c.arguments}');
      return null;
    });
    Future<void> send(String method, Object? args) => m.handlePlatformMessage(
      ch.name,
      ch.codec.encodeMethodCall(MethodCall(method, args)),
      (_) {},
    );
    final got = <SpeechEvent>[];
    final done = const ChannelSpeechInput()
        .listen('tr-TR')
        .listen(got.add)
        .asFuture<void>();
    await pumpEventQueue();
    await send('partial', 'kili');
    await send('done', ['kilitle']);
    await done;
    expect(calls.first, 'start:tr-TR');
    expect((got.first as SpeechPartial).text, 'kili');
    expect((got.last as SpeechDone).texts, ['kilitle']);
    expect(SpeechProblem.parse('yeni bir şey'), SpeechProblem.other);
  });
}
