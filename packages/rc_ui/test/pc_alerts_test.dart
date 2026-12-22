import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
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
    expect(alerts.kinds, PcAlertKind.values.toSet());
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

  testWidgets('masaüstünde görünmez', (t) async {
    await pump(t, phone: false);
    expect(find.byType(SwitchRow), findsNothing);
  });
}
