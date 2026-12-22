import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

const _device = 'Çalışma Masası PC';

void main() {
  final a = agent('pc-1');
  late FakeAgentSession session;
  late FakeLocalClipboard local;

  Future<void> open(
    WidgetTester t, {
    Capabilities? capabilities,
    DeviceInfo info = sampleInfo,
  }) async {
    tall(t);
    session = FakeAgentSession(
      info: info,
      capabilities: capabilities ?? withClipboard(caps()),
    );
    local = FakeLocalClipboard();
    await t.pumpWidget(
      app(
        DeviceHarness(a),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [session]),
        clipboard: local,
      ),
    );
    await settle(t);
  }

  final box = find.byType(ClipboardBox);
  Finder button(String label) =>
      find.descendant(of: box, matching: find.text(label));
  Future<void> press(WidgetTester t, String label) async {
    await t.ensureVisible(button(label));
    await t.tap(button(label));
    await settle(t);
  }

  List<String> remoteCalls() => [
    for (final c in session.calls)
      if (c.toLowerCase().contains('clipboard')) c,
  ];

  testWidgets('düğmeye basılmadan hiçbir pano okunmaz', (t) async {
    await open(t);
    expect(box, findsOneWidget);
    // Bölüm değişimi, öne dönme ve yetenek değişimi de okutmaz.
    await openSection(t, DeviceSection.files);
    await openSection(t, DeviceSection.overview);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    session.changes.add(session.currentCaps);
    await t.pump(const Duration(seconds: 10));
    await settle(t);
    expect(local.reads, isEmpty);
    expect(remoteCalls(), isEmpty);
  });

  testWidgets('Gönder: karakter sayısı yazar, metni göstermez', (t) async {
    await open(t);
    local.content = const ClipboardContent(text: 'Çağrı\r\n🙂');
    await press(t, 'Gönder');
    expect(session.sentClipboard, [('Çağrı\n🙂', false)]);
    expect(
      find.text('7 karakter $_device panosuna kopyalandı'),
      findsOneWidget,
    );
    expect(find.textContaining('Çağrı'), findsNothing);
    expect(remoteCalls(), ['setClipboard']);
  });

  testWidgets('Al: bu cihaza yazar; sistem bildiriyorsa ileti yok', (t) async {
    await open(t);
    session.remoteClipboard = const ClipboardContent(text: 'merhaba');
    await press(t, 'Al');
    expect(local.writes, [('merhaba', false)]);
    expect(local.reads, isEmpty);
    expect(
      find.text('7 karakter bu cihazın panosuna kopyalandı'),
      findsOneWidget,
    );
    ScaffoldMessenger.of(t.element(box)).removeCurrentSnackBar();
    await settle(t);
    local.notifies = true;
    await press(t, 'Al');
    expect(local.writes, hasLength(2));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('gizli içerik sorulmadan aktarılmaz, işareti taşınır', (t) async {
    await open(t);
    const secret = ClipboardContent(text: 'parola1', sensitive: true);
    local.content = secret;
    await press(t, 'Gönder');
    expect(find.text('Gizli içerik aktarılsın mı?'), findsOneWidget);
    expect(find.textContaining('parola1'), findsNothing);
    await t.tap(find.text('Vazgeç'));
    await settle(t);
    expect(local.reads, [false]);
    expect(session.sentClipboard, isEmpty);
    expect(find.byType(SnackBar), findsNothing);

    await press(t, 'Gönder');
    await t.tap(find.text('Aktar'));
    await settle(t);
    expect(local.reads, [false, false, true]);
    expect(session.sentClipboard, [('parola1', true)]);

    session.remoteClipboard = secret;
    await press(t, 'Al');
    expect(local.writes, isEmpty);
    await t.tap(find.text('Aktar'));
    await settle(t);
    expect(remoteCalls().skip(1), ['clipboard:false', 'clipboard:true']);
    expect(local.writes, [('parola1', true)]);
  });

  testWidgets('boş ve çok uzun pano', (t) async {
    await open(t);
    Future<void> says(String label, String text) async {
      await press(t, label);
      expect(find.text(text), findsOneWidget);
    }

    await says('Gönder', 'Bu cihazın panosunda metin yok');
    await says('Al', '$_device panosunda metin yok');
    local.content = ClipboardContent(text: 'ş' * 70000);
    await says('Gönder', 'Panodaki metin çok uzun (en çok 128 KB)');
    expect(session.sentClipboard, isEmpty);
    expect(local.writes, isEmpty);
  });

  testWidgets('hata iletileri', (t) async {
    await open(t);
    for (final (reason, text) in [
      ('busy', 'Bu cihazın panosu başka bir programda açık. Yeniden deneyin'),
      ('too_large', 'Panodaki metin çok uzun (en çok 128 KB)'),
      ('failed', 'Bu cihazın panosuna erişilemedi'),
    ]) {
      local.error = LocalClipboardException(reason);
      await press(t, 'Gönder');
      expect(find.text(text), findsOneWidget);
    }
    for (final (reason, text) in [
      ('busy', 'ajanın iletisi'),
      ('too_large', 'Panodaki metin çok uzun (en çok 128 KB)'),
      ('clipboard_not_allowed', 'Karşı cihazda Pano paylaşımı kapalı'),
    ]) {
      session.actionError = RcRemoteException('unavailable', 'ajanın iletisi', {
        'reason': reason,
      });
      await press(t, 'Al');
      expect(find.text(text), findsOneWidget);
    }
    // Hatadan sonra düğmeler yeniden çalışır.
    session.actionError = null;
    local.error = null;
    local.content = const ClipboardContent(text: 'a');
    await press(t, 'Gönder');
    expect(session.sentClipboard, hasLength(1));
  });

  testWidgets('art arda dokunma tek aktarım yapar', (t) async {
    await open(t);
    local.content = const ClipboardContent(text: 'a');
    session.clipboardGate = Completer();
    await t.ensureVisible(button('Gönder'));
    await t.tap(button('Gönder'));
    await t.tap(button('Gönder'), warnIfMissed: false);
    await t.pump();
    await t.tap(button('Al'), warnIfMissed: false);
    session.clipboardGate!.complete();
    await settle(t);
    expect(session.sentClipboard, hasLength(1));
    expect(remoteCalls(), ['setClipboard']);
  });

  testWidgets('Android hedefinde Al yerine nedeni yazar', (t) async {
    await open(
      t,
      info: androidInfo,
      capabilities: withClipboard(
        androidCaps(),
        read: CapabilityState.unsupported,
      ),
    );
    expect(button('Gönder'), findsOneWidget);
    expect(button('Al'), findsNothing);
    expect(
      find.textContaining('telefonun panosunu uzaktan okutmaz'),
      findsOneWidget,
    );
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
      expect(
        find.descendant(of: box, matching: find.text(text)),
        findsOneWidget,
      );
      expect(button('Gönder'), findsNothing);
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
