import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

PhoneCall _call(String id, {String caller = 'Ayşe', bool silenced = false}) =>
    PhoneCall(id: id, app: 'Telefon', caller: caller, silenced: silenced);

void main() {
  final a = agent('tel', name: 'Galaxy').copyWith(platform: 'android');
  late FakeTray tray;
  late FakePrefsStore prefs;

  FakeAgentSession phone([CapabilityState s = CapabilityState.available]) =>
      FakeAgentSession(
        info: androidInfo,
        capabilities: withCalls(androidCaps(), s),
      );

  /// Gerçek PC kabuğu. Bağlantıyı pano eşitleme açar; kapalıysa aramaları paylaştığı bilinen
  /// telefon için arama izleme.
  Future<ProviderContainer> open(
    WidgetTester t,
    FakeGateway gw, {
    AppPrefs base = const AppPrefs(),
  }) async {
    t.view.physicalSize = const Size(1300, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    addTearDown(
      () => t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
    );
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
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
        prefs: base,
      ),
    );
    await settle(t);
    return ProviderScope.containerOf(t.element(find.byType(PcShell)));
  }

  const known = AppPrefs(clipboardOff: {'tel'}, callDevices: {'tel'});

  void ring(FakeAgentSession s, PhoneCall c) =>
      s.callEvents_.add(CallIncoming(c));

  testWidgets('arayan görünür, susturulur, bitince kalkar', (t) async {
    final s = phone();
    await open(t, FakeGateway(sessions: [s]));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(prefs.last.callDevices, {'tel'}); // telefondan öğrenildi
    ring(s, _call('1', caller: '0555'));
    await t.pump();
    await t.pump();
    expect(tray.shown, [('Gelen arama: 0555', 'Telefon · Galaxy', 'call:tel')]);
    ring(s, _call('1')); // ad sonradan geldi: ikinci uyarı yok
    await settle(t);
    expect(tray.shown, hasLength(1));
    expect(find.text('Ayşe'), findsOneWidget);
    await t.tap(find.text('Sustur'));
    await settle(t);
    expect(s.calls.last, 'silence:1');
    ring(s, _call('1', silenced: true));
    await settle(t);
    expect(find.text('Zil susturuldu'), findsOneWidget);
    expect(find.text('Sustur'), findsNothing);
    expect(tray.cleared, isEmpty);
    s.callEvents_.add(const CallEnded('1'));
    await settle(t);
    expect(find.text('Ayşe'), findsNothing);
    expect(tray.cleared, ['call:tel']);
  });

  testWidgets('susturma hatası görünür; biten aramanınki görünmez', (t) async {
    final s = phone()..phoneCalls = [_call('1', caller: '')];
    await open(t, FakeGateway(sessions: [s]));
    expect(find.text('Bilinmeyen arayan'), findsOneWidget);
    expect(tray.shown, isEmpty); // pencere önde: şerit yeter
    s.callError = const RcRemoteException('unavailable', 'x', {
      'reason': 'not_silenced',
    });
    await t.tap(find.text('Sustur'));
    await settle(t);
    expect(find.text('Telefon zili susturmaya izin vermedi'), findsOneWidget);
    s.callError = const RcRemoteException('conflict', 'x', {'reason': 'ended'});
    await t.tap(find.text('Sustur'));
    await settle(t);
    expect(find.text('Telefon zili susturmaya izin vermedi'), findsNothing);
    await t.tap(find.byTooltip('Gizle'));
    await settle(t);
    expect(find.text('Bilinmeyen arayan'), findsNothing);
    ring(s, _call('2')); // gizlenen yalnız o aramadır
    await settle(t);
    expect(find.text('Ayşe'), findsOneWidget);
  });

  testWidgets('yalnız telefonun izin verdiği düğmeler görünür', (t) async {
    final s = phone()..phoneCalls = [_call('1')];
    await open(t, FakeGateway(sessions: [s]));
    expect(find.text('Yanıtla'), findsNothing);
    expect(find.text('Reddet'), findsNothing);
    ring(
      s,
      const PhoneCall(
        id: '1',
        app: 'Telefon',
        caller: 'Ayşe',
        canAnswer: true,
        canDecline: true,
      ),
    );
    await settle(t);
    s.callError = const RcRemoteException('unavailable', 'x', {
      'reason': 'not_done',
    });
    await t.tap(find.text('Yanıtla'));
    await settle(t);
    expect(s.calls.last, 'answer:1');
    expect(find.text('Telefon bunu yapamadı, telefondan deneyin'), findsOne);
    s.callError = null;
    await t.tap(find.text('Reddet'));
    await settle(t);
    expect(s.calls.last, 'decline:1');
    expect(find.text('Ayşe'), findsOneWidget); // sonucu telefon bildirir
    s.callEvents_.add(const CallEnded('1'));
    await settle(t);
    expect(find.text('Ayşe'), findsNothing);
  });

  testWidgets('üstte tam sayfa varken de görünür', (t) async {
    final s = phone();
    await open(t, FakeGateway(sessions: [s]));
    t
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => const HelpPage()));
    await settle(t);
    ring(s, _call('1'));
    await settle(t);
    await t.tap(find.text('Sustur'));
    await settle(t);
    expect(s.calls.last, 'silence:1');
  });

  testWidgets('içerik gizliyken uyarıda arayan yazmaz', (t) async {
    final s = phone();
    await open(
      t,
      FakeGateway(sessions: [s]),
      base: const AppPrefs(hideNotificationContent: true),
    );
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    ring(s, _call('1'));
    await t.pump();
    await t.pump();
    expect(tray.shown, [('Gelen arama', 'Telefon · Galaxy', 'call:tel')]);
  });

  testWidgets('kopunca kalkar; yeniden bağlanınca süren arama döner, uyarı '
      'yinelenmez', (t) async {
    final s1 = phone();
    final s2 = phone()..phoneCalls = [_call('1')];
    final gw = FakeGateway(sessions: [s1, s2]);
    await open(t, gw, base: known);
    expect(tray.active, [true]); // pencere kapansa da bağlı kalır
    for (final x in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      t.binding.handleAppLifecycleStateChanged(x);
    }
    ring(s1, _call('1'));
    await t.pump();
    await t.pump();
    expect(tray.shown, hasLength(1));
    s1.drop();
    await t.pump();
    await t.pump();
    expect(tray.cleared, ['call:tel']);
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    await t.pump();
    expect(gw.openCalls, 2);
    expect(tray.shown, hasLength(1));
    for (final x in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(x);
    }
    await settle(t);
    expect(find.text('Ayşe'), findsOneWidget);
  });

  testWidgets('uyarıda adı yazan arama bitince uyarı kalkar', (t) async {
    final s = phone();
    await open(t, FakeGateway(sessions: [s]));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    ring(s, _call('1'));
    ring(s, _call('2', caller: 'Ali'));
    await t.pump();
    await t.pump();
    expect(tray.shown.last.$1, 'Gelen arama: Ali');
    s.callEvents_.add(const CallEnded('2'));
    await settle(t);
    expect(tray.cleared, ['call:tel']);
    expect(find.text('Ayşe'), findsOneWidget);
  });

  testWidgets('yeniden eşleştirilen telefona bağlanır', (t) async {
    final gw = FakeGateway(
      sessions: [phone()],
      openError: const RcRemoteException('unauthorized', 'x', null),
    );
    final c = await open(t, gw, base: known);
    final before = gw.openCalls;
    gw.openError = null;
    await c
        .read(pairedAgentsProvider.notifier)
        .add(
          PairedAgent(
            deviceId: a.deviceId,
            name: a.name,
            host: a.host,
            port: a.port,
            fingerprint: 'yeni',
            token: 'yeni',
            platform: 'android',
          ),
        );
    await settle(t);
    expect(gw.openCalls, before + 1);
    expect(gw.session.calls, contains('calls:true'));
  });

  testWidgets('yanıt beklenirken biten arama geri gelmez', (t) async {
    final gate = Completer<void>();
    final s = phone()
      ..phoneCalls = [_call('1'), _call('2', caller: 'Ali')]
      ..callsGate = gate;
    await open(t, FakeGateway(sessions: [s]));
    s.callEvents_.add(const CallEnded('1'));
    await t.pump();
    gate.complete();
    await settle(t);
    expect(find.text('Ayşe'), findsNothing);
    expect(find.text('Ali'), findsOneWidget);
  });

  testWidgets('telefon paylaşmıyorsa istenmez; kapatınca unutulur', (t) async {
    final s = phone(CapabilityState.noPermission);
    await open(t, FakeGateway(sessions: [s]), base: known);
    expect(s.calls.where((c) => c.startsWith('calls')), isEmpty);
    expect(prefs.last.callDevices, isEmpty);
    expect(tray.active, [true, false]);
  });

  testWidgets('eski telefonda hiçbir şey değişmez', (t) async {
    final s = FakeAgentSession(info: androidInfo, capabilities: androidCaps());
    final gw = FakeGateway(sessions: [s]);
    final c = await open(t, gw, base: const AppPrefs(clipboardOff: {'tel'}));
    expect(gw.openCalls, 0); // yalnız arama için bağlanılmaz
    expect(tray.active, [false]);
    c.read(navProvider.notifier).openDevice('tel');
    await settle(t);
    expect(s.calls.where((c) => c.startsWith('calls')), isEmpty);
  });

  testWidgets('bu PC\'de kapatılınca abonelik biter', (t) async {
    final s = phone()..phoneCalls = [_call('1')];
    final c = await open(t, FakeGateway(sessions: [s]), base: known);
    c
        .read(navProvider.notifier)
        .openDevice('tel', section: DeviceSection.notifications);
    await settle(t);
    expect(find.text('Ayşe'), findsOneWidget);
    await t.tap(find.text('Gelen aramaları bu PC\'de göster'));
    await settle(t);
    expect(find.text('Ayşe'), findsNothing);
    expect(s.calls.last, 'calls:false');
    expect(prefs.last.callsOff, {'tel'});
    expect(tray.active.last, isFalse);
  });
}
