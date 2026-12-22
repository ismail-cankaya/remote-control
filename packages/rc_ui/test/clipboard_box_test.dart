import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

const _device = 'Çalışma Masası PC';

void main() {
  final a = agent('pc-1');
  late FakePrefsStore prefs;

  Future<ProviderContainer> open(
    WidgetTester t, {
    Capabilities? capabilities,
    DeviceInfo info = sampleInfo,
  }) async {
    tall(t);
    prefs = FakePrefsStore();
    await t.pumpWidget(
      app(
        DeviceHarness(a),
        store: FakeStore([a]),
        gateway: FakeGateway(
          sessions: [
            FakeAgentSession(
              info: info,
              capabilities: capabilities ?? withClipboard(caps()),
            ),
          ],
        ),
        prefsStore: prefs,
      ),
    );
    await settle(t);
    return ProviderScope.containerOf(t.element(find.byType(DeviceHarness)));
  }

  final box = find.byType(ClipboardBox);
  Finder inBox(Finder f) => find.descendant(of: box, matching: f);

  testWidgets('varsayılan açık; Gönder ve Al yok; kapatılıp açılır', (t) async {
    final semantics = t.ensureSemantics();
    await open(t);
    final sw = inBox(find.byType(Switch));
    expect(t.widget<Switch>(sw).value, isTrue);
    expect(find.text('Gönder'), findsNothing);
    expect(find.text('Al'), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp('Panoyu eşitle: $_device')),
      findsOneWidget,
    );
    await t.ensureVisible(sw);
    await t.tap(sw);
    await settle(t);
    expect(prefs.last.clipboardOff, {'pc-1'});
    expect(inBox(find.text('Bu cihazla kapalı')), findsOneWidget);
    await t.tap(sw);
    await settle(t);
    expect(prefs.last.clipboardOff, isEmpty);
    semantics.dispose();
  });

  testWidgets('görsel anahtarı yalnız destekleyen cihazda; başta kapalı', (
    t,
  ) async {
    await open(t);
    expect(inBox(find.byType(Switch)), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await open(t, capabilities: withClipboard(caps(), image: true));
    final images = inBox(find.byType(Switch)).last;
    expect(t.widget<Switch>(images).value, isFalse);
    await t.tap(images);
    await settle(t);
    expect(prefs.last.clipboardImages, {'pc-1'});
  });

  testWidgets('son aktarım yazar; kapalıyken yazmaz', (t) async {
    final c = await open(t);
    expect(inBox(find.textContaining('Son:')), findsNothing);
    for (final (o, text) in [
      (ClipboardOutcome.sent, '$_device cihazına gönderildi'),
      (ClipboardOutcome.received, '$_device cihazından alındı'),
      (ClipboardOutcome.sensitive, 'Gizli işaretli içerik aktarılmadı'),
      (ClipboardOutcome.tooLarge, 'çok uzun'),
      (ClipboardOutcome.imageTooLarge, 'Görsel çok büyük'),
      (ClipboardOutcome.failed, 'Aktarılamadı'),
    ]) {
      c.read(clipboardSyncStatusProvider.notifier).set('pc-1', o);
      await settle(t);
      expect(inBox(find.textContaining(text)), findsOneWidget);
    }
    await t.tap(inBox(find.byType(Switch)));
    await settle(t);
    expect(inBox(find.textContaining('Son:')), findsNothing);
  });

  testWidgets('eski ajanda kutu yok; kapalı izin ve oturum nedeni', (t) async {
    await open(t, capabilities: caps());
    expect(box, findsNothing);
    for (final (state, text) in [
      (CapabilityState.noPermission, 'Karşı cihazda Pano paylaşımı kapalı'),
      (CapabilityState.noSession, 'Oturum açık değil'),
    ]) {
      await t.pumpWidget(const SizedBox());
      await open(
        t,
        capabilities: withClipboard(caps(), read: state, write: state),
      );
      expect(inBox(find.text(text)), findsOneWidget);
      expect(inBox(find.byType(Switch)), findsNothing);
    }
    // Telefonda izin kapalı.
    await t.pumpWidget(const SizedBox());
    await open(
      t,
      info: androidInfo,
      capabilities: withClipboard(
        androidCaps(),
        read: CapabilityState.unsupported,
        write: CapabilityState.noPermission,
      ),
    );
    expect(find.text('Karşı cihazda Pano paylaşımı kapalı'), findsOneWidget);
  });
}
