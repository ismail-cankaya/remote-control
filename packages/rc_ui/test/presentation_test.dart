import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

void main() {
  late FakeAgentSession session;
  late DateTime now;
  setUp(() {
    session = FakeAgentSession();
    now = DateTime(2026);
  });

  Future<void> pump(
    WidgetTester t, {
    double scale = 1,
    Size size = const Size(400, 800),
    bool pointer = true,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          agentGatewayProvider.overrideWithValue(
            FakeGateway(sessions: [session]),
          ),
          pairedAgentStoreProvider.overrideWithValue(FakeStore([agent('pc')])),
          appPrefsStoreProvider.overrideWithValue(FakePrefsStore()),
          padDeviceProvider.overrideWithValue(FakePadDevice()),
          presentationNowProvider.overrideWithValue(() => now),
        ],
        child: RcApp(
          home: MediaQuery.withClampedTextScaling(
            minScaleFactor: scale,
            maxScaleFactor: scale,
            child: Scaffold(
              body: Consumer(
                builder: (_, ref, _) =>
                    ref.watch(agentSessionProvider('pc')).hasValue
                    ? PresentationPage(
                        deviceId: 'pc',
                        caps: Capabilities(
                          states: {
                            Cap.pointerShow: pointer
                                ? CapabilityState.available
                                : CapabilityState.unsupported,
                          },
                          sessionActive: true,
                        ),
                      )
                    : const SizedBox(),
              ),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 10));
    }
    expect(find.byType(PresentationPage), findsOneWidget);
  }

  testWidgets('düğmeler sunum tuşlarını gönderir', (t) async {
    await pump(t);
    for (final (label, keys) in [
      ('Baştan başlat', 'keys:F5'),
      ('Buradan başlat', 'keys:ShiftLeft+F5'),
      ('Sonraki', 'keys:PageDown'),
      ('Önceki', 'keys:PageUp'),
      ('Ekranı karart', 'keys:KeyB'),
      ('Bitir', 'keys:Escape'),
    ]) {
      await t.tap(find.text(label));
      await t.pump();
      expect(session.calls.last, keys);
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('işaretçi parmağı izler, kalkınca gizlenir', (t) async {
    await pump(t);
    final box = t.getRect(find.byType(PointerPad));
    final pad = t.getRect(
      find.descendant(
        of: find.byType(PointerPad),
        matching: find.byType(RawGestureDetector),
      ),
    );
    expect(box.contains(pad.center), isTrue);
    final g = await t.startGesture(pad.center);
    await t.pump();
    await g.moveTo(pad.topLeft + const Offset(1, 1));
    await g.moveTo(pad.bottomRight + const Offset(50, 50)); // dışarı taşma
    await t.pump();
    await g.up();
    await t.pump();
    final p = session.calls.where((c) => c.startsWith('pointer')).toList();
    expect(p.first, 'pointer:0.50,0.50');
    expect(p[p.length - 2], 'pointer:1.00,1.00');
    expect(p.last, 'pointerHide');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('eski ajanda işaretçi alanı yoktur', (t) async {
    await pump(t, pointer: false);
    expect(find.byType(PointerPad), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('sayaç işler, durur, planlanan süre dolunca titrer', (t) async {
    final haptics = <Object?>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (c) async {
        if (c.method == 'HapticFeedback.vibrate') haptics.add(c.arguments);
        return null;
      },
    );
    await pump(t);
    await t.tap(find.byTooltip('Planlanan süre'));
    await t.pumpAndSettle();
    await t.tap(find.text('5 dakika'));
    await t.pumpAndSettle();
    expect(find.text('Kalan 5:00'), findsOneWidget);
    await t.tap(find.byTooltip('Sayacı başlat'));
    now = now.add(const Duration(minutes: 4, seconds: 59));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('4:59'), findsOneWidget);
    expect(haptics, isEmpty);
    now = now.add(const Duration(seconds: 3));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Süre 0:02 aşıldı'), findsOneWidget);
    expect(haptics, hasLength(1));
    await t.tap(find.byTooltip('Sayacı duraklat'));
    now = now.add(const Duration(minutes: 1));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('5:02'), findsOneWidget);
    await t.tap(find.byTooltip('Sayacı sıfırla'));
    await t.pump();
    expect(find.text('0:00'), findsOneWidget);
  });

  testWidgets('küçük ekran ve büyük yazıda taşmaz', (t) async {
    await pump(t, scale: 2, size: const Size(320, 500));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  test('süre yazısı', () {
    expect(clockText(const Duration(seconds: 5)), '0:05');
    expect(
      clockText(const Duration(hours: 1, minutes: 2, seconds: 5)),
      '1:02:05',
    );
  });
}
