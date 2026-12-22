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

  testWidgets('masaüstünde görünmez', (t) async {
    await pump(t, phone: false);
    expect(find.byType(SwitchRow), findsNothing);
  });
}
