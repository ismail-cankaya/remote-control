import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/screens/panel/processes_tab.dart';
import 'package:rc_ui/src/screens/settings/pc_alert_settings.dart';

import 'fakes.dart';

class _Alerts implements PcAlerts {
  var kinds = <PcAlertKind>{};
  String? error;
  var allowed = true;
  final synced = <List<String>>[];

  @override
  Future<PcAlertState> get(String deviceId) async =>
      (kinds: kinds, error: error);
  @override
  Future<void> set(PairedAgent agent, Set<PcAlertKind> k) async => kinds = k;
  @override
  Future<bool> ask() async => allowed;
  @override
  Future<void> sync(List<PairedAgent> agents) async =>
      synced.add([for (final a in agents) a.deviceId]);
  final read = <(String, int)>[];
  @override
  Future<void> messagesRead(String deviceId, int upTo) async =>
      read.add((deviceId, upTo));
  late void Function(String) open, openBalance, openGuard, openLock;
  @override
  void listen(
    void Function(String deviceId) onOpenChat,
    void Function(String deviceId) onOpenBalance,
    void Function(String deviceId) onOpenGuard,
    void Function(String deviceId) onOpenLock,
  ) {
    openLock = onOpenLock;
    open = onOpenChat;
    openBalance = onOpenBalance;
    openGuard = onOpenGuard;
  }
}

void main() {
  late _Alerts alerts;
  setUp(() => alerts = _Alerts());

  Future<void> pump(WidgetTester t, {bool phone = true}) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          if (phone) pcAlertsProvider.overrideWithValue(alerts),
          appPrefsStoreProvider.overrideWithValue(FakePrefsStore()),
        ],
        child: RcApp(
          home: Scaffold(
            body: ListView(children: [PcAlertSettings(agent('pc'))]),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('uyarılar ayrı ayrı açılıp kapanır', (t) async {
    await pump(t);
    expect(alerts.kinds, isEmpty);
    await t.tap(find.text('Disk dolunca'));
    await t.pumpAndSettle();
    await t.tap(find.text('Pil azalınca'));
    await t.pumpAndSettle();
    expect(alerts.kinds, {PcAlertKind.disk, PcAlertKind.battery});
    await t.tap(find.text('Disk dolunca'));
    await t.pumpAndSettle();
    expect(alerts.kinds, {PcAlertKind.battery});
  });

  testWidgets('izin yoksa ve ajan eskiyse söylenir', (t) async {
    alerts
      ..allowed = false
      ..error = 'old';
    await pump(t);
    expect(find.text('Bilgisayardaki uygulamayı güncelleyin'), findsOneWidget);
    await t.tap(find.text('Pil azalınca'));
    await t.pumpAndSettle();
    expect(find.textContaining('bildirimlere izin verin'), findsOneWidget);
  });

  testWidgets('işlem bitişi izlenir ve uyarı türü açılır', (t) async {
    tall(t);
    alerts.kinds = {PcAlertKind.disk};
    const p = ProcessInfo(
      pid: 20,
      name: 'render.exe',
      cpuPercent: 1,
      memoryBytes: 1,
      sessionId: 1,
    );
    final s = FakeAgentSession(procs: const [p]);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          pcAlertsProvider.overrideWithValue(alerts),
          agentGatewayProvider.overrideWithValue(FakeGateway(sessions: [s])),
          pairedAgentStoreProvider.overrideWithValue(FakeStore([agent('pc')])),
          appPrefsStoreProvider.overrideWithValue(FakePrefsStore()),
        ],
        child: RcApp(
          home: Scaffold(
            body: ProcessesTab(deviceId: 'pc', caps: caps()),
          ),
        ),
      ),
    );
    await settle(t);
    await t.tap(find.byTooltip('Bitince haber ver'));
    await settle(t);
    expect(s.calls, contains('watch:20:render.exe:true'));
    expect(alerts.kinds, {PcAlertKind.disk, PcAlertKind.job});
    await t.tap(find.byTooltip('Haber vermekten vazgeç'));
    await settle(t);
    expect(s.calls.last, 'watch:20:render.exe:false');
    expect(find.byTooltip('Bitince haber ver'), findsOneWidget);
  });

  testWidgets('sohbet bildirimi önerir; okununca bildirim kalkar', (t) async {
    tall(t);
    final chats = FakeChatStore()..add('client-1', 'selam', fromPc: true);
    final s = FakeAgentSession(
      capabilities: caps(
        extra: {Cap.messageChat, Cap.balanceLimit, Cap.balanceExtra},
      ),
    )..messages = FakeMessages(chats, 'client-1');
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          pcAlertsProvider.overrideWithValue(alerts),
          agentGatewayProvider.overrideWithValue(FakeGateway(sessions: [s])),
          pairedAgentStoreProvider.overrideWithValue(FakeStore([agent('pc')])),
          appPrefsStoreProvider.overrideWithValue(FakePrefsStore()),
        ],
        child: const RcApp(
          home: Scaffold(body: ChatView(chat: (device: 'pc', client: null))),
        ),
      ),
    );
    await settle(t);
    expect(alerts.read, [('pc', 1)]);
    await t.tap(find.text('Bildirimleri aç'));
    await settle(t);
    expect(alerts.kinds, {PcAlertKind.message});
    expect(find.text('Bildirimleri aç'), findsNothing);
  });

  testWidgets('bildirime dokununca konuşma açılır', (t) async {
    final session = FakeAgentSession(
      capabilities: caps(
        extra: {Cap.messageChat, Cap.balanceLimit, Cap.balanceExtra},
      ),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          pcAlertsProvider.overrideWithValue(alerts),
          agentGatewayProvider.overrideWithValue(
            FakeGateway(sessions: [session]),
          ),
          pairedAgentStoreProvider.overrideWithValue(FakeStore([agent('pc')])),
          appPrefsStoreProvider.overrideWithValue(FakePrefsStore()),
          agentDiscoveryProvider.overrideWithValue(FakeDiscovery()),
        ],
        child: const RcApp(home: PhoneShell(settings: SizedBox())),
      ),
    );
    await settle(t);
    final nav = ProviderScope.containerOf(t.element(find.byType(PhoneShell)));
    alerts.open('yabancı');
    await settle(t);
    expect(nav.read(navProvider).deviceId, isNull);
    alerts.open('pc');
    await settle(t);
    expect(nav.read(navProvider).deviceId, 'pc');
    expect(nav.read(navProvider).section, DeviceSection.messages);
    // Ek süre bildirimi Dijital denge bölümünü açar; sınır varsa bildirimi açmayı önerir.
    alerts.openBalance('pc');
    await settle(t);
    expect(nav.read(navProvider).section, DeviceSection.balance);
    expect(find.textContaining('haber verilsin mi'), findsNothing);
    session.balance.set(
      's-cocuk',
      rules: const [
        BalanceRule(id: 1, minutes: 60, action: BalanceAction.warn),
      ],
    );
    await settle(t);
    await t.tap(
      find.descendant(
        of: find.ancestor(
          of: find.textContaining('haber verilsin mi'),
          matching: find.byType(Row),
        ),
        matching: find.byType(TextButton),
      ),
    );
    await settle(t);
    expect(alerts.kinds, {PcAlertKind.ask});
    expect(find.textContaining('haber verilsin mi'), findsNothing);
  });

  testWidgets('masaüstünde görünmez', (t) async {
    await pump(t, phone: false);
    expect(find.byType(SwitchRow), findsNothing);
  });
}
