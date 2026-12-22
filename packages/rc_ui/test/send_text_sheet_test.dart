import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

/// Android'in metin menülerindeki "Bilgisayara gönder" (ADR-0043 §9).
void main() {
  late FakeAgentSession s;
  late FakeStore store;
  late FakeGateway gw;
  var closed = 0;

  /// Yazma ve bağlantı biter; pencere kapanmadan durur.
  Future<void> work(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 1));
    }
  }

  Future<void> open(
    WidgetTester t,
    String text, {
    List<PairedAgent>? agents,
    Object? openError,
    double textScale = 1,
  }) async {
    closed = 0;
    s = FakeAgentSession();
    store = FakeStore(agents ?? [agent('pc-1', name: 'Ev PC')]);
    gw = FakeGateway(sessions: [s], openError: openError);
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(
      app(
        SendTextSheet(text: text, onClose: () => closed++),
        store: store,
        gateway: gw,
      ),
    );
    await work(t);
  }

  testWidgets('tek PC: hemen gider, metin görünmez, kendiliğinden kapanır', (
    t,
  ) async {
    await open(t, 'gizli\r\nsatır');
    expect(s.sentClipboard, [('gizli\nsatır', false)]);
    expect(s.closed, isTrue);
    expect(find.text('Ev PC panosuna kopyalandı'), findsOneWidget);
    expect(find.textContaining('gizli'), findsNothing);
    expect(closed, 0);
    await t.pump(kSentVisible);
    expect(closed, 1);
  });

  testWidgets('birden çok PC: sorulur; telefonlar listede yok', (t) async {
    await open(
      t,
      'a',
      agents: [
        agent('pc-1', name: 'Ev PC'),
        agent('pc-2', name: 'İş PC'),
        agent('tel', name: 'Tablet').copyWith(platform: 'android'),
      ],
    );
    expect(gw.openCalls, 0);
    expect(find.text('Tablet'), findsNothing);
    await t.tap(find.text('İş PC'));
    await work(t);
    expect(find.text('İş PC panosuna kopyalandı'), findsOneWidget);
    expect(s.sentClipboard, hasLength(1));
    await t.pump(kSentVisible);
  });

  testWidgets('ulaşılamıyorsa neden yazar, yeniden denenir', (t) async {
    await open(t, 'a', openError: const RcUnreachableException('h', 1));
    expect(s.sentClipboard, isEmpty);
    expect(closed, 0);
    gw.openError = null;
    await t.tap(find.text('Tekrar dene'));
    await work(t);
    expect(s.sentClipboard, hasLength(1));
    await t.pump(kSentVisible);
    expect(closed, 1);
  });

  testWidgets('PC\'de pano kapalıysa söyler ve oturumu kapatır', (t) async {
    await open(t, 'a', agents: [agent('pc-1'), agent('pc-2')]);
    s.actionError = const RcRemoteException('permission_denied', 'x', {
      'reason': 'clipboard_not_allowed',
    });
    await t.tap(find.byType(ListTile).first);
    await work(t);
    expect(find.text('Karşı cihazda Pano paylaşımı kapalı'), findsOneWidget);
    expect(s.closed, isTrue);
    await t.tap(find.text('Başka bilgisayar'));
    await t.pump();
    expect(find.byType(ListTile), findsNWidgets(2));
  });

  testWidgets('eşleşme yok, boş ve çok uzun metin gönderilmez', (t) async {
    for (final (text, agents, message) in [
      ('a', <PairedAgent>[], 'Eşleşmiş bilgisayar yok'),
      (' \n', null, 'Gönderilecek metin yok'),
      ('ş' * 70000, null, 'Metin çok uzun'),
    ]) {
      await t.pumpWidget(const SizedBox());
      await open(t, text, agents: agents);
      expect(find.textContaining(message), findsOneWidget);
      expect(gw.openCalls, 0);
    }
    await t.tap(find.text('Vazgeç'));
    expect(closed, 1);
  });

  testWidgets('dışına dokununca kapanır; büyük yazıda taşmaz', (t) async {
    await open(
      t,
      'a',
      agents: [for (var i = 0; i < 8; i++) agent('$i', name: 'PC $i')],
      textScale: 2,
    );
    expect(t.takeException(), isNull);
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await t.tapAt(const Offset(2, 2));
    expect(closed, 1);
  });
}
