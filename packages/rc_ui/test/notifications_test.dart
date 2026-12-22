import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

const _device = 'Galaxy telefon';

void main() {
  final a = agent('pc-1', name: _device).copyWith(platform: 'android');
  late FakeTray tray;
  late FakePrefsStore prefs;

  FakeAgentSession phone([CapabilityState s = CapabilityState.available]) =>
      FakeAgentSession(
        info: androidInfo,
        capabilities: withNotifications(androidCaps(), s),
      );

  /// Gerçek PC kabuğu; [on]: yansıtma açık.
  Future<ProviderContainer> open(
    WidgetTester t,
    FakeGateway gw, {
    bool on = true,
    // Pano eşitleme kapalı: bağlantıyı burada yalnız bildirimler açsın.
    AppPrefs base = const AppPrefs(clipboardOff: {'pc-1'}),
  }) async {
    t.view.physicalSize = const Size(1300, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    tray = FakeTray();
    prefs = FakePrefsStore();
    await t.pumpWidget(
      app(
        const PcShell(
          thisDevice: SizedBox(),
          settings: SettingsPage(wide: true),
        ),
        store: FakeStore([a]),
        gateway: gw,
        tray: tray,
        prefsStore: prefs,
        prefs: base.copyWith(mirrorDevices: on ? {'pc-1'} : {}),
      ),
    );
    await settle(t);
    return ProviderScope.containerOf(t.element(find.byType(PcShell)));
  }

  Future<void> openPage(WidgetTester t, ProviderContainer c) async {
    c
        .read(navProvider.notifier)
        .openDevice('pc-1', section: DeviceSection.notifications);
    await settle(t);
  }

  testWidgets('bildirime yanıt verilir; değişmişse metin durur', (t) async {
    const reply = NotificationAction(1, 'Yanıtla', reply: true);
    final s = phone()
      ..phoneNotifications = [
        note('k', actions: const [reply]),
        note('b', title: 'Ali'),
      ];
    final c = await open(t, FakeGateway(sessions: [s]));
    await openPage(t, c);
    await t.tap(find.text('Yanıtla'));
    await settle(t);
    await t.enterText(find.byType(TextField), ' Olur, 8 gibi ');
    // Yazarken yeni mesaj gelse de metin durur.
    s.post(note('k', text: 'yeni', actions: const [reply]));
    await settle(t);
    s.notificationsError = const RcRemoteException('conflict', 'değişti', {
      'reason': 'changed',
    });
    await t.tap(find.byTooltip('Yanıtı gönder'));
    await settle(t);
    expect(find.textContaining('gönderilmedi'), findsOneWidget);
    expect(find.text(' Olur, 8 gibi '), findsOneWidget);
    s.notificationsError = null;
    await t.tap(find.byTooltip('Yanıtı gönder'));
    await settle(t);
    expect(s.calls.last, 'action:k:Yanıtla:Olur, 8 gibi');
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('bildirimin diğer düğmesine basılır', (t) async {
    final s = phone()
      ..phoneNotifications = [
        note(
          'k',
          actions: const [
            NotificationAction(1, 'Yanıtla', reply: true),
            NotificationAction(2, 'Okundu olarak işaretle'),
          ],
        ),
      ];
    final c = await open(t, FakeGateway(sessions: [s]));
    await openPage(t, c);
    await t.tap(find.text('Okundu olarak işaretle'));
    await settle(t);
    expect(s.calls.last, 'action:k:Okundu olarak işaretle:null');
    expect(find.textContaining('Telefonda yapıldı'), findsOneWidget);
    s.notificationsError = const RcRemoteException('unavailable', 'kilitli', {
      'reason': 'locked',
    });
    await t.tap(find.text('Okundu olarak işaretle'));
    await settle(t);
    expect(find.textContaining('kilidini açın'), findsOneWidget);
  });

  testWidgets('kapalıyken bağlanılmaz, simge yok; cihaz sayfası da istemez', (
    t,
  ) async {
    final s = phone()..phoneNotifications = [note('k')];
    final gw = FakeGateway(sessions: [s]);
    final c = await open(t, gw, on: false);
    expect(gw.openCalls, 0);
    expect(tray.active, [false]);
    await openPage(t, c);
    expect(find.text('Akşam görüşelim mi?'), findsNothing);
    expect(s.calls.where((x) => x.startsWith('subscribe')), isEmpty);
    expect(s.calls, isNot(contains('notifications')));

    await t.tap(find.text('Bildirimleri bu PC\'de göster'));
    await settle(t);
    expect(find.text('Akşam görüşelim mi?'), findsOneWidget);
    expect(tray.active, [false, true]);
    expect(prefs.last.mirrorDevices, {'pc-1'});
    expect(tray.shown, isEmpty); // ilk listedekiler eski
    expect(gw.openCalls, 1); // sayfayla aynı bağlantı

    await t.tap(find.text('Bildirimleri bu PC\'de göster'));
    await settle(t);
    expect(s.calls.last, 'subscribe:false');
    expect(tray.active, [false, true, false]);
    s.notificationEvents_.add(NotificationPosted(note('y')));
    await settle(t);
    expect(tray.shown, isEmpty);
  });

  testWidgets('cihaz seçili değilken uyarı; toplama; sessiz ve kapatılan', (
    t,
  ) async {
    final s = phone();
    final gw = FakeGateway(sessions: [s]);
    await open(t, gw);
    expect(gw.openCalls, 1);
    expect(tray.active, [true]);
    s.post(note('1'));
    await t.pump();
    expect(tray.shown, [('Sohbet: Ayşe', 'Akşam görüşelim mi?', 'pc-1')]);
    s.post(note('sessiz', silent: true));
    s.post(note('2', app: 'Posta'));
    s.post(note('3', title: 'Ali'));
    s.post(note('3', title: 'Ali', text: 'güncel'));
    s.post(note('4', app: 'Banka'));
    s.unpost('4');
    await t.pump();
    expect(tray.shown, hasLength(1));
    await t.pump(kAlertGap);
    expect(tray.shown.last, ('2 yeni bildirim', 'Sohbet, Posta', 'pc-1'));
    await t.pump(kAlertGap);
    await t.pump(kAlertGap);
    expect(tray.shown, hasLength(2));
    // Sessizlikten sonra yeniden hemen.
    s.post(note('5', text: ''));
    await t.pump();
    expect(tray.shown.last, (
      'Sohbet: Ayşe',
      'Yeni bildirim · $_device',
      'pc-1',
    ));
    await t.pump(kAlertGap);
  });

  testWidgets('içerik gizliyken yalnız uygulama adı', (t) async {
    final s = phone();
    await open(
      t,
      FakeGateway(sessions: [s]),
      base: const AppPrefs(hideNotificationContent: true),
    );
    s.post(note('1'));
    await t.pump();
    expect(tray.shown, [('Sohbet', 'Yeni bildirim · $_device', 'pc-1')]);
    await t.pump(kAlertGap);
  });

  testWidgets('uyarıya dokunmak bölümü açar; bakılan liste uyarı çıkarmaz', (
    t,
  ) async {
    final s = phone();
    final c = await open(t, FakeGateway(sessions: [s]));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tray.clicks_.add('silinmiş');
    await settle(t);
    expect(c.read(navProvider).deviceId, isNull);
    tray.clicks_.add('pc-1');
    await settle(t);
    expect(c.read(navProvider).section, DeviceSection.notifications);
    s.post(note('1'));
    await settle(t);
    expect(find.text('Akşam görüşelim mi?'), findsOneWidget);
    expect(tray.shown, isEmpty);
    // Pencere arkadayken çıkar.
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    s.post(note('2'));
    await t.pump();
    expect(tray.shown, hasLength(1));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump(kAlertGap);
  });

  testWidgets('kopunca pencere gizliyken de yeniden bağlanır; yalnız yeniler', (
    t,
  ) async {
    final s1 = phone()..phoneNotifications = [note('eski')];
    final s2 = phone()
      ..phoneNotifications = [
        note('sessiz', silent: true),
        note('kopukken', app: 'Posta'),
        note('eski'),
      ];
    final gw = FakeGateway(sessions: [s1, s2]);
    await open(t, gw);
    for (final x in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      t.binding.handleAppLifecycleStateChanged(x);
    }
    s1.drop();
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    await t.pump();
    expect(gw.openCalls, 2);
    expect(s2.calls, containsAllInOrder(['subscribe:true', 'notifications']));
    expect(tray.shown.map((x) => x.$1), ['Posta: Ayşe']);
    for (final x in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(x);
    }
    await t.pump(kAlertGap);
  });

  testWidgets('liste beklenirken kapatılırsa abonelik biter', (t) async {
    final s = phone()..notificationsGate = Completer<void>();
    final c = await open(t, FakeGateway(sessions: [s]));
    await openPageNoSettle(t, c);
    expect(s.calls.last, 'notifications');
    await t.tap(find.text('Bildirimleri bu PC\'de göster'));
    await settle(t);
    expect(s.calls.last, 'subscribe:false');
  });

  testWidgets('yeniden eşleştirilen telefona bağlanır', (t) async {
    final s = phone();
    final gw = FakeGateway(
      sessions: [s],
      openError: const RcPairingException('revoked'),
    );
    final c = await open(t, gw);
    await t.pump(const Duration(minutes: 2));
    final n = gw.openCalls;
    gw.openError = null;
    await c
        .read(pairedAgentsProvider.notifier)
        .add(
          PairedAgent(
            deviceId: a.deviceId,
            name: a.name,
            host: a.host,
            port: a.port,
            fingerprint: a.fingerprint,
            token: 'yeni-anahtar',
          ),
        );
    await settle(t);
    expect(gw.openCalls, n + 1);
    expect(s.calls, contains('subscribe:true'));
  });

  testWidgets('kopukken aynı sohbete gelen mesaj uyarır', (t) async {
    final s1 = phone()..phoneNotifications = [note('k'), note('eski')];
    final s2 = phone()
      ..phoneNotifications = [
        note('k', text: 'Neredesin?', time: DateTime.utc(2026, 12, 22, 11)),
        note('eski'),
      ];
    final gw = FakeGateway(sessions: [s1, s2]);
    await open(t, gw);
    s1.drop();
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    await t.pump();
    expect(tray.shown.map((x) => x.$2), ['Neredesin?']);
    await t.pump(kAlertGap);
  });

  testWidgets('arada kapanıp açılan paylaşımda yeniden abone olur; '
      'kapanınca bekleyen uyarı çıkmaz', (t) async {
    final s = phone();
    await open(t, FakeGateway(sessions: [s]));
    s.changes.add(withNotifications(androidCaps()));
    await settle(t);
    expect(s.calls.where((x) => x == 'subscribe:true'), hasLength(2));
    s.post(note('1'));
    s.post(note('2'));
    await t.pump();
    s.changes.add(
      withNotifications(androidCaps(), CapabilityState.noPermission),
    );
    await t.pump();
    await t.pump(kAlertGap);
    await t.pump(kAlertGap);
    expect(tray.shown, hasLength(1));
  });

  testWidgets('üstte tam sayfa varken de çalışır', (t) async {
    final s1 = phone();
    final s2 = phone();
    final gw = FakeGateway(sessions: [s1, s2]);
    await open(t, gw);
    t
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => const HelpPage()));
    await settle(t);
    s1.drop();
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    await t.pump();
    expect(gw.openCalls, 2);
    s2.post(note('1'));
    await t.pump();
    expect(tray.shown, hasLength(1));
    await t.pump(kAlertGap);
  });

  testWidgets('gizli açılış: pencere hiç görünmeden bağlanır', (t) async {
    for (final x in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      t.binding.handleAppLifecycleStateChanged(x);
    }
    final s = phone();
    await open(t, FakeGateway(sessions: [s]));
    expect(tray.active, [true]);
    s.post(note('1'));
    await t.pump();
    expect(tray.shown, hasLength(1));
    for (final x in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(x);
    }
    await t.pump(kAlertGap);
  });

  testWidgets('ilk açılış hatası denenir; kalıcı hata denenmez', (t) async {
    final s = phone();
    final gw = FakeGateway(
      sessions: [s],
      openError: const RcUnreachableException('h', 1),
    );
    await open(t, gw, base: const AppPrefs(autoReconnect: false));
    final n = gw.openCalls;
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    expect(gw.openCalls, greaterThan(n));
    gw.openError = null;
    await t.pump(const Duration(seconds: 40));
    await t.pump();
    await t.pump();
    expect(s.calls, contains('subscribe:true'));
    // "Otomatik yeniden bağlan" kapalı olsa da yansıtma sürer.
    gw.openError = const RcPairingException('revoked');
    s.drop();
    await t.pump();
    await t.pump(const Duration(seconds: 40));
    final m = gw.openCalls;
    await t.pump(const Duration(minutes: 5));
    expect(gw.openCalls, m);
  });

  testWidgets('liste beklenirken gelen olay listeden günceldir', (t) async {
    final gate = Completer<void>();
    final s = phone()
      ..phoneNotifications = [note('x'), note('g', text: 'eski metin')]
      ..notificationsGate = gate;
    final c = await open(t, FakeGateway(sessions: [s]));
    await openPageNoSettle(t, c);
    s.unpost('x');
    s.post(note('g', text: 'yeni metin'));
    await t.pump();
    gate.complete();
    await settle(t);
    expect(find.text('yeni metin'), findsOneWidget);
    expect(find.text('eski metin'), findsNothing);
    expect(find.text('Akşam görüşelim mi?'), findsNothing);
  });

  testWidgets('Kapat telefonda da kapatır; kapatılamayan ve hata', (t) async {
    final s = phone()
      ..phoneNotifications = [
        note('k', title: 'Ayşe'),
        note('sabit', title: 'Sabit', clearable: false),
      ];
    final c = await open(t, FakeGateway(sessions: [s]));
    await openPage(t, c);
    expect(find.byTooltip('Kapat: Sabit'), findsNothing);
    s.notificationsError = const RcRemoteException('unavailable', 'x', {
      'reason': 'not_clearable',
    });
    await t.tap(find.byTooltip('Kapat: Ayşe'));
    await settle(t);
    expect(find.text('Bu bildirim uzaktan kapatılamaz'), findsOneWidget);
    s.notificationsError = null;
    await t.tap(find.byTooltip('Kapat: Ayşe'));
    await settle(t);
    expect(find.text('Ayşe'), findsNothing);
    expect(find.text('Sabit'), findsOneWidget);
    s.unpost('sabit');
    await settle(t);
    expect(find.text('Telefonda açık bildirim yok'), findsOneWidget);
  });

  testWidgets('telefonda kapatılınca içerik silinir, açılınca döner', (
    t,
  ) async {
    final s = phone()..phoneNotifications = [note('k')];
    final c = await open(t, FakeGateway(sessions: [s]));
    await openPage(t, c);
    s.changes.add(
      withNotifications(androidCaps(), CapabilityState.noPermission),
    );
    await settle(t);
    expect(find.text('Akşam görüşelim mi?'), findsNothing);
    expect(find.textContaining('bildirim paylaşımı kapalı'), findsOneWidget);
    s.changes.add(withNotifications(androidCaps()));
    await settle(t);
    expect(find.text('Akşam görüşelim mi?'), findsOneWidget);
    expect(tray.shown, isEmpty);
    expect(s.calls.where((x) => x == 'subscribe:true'), hasLength(2));
  });

  testWidgets('abonelik izin hatası verirse yol gösterilir', (t) async {
    final s = phone()
      ..notificationsError = const RcRemoteException('permission_denied', 'x');
    final c = await open(t, FakeGateway(sessions: [s]));
    await openPage(t, c);
    expect(find.textContaining('bildirim paylaşımı kapalı'), findsOneWidget);
  });

  test('bölüm yalnız PC\'de; eski ajanda yok', () {
    bool has(Capabilities c, {bool pc = true}) => visibleSections(
      c,
      'android',
      pc: pc,
    ).any((s) => s.def.id == DeviceSection.notifications);
    final c = withNotifications(androidCaps());
    expect(has(c), isTrue);
    expect(has(c, pc: false), isFalse);
    expect(has(androidCaps()), isFalse);
  });

  testWidgets('ayarlar: içeriği gizle ve açılışta başlat', (t) async {
    final c = await open(t, FakeGateway(sessions: [phone()]), on: false);
    c.read(navProvider.notifier).openSettings(SettingsSection.app);
    await settle(t);
    await t.ensureVisible(find.text('Windows açılınca başlat'));
    await t.tap(find.text('Windows açılınca başlat'));
    await settle(t);
    expect(tray.auto, isFalse); // önce yansıtma açılmalı
    expect(find.textContaining('Önce bir telefonla'), findsOneWidget);
    await t.tap(find.text('Uyarıda içeriği gizle'));
    await settle(t);
    expect(prefs.last.hideNotificationContent, isTrue);
    await c
        .read(appPrefsProvider.notifier)
        .change((p) => p.copyWith(mirrorDevices: {'pc-1'}));
    await settle(t);
    await t.tap(find.text('Windows açılınca başlat'));
    await settle(t);
    expect(tray.auto, isTrue);
  });
}

Future<void> openPageNoSettle(WidgetTester t, ProviderContainer c) async {
  c
      .read(navProvider.notifier)
      .openDevice('pc-1', section: DeviceSection.notifications);
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}
