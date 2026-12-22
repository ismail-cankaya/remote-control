import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

class _Share implements FileShare {
  String? lastPc;
  @override
  Future<String?> last() async => lastPc;
  final sent = <(String, String)>[];
  final events = StreamController<BackupStatus>.broadcast(sync: true);
  @override
  Future<void> send(PairedAgent to, String folder) async =>
      sent.add((to.deviceId, folder));
  @override
  Stream<BackupStatus> get progress => events.stream;
}

/// Paylaş menüsünden dosya gönderme (ADR-0052).
void main() {
  late _Share share;
  late FakeGateway gw;
  late FakeAgentSession s;
  var closed = 0;

  Future<void> work(WidgetTester t) async {
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 1));
    }
  }

  Future<void> open(
    WidgetTester t, {
    List<String> names = const ['rapor.pdf'],
    List<PairedAgent>? agents,
    bool metered = false,
    String? last,
    double textScale = 1,
  }) async {
    closed = 0;
    share = _Share()..lastPc = last;
    s = FakeAgentSession()
      ..roots = const FsRoots(r'\', [
        FsRoot(path: r'C:\', label: 'C', kind: FsRootKind.drive),
        FsRoot(
          path: r'D:\In',
          label: 'İndirilenler',
          kind: FsRootKind.downloads,
        ),
      ]);
    gw = FakeGateway(sessions: [s, FakeAgentSession()]);
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(
      app(
        SendFilesSheet(names: names, share: share, onClose: () => closed++),
        store: FakeStore(agents ?? [agent('pc-1', name: 'Ev PC')]),
        gateway: gw,
        metered: () async => metered,
      ),
    );
    await work(t);
  }

  testWidgets('bilgisayara dokununca İndirilenler\'e gider, bitince kapanır', (
    t,
  ) async {
    await open(t);
    expect(find.text('rapor.pdf'), findsOneWidget);
    expect(gw.openCalls, 0); // dokunulmadan gitmez
    await t.tap(find.text('Ev PC'));
    await work(t);
    expect(share.sent, [('pc-1', r'D:\In')]);
    expect(s.closed, isTrue);
    share.events.add(
      const BackupStatus(deviceId: 'pc-1', total: 1, fraction: 0.5),
    );
    await t.pump();
    expect(
      t
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0.5,
    );
    expect(find.text('Arka planda sürdür'), findsOneWidget);
    share.events.add(
      const BackupStatus(deviceId: 'pc-1', total: 1, done: 1, finished: true),
    );
    await t.pump();
    expect(find.textContaining('klasörüne gönderildi'), findsOneWidget);
    await t.pump(kSentVisible);
    expect(closed, 1);
  });

  testWidgets('mobil veride sorulur; hata yazar ve yeniden denenir', (t) async {
    await open(t, metered: true);
    await t.tap(find.text('Ev PC'));
    await work(t);
    expect(gw.openCalls, 0);
    await t.tap(find.text('Kullan'));
    await work(t);
    expect(share.sent, hasLength(1));
    share.events.add(
      const BackupStatus(
        deviceId: 'pc-1',
        total: 1,
        finished: true,
        error: 'connection',
      ),
    );
    await t.pump();
    expect(find.textContaining('Bağlantı koptu'), findsOneWidget);
    await t.pump(kSentVisible);
    expect(closed, 0);
    expect(find.text('Tekrar dene'), findsOneWidget);
  });

  testWidgets('çok dosya; son kullanılan bilgisayar başta; eksik kalan yazar', (
    t,
  ) async {
    await open(
      t,
      names: ['a.jpg', 'b.jpg', 'c.jpg'],
      agents: [
        agent('pc-1', name: 'Ev PC'),
        agent('pc-2', name: 'İş PC'),
      ],
      last: 'pc-2',
    );
    expect(find.text('3 dosya: a.jpg, b.jpg, c.jpg'), findsOneWidget);
    expect(
      t.getTopLeft(find.text('İş PC')).dy,
      lessThan(t.getTopLeft(find.text('Ev PC')).dy),
    );
    expect(find.text('Son gönderilen'), findsOneWidget);
    await t.tap(find.text('İş PC'));
    await work(t);
    expect(share.sent.single.$1, 'pc-2');
    share.events.add(const BackupStatus(deviceId: 'pc-2', total: 3, done: 1));
    await t.pump();
    expect(find.textContaining('1 / 3'), findsOneWidget);
    share.events.add(
      const BackupStatus(
        deviceId: 'pc-2',
        total: 3,
        done: 2,
        failed: 1,
        finished: true,
      ),
    );
    await t.pump();
    expect(find.textContaining('1 dosya gönderilemedi'), findsOneWidget);
  });

  testWidgets('eşleşme yok; büyük yazıda taşmaz', (t) async {
    await open(t, agents: const []);
    expect(find.textContaining('Eşleşmiş bilgisayar yok'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await open(
      t,
      agents: [for (var i = 0; i < 8; i++) agent('$i', name: 'PC $i')],
      textScale: 2,
    );
    expect(t.takeException(), isNull);
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
  });
}
