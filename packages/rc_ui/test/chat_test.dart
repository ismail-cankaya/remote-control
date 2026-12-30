import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fake_admin.dart';
import 'fakes.dart';

void main() {
  final a = agent('pc-1');
  late FakeChatStore chats;
  late FakePrefsStore prefs;
  const chat = (device: 'pc-1', client: null);

  FakeAgentSession session() => FakeAgentSession(
    capabilities: caps(extra: {Cap.messageChat, Cap.adminElevation}),
  )..messages = FakeMessages(chats, 'client-1');

  setUp(() {
    chats = FakeChatStore();
    prefs = FakePrefsStore();
  });

  Future<ProviderContainer> open(
    WidgetTester t,
    List<FakeAgentSession> sessions, {
    AppPrefs start = const AppPrefs(),
  }) async {
    tall(t);
    await t.pumpWidget(
      app(
        DeviceHarness(a, section: DeviceSection.messages),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: sessions),
        prefs: start,
        prefsStore: prefs,
      ),
    );
    await settle(t);
    return ProviderScope.containerOf(t.element(find.byType(DevicePage)));
  }

  Future<void> write(WidgetTester t, String text) async {
    await t.enterText(find.byType(TextField), text);
    await t.tap(find.byTooltip('Gönder'));
    await settle(t);
  }

  testWidgets('iki yönde yazışma, okundu bilgisi, yayın açılmaz', (t) async {
    final s = session();
    final c = await open(t, [s]);
    expect(find.text('Henüz mesaj yok'), findsOneWidget);
    await write(t, 'merhaba');
    expect(find.text('merhaba'), findsOneWidget);
    expect(find.textContaining('Gönderildi'), findsOneWidget);
    expect(c.read(appPrefsProvider).outbox, isEmpty);
    chats.add('client-1', 'selam', fromPc: true);
    await settle(t);
    expect(find.text('selam'), findsOneWidget);
    expect(s.messages.calls, contains('read:2'));
    expect(c.read(chatProvider(chat)).unread, 0);
    // Bilgisayardaki kişi okudu.
    await FakeMessages(chats, 'client-1', isPc: true).read(1);
    await settle(t);
    expect(find.textContaining('Okundu'), findsOneWidget);
    expect(s.screenCalls, isEmpty);
  });

  testWidgets('yanıtı kaybolan mesaj bir kez görünür ve bir kez kaydedilir', (
    t,
  ) async {
    final s = session();
    s.messages
      ..sendErrors.add(const RcTimeoutException('message.send'))
      ..lostReply = true;
    await open(t, [s]);
    await write(t, 'bir kez');
    await t.pump(ChatNotifier.retryAfter);
    await settle(t);
    expect(s.messages.calls.where((c) => c == 'send:bir kez').length, 1);
    expect(find.text('bir kez'), findsOneWidget);
    expect(chats.of('client-1').length, 1);
  });

  testWidgets('kopukken yazılan bekler, bağlanınca sırayla ve bir kez gider', (
    t,
  ) async {
    final s1 = session(), s2 = session();
    s1.messages.sendErrors.addAll(
      List.filled(3, const RcConnectionClosedException()),
    );
    final c = await open(t, [s1, s2]);
    chats.add('client-1', 'önceki', fromPc: true);
    await settle(t);
    await write(t, 'bir');
    await write(t, 'iki');
    expect(find.textContaining('Gönderilmeyi bekliyor'), findsNWidgets(2));
    expect(prefs.last.outbox['device:pc-1']!.map((m) => m.text), [
      'bir',
      'iki',
    ]);
    // Kopukken bilgisayardan gelen mesaj olay olarak ulaşmaz.
    chats.add('client-1', 'kopukken', fromPc: true, notify: false);
    s1.drop();
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await settle(t);
    expect(
      [for (final m in chats.of('client-1')) m.text],
      ['önceki', 'kopukken', 'bir', 'iki'],
    );
    expect(
      [for (final m in c.read(chatProvider(chat)).messages) m.text],
      ['önceki', 'kopukken', 'bir', 'iki'],
    );
    expect(prefs.last.outbox, isEmpty);
  });

  testWidgets('uygulama kapanmadan önce gönderilemeyen açılınca gider', (
    t,
  ) async {
    await open(
      t,
      [session()],
      start: const AppPrefs(
        outbox: {
          'device:pc-1': [OutgoingMessage('k1', 'bekleyen')],
        },
      ),
    );
    expect(chats.of('client-1').single.key, 'k1');
    expect(prefs.last.outbox, isEmpty);
  });

  testWidgets('reddedilen mesaj silinebilir, sonraki gider', (t) async {
    final s = session();
    s.messages.sendErrors.add(
      const RcRemoteException('invalid_params', 'cihaz eşleşmemiş'),
    );
    await open(t, [s]);
    await write(t, 'red');
    expect(find.textContaining('Gönderilemedi'), findsOneWidget);
    await write(t, 'sonraki');
    expect(chats.of('client-1'), isEmpty);
    await t.tap(find.text('Mesajı sil'));
    await settle(t);
    expect(chats.of('client-1').single.text, 'sonraki');
    expect(find.text('red'), findsNothing);
  });

  testWidgets('eski mesajlar sayfa sayfa gelir; uzun kopmada boşluk kalmaz', (
    t,
  ) async {
    chats.page = 3;
    for (var i = 1; i <= 5; i++) {
      chats.add('client-1', 'm$i', fromPc: i.isEven);
    }
    final s1 = session(), s2 = session();
    final c = await open(t, [s1, s2]);
    List<String> texts() => [
      for (final m in c.read(chatProvider(chat)).messages) m.text,
    ];
    expect(texts(), ['m3', 'm4', 'm5']);
    await t.tap(find.text('Daha eski mesajlar'));
    await settle(t);
    expect(texts(), ['m1', 'm2', 'm3', 'm4', 'm5']);
    expect(find.text('Daha eski mesajlar'), findsNothing);
    for (var i = 6; i <= 10; i++) {
      chats.add('client-1', 'm$i', fromPc: true, notify: false);
    }
    s1.drop();
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await settle(t);
    expect(texts(), ['m8', 'm9', 'm10']);
    expect(find.text('Daha eski mesajlar'), findsOneWidget);
  });

  testWidgets('sıkı modda parola istenir, açılınca konuşma okunur', (t) async {
    chats.add('client-1', 'gizli yazı', fromPc: true);
    final s = session()..elevation.strict = true;
    s.messages.listError = adminRequired;
    await open(t, [s]);
    expect(find.text('gizli yazı'), findsNothing);
    expect(find.text('Yönetici Modu\'nu aç'), findsWidgets);
    s.messages.listError = null;
    s.elevation.set(true);
    await settle(t);
    expect(find.text('gizli yazı'), findsOneWidget);
  });

  testWidgets('sayfa görünmüyorken okundu sayılmaz', (t) async {
    final s = session();
    final c = await open(t, [s]);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    chats.add('client-1', 'selam', fromPc: true);
    await settle(t);
    expect(c.read(chatProvider(chat)).unread, 1);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(t);
    expect(c.read(chatProvider(chat)).unread, 0);
  });

  testWidgets('eski bilgisayarda bölüm yok', (t) async {
    await open(t, [FakeAgentSession()]);
    expect(find.byType(ChatView), findsNothing);
  });

  group('bilgisayarda', () {
    late ElevatedFakeAdmin admin;

    Future<void> openPc(WidgetTester t) async {
      tall(t);
      admin = ElevatedFakeAdmin();
      admin.clients.add(
        PairedClient(
          clientId: 'c2',
          name: 'Tablet',
          platform: 'android',
          pairedAt: DateTime.utc(2026, 12, 11, 9),
          lastSeenAt: DateTime.utc(2026, 12, 11, 10),
        ),
      );
      admin.chats.add('c1', 'telefondan', fromPc: false);
      await t.pumpWidget(
        app(
          const Scaffold(
            body: SingleChildScrollView(child: ThisDeviceScreen()),
          ),
          admin: admin,
          prefsStore: prefs,
        ),
      );
      await settle(t);
    }

    testWidgets('konuşmalar, okunmamış sayısı ve yanıt', (t) async {
      await openPc(t);
      expect(find.text('1 okunmamış'), findsOneWidget);
      await t.tap(find.text('Mesajlar'));
      await settle(t);
      expect(find.text('Tablet'), findsOneWidget);
      expect(find.textContaining('telefondan'), findsOneWidget);
      await t.tap(find.text('Çağrı Telefonu'));
      await settle(t);
      await t.enterText(find.byType(TextField), 'yanıt');
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(t);
      expect(
        [for (final m in admin.chats.of('c1')) (m.text, m.fromPc)],
        [('telefondan', false), ('yanıt', true)],
      );
      expect(admin.chats.of('c1').first.read, isTrue);
      expect(admin.chats.of('c2'), isEmpty);
    });

    testWidgets('bildirime tıklayınca konuşma bir kez açılır', (t) async {
      t.view.physicalSize = const Size(1280, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      admin = ElevatedFakeAdmin();
      admin.chats.add('c1', 'telefondan', fromPc: false);
      final tray = FakeTray()..chat = 'c1'; // uygulama bildirimden açıldı
      await t.pumpWidget(
        app(
          const PcShell(settings: SizedBox()),
          admin: admin,
          prefsStore: prefs,
          tray: tray,
        ),
      );
      await settle(t);
      expect(find.byType(ChatView), findsOneWidget);
      expect(find.text('telefondan'), findsOneWidget);
      expect(admin.chats.of('c1').first.read, isTrue);
      // Aynı konuşma açıkken ikinci sayfa eklenmez; tanınmayan cihaz yok sayılır.
      for (final id in ['c1', 'yabancı']) {
        tray
          ..chat = id
          ..chats_.add(null);
        await settle(t);
      }
      await t.tap(find.byType(BackButton));
      await settle(t);
      expect(find.byType(ChatView), findsNothing);
      // Yeni mesaj yan menüde sayılır.
      admin.chats.add('c1', 'bir daha', fromPc: false);
      admin.events_.add(const RcEvent('message.received', {}));
      await settle(t);
      expect(find.bySemanticsLabel(RegExp('1 okunmamış')), findsWidgets);
    });
  });

  testWidgets('okunmamış sayısı menü tuşunda; okununca düşer', (t) async {
    final s = session();
    tall(t);
    chats.add('client-1', 'bir', fromPc: true);
    chats.add('client-1', 'iki', fromPc: true);
    await t.pumpWidget(
      app(
        const PhoneShell(settings: SettingsPage(wide: false)),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s]),
        prefsStore: prefs,
      ),
    );
    await settle(t);
    ProviderScope.containerOf(t.element(find.byType(PhoneShell)))
        .read(navProvider.notifier)
        .openDevice(a.deviceId);
    await settle(t);
    final badge = find.descendant(
      of: find.byType(PhoneBar),
      matching: find.text('2'),
    );
    expect(badge, findsOneWidget);
    await FakeMessages(chats, 'client-1').read(2);
    await settle(t);
    expect(badge, findsNothing);
  });
}
