import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

void main() {
  group('reconnectDelay', () {
    test('doubles from 1 s up to 30 s, then stays', () {
      final secs = [
        for (var n = 1; n <= 8; n++) reconnectDelay(n, jitter: 0.5).inSeconds,
      ];
      expect(secs, [1, 2, 4, 8, 16, 30, 30, 30]);
    });

    test('jitter stays within ±20%', () {
      expect(reconnectDelay(4, jitter: 0), const Duration(milliseconds: 6400));
      expect(reconnectDelay(4, jitter: 1), const Duration(milliseconds: 9600));
    });
  });

  test('only transient errors are retried', () {
    expect(isTransient(const RcConnectionClosedException()), isTrue);
    expect(isTransient(const RcUnreachableException('h', 1)), isTrue);
    expect(isTransient(const RcTimeoutException('device.info')), isTrue);
    expect(isTransient(const RcPinMismatchException('a', 'b')), isFalse);
    expect(isTransient(const RcPairingException('revoked')), isFalse);
    expect(isTransient(const RcRemoteException('forbidden', 'x')), isFalse);
    expect(isTransient(const RcProtocolMismatchException('v2')), isFalse);
    expect(isTransient(StateError('x')), isFalse);
  });

  group('panel', () {
    final a = agent('pc-1');

    Future<FakeGateway> open(WidgetTester t, FakeGateway gw) async {
      tall(t);
      await t.pumpWidget(
        app(DeviceHarness(a), store: FakeStore([a]), gateway: gw),
      );
      await settle(t);
      return gw;
    }

    testWidgets('otomatik bağlanma kapalı: denemez, düğme çıkar', (t) async {
      final s1 = FakeAgentSession();
      final gw = FakeGateway(sessions: [s1, FakeAgentSession()]);
      tall(t);
      await t.pumpWidget(
        app(
          DeviceHarness(a),
          store: FakeStore([a]),
          gateway: gw,
          prefs: const AppPrefs(autoReconnect: false),
        ),
      );
      await settle(t);
      s1.drop();
      await settle(t);
      await t.pump(const Duration(minutes: 2));
      expect(gw.openCalls, 1);
      expect(find.textContaining('Yeniden bağlanıyor'), findsNothing);
      await t.tap(find.text('Yeniden bağlan'));
      await settle(t);
      expect(gw.openCalls, 2);
      expect(find.byType(PhoneOverview), findsOneWidget);
    });

    testWidgets('drop keeps content, shows banner, reconnects by itself', (
      t,
    ) async {
      final s1 = FakeAgentSession();
      final s2 = FakeAgentSession();
      final gw = await open(t, FakeGateway(sessions: [s1, s2]));
      s1.drop();
      await t.pump();
      await t.pump();
      expect(find.text('Yeniden bağlanıyor… (1. deneme)'), findsOneWidget);
      expect(find.byType(PhoneOverview), findsOneWidget); // son bilinen içerik
      expect(gw.openCalls, 1);
      final before = s2.sysCalls;
      await t.pump(const Duration(milliseconds: 1300));
      await settle(t);
      expect(gw.openCalls, 2);
      expect(find.textContaining('Yeniden bağlanıyor'), findsNothing);
      expect(
        s2.sysCalls,
        greaterThan(before),
      ); // sağlayıcılar yeni oturumla tazelendi
    });

    testWidgets('transient failures back off and count attempts', (t) async {
      final s1 = FakeAgentSession();
      final s2 = FakeAgentSession();
      final gw = await open(t, FakeGateway(sessions: [s1, s2]));
      gw.openError = const RcUnreachableException('192.168.1.20', 47800);
      s1.drop();
      await t.pump(const Duration(milliseconds: 1300));
      await t.pump();
      expect(gw.openCalls, 2);
      expect(find.text('Yeniden bağlanıyor… (2. deneme)'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 1500)); // 2. bekleme 2 sn
      expect(gw.openCalls, 2);
      gw.openError = null;
      await t.pump(const Duration(seconds: 1));
      await settle(t);
      expect(gw.openCalls, 3);
      expect(find.textContaining('Yeniden bağlanıyor'), findsNothing);
      expect(find.byType(PhoneOverview), findsOneWidget);
    });

    testWidgets('permanent error during reconnect stops and shows error', (
      t,
    ) async {
      final gw = await open(t, FakeGateway());
      gw.openError = const RcPinMismatchException('aa', 'bb');
      gw.session.drop();
      await t.pump(const Duration(milliseconds: 1300));
      await settle(t);
      expect(find.textContaining('Cihazın kimliği değişti'), findsOneWidget);
      expect(find.textContaining('Yeniden bağlanıyor'), findsNothing);
      await t.pump(const Duration(minutes: 2));
      expect(gw.openCalls, 2);
    });

    testWidgets('"Şimdi dene" retries without waiting', (t) async {
      final s1 = FakeAgentSession();
      final gw = await open(t, FakeGateway(sessions: [s1, FakeAgentSession()]));
      gw.openError = const RcUnreachableException('192.168.1.20', 47800);
      s1.drop();
      await t.pump(const Duration(milliseconds: 1300));
      await t.pump();
      expect(gw.openCalls, 2);
      gw.openError = null;
      await t.tap(find.text('Şimdi dene'));
      await settle(t);
      expect(gw.openCalls, 3);
      expect(find.textContaining('Yeniden bağlanıyor'), findsNothing);
    });

    testWidgets('app resume retries without waiting', (t) async {
      final s1 = FakeAgentSession();
      final gw = await open(t, FakeGateway(sessions: [s1, FakeAgentSession()]));
      gw.openError = const RcUnreachableException('192.168.1.20', 47800);
      s1.drop();
      await t.pump(const Duration(milliseconds: 1300));
      await t.pump();
      gw.openError = null;
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(t);
      expect(gw.openCalls, 3);
      expect(find.textContaining('Yeniden bağlanıyor'), findsNothing);
    });

    testWidgets('reconnect resumes transfers cut by the drop', (t) async {
      tall(t);
      final s1 = FakeAgentSession();
      final gw = FakeGateway(sessions: [s1, FakeAgentSession()]);
      final tg = FakeTransferGateway();
      final dir = Directory.systemTemp.createTempSync('rc-ui-reconnect');
      addTearDown(() => dir.deleteSync(recursive: true));
      await t.pumpWidget(
        app(
          DeviceHarness(a),
          store: FakeStore([a]),
          gateway: gw,
          transfers: tg,
          downloadSink: FakeDownloadSink(dir),
        ),
      );
      await settle(t);
      final c = ProviderScope.containerOf(t.element(find.byType(DevicePage)));
      final n = c.read(transfersProvider.notifier);
      await t.runAsync(() async {
        n.download(a, r'C:\a.txt', fsFile('a.txt', size: 100));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        tg.handles.single.fail(const RcConnectionClosedException());
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      expect(c.read(transfersProvider).single.status, TransferStatus.paused);
      s1.drop();
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await settle(t);
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      expect(tg.handles, hasLength(2));
      expect(c.read(transfersProvider).single.status, TransferStatus.running);
    });

    testWidgets('leaving the panel stops retrying', (t) async {
      final gw = await open(t, FakeGateway());
      gw.openError = const RcUnreachableException('192.168.1.20', 47800);
      gw.session.drop();
      await t.pump();
      await t.pumpWidget(app(const SizedBox(), gateway: gw));
      await t.pump(const Duration(minutes: 2));
      expect(gw.openCalls, 1);
    });
  });
}
