import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_mobile/agent_channel_gateway.dart';
import 'package:rc_mobile/permissions_screen.dart';
import 'package:rc_ui/rc_ui.dart';

class FakeAgent implements AgentControl {
  var perms = {
    'accessibility': true,
    'allFiles': false,
    'notificationPolicy': false,
    'batteryOptimization': true,
    'notifications': true,
  };
  final opened = <String>[];
  final permsChanged = StreamController<void>.broadcast();
  final statusCtl = StreamController<void>.broadcast();

  @override
  Future<Map<String, bool>> permissions() async => {...perms};
  @override
  Future<void> openPermission(String name) async => opened.add(name);
  @override
  Future<ScreenShareSettings> screenSettings() async =>
      const ScreenShareSettings(keepSharing: false, autoConsent: false);
  @override
  Future<ScreenShareSettings> setScreenSettings({
    bool? keepSharing,
    bool? autoConsent,
  }) => throw UnimplementedError();
  @override
  Stream<void> get permissionsChanged => permsChanged.stream;
  @override
  Stream<void> get statusChanged => statusCtl.stream;
  @override
  Future<AgentStatus> status() async =>
      const AgentStatus(running: true, port: 47800, connections: 0);
  @override
  Future<void> setEnabled(bool enabled) async {}
}

Widget app(FakeAgent a) => ProviderScope(
  overrides: [agentControlProvider.overrideWithValue(a)],
  child: MaterialApp(
    locale: const Locale('tr'),
    localizationsDelegates: RcLocalizations.localizationsDelegates,
    supportedLocales: RcLocalizations.supportedLocales,
    home: const PermissionsScreen(),
  ),
);

void main() {
  testWidgets('shows granted and denied rows', (t) async {
    await t.pumpWidget(app(FakeAgent()));
    await t.pumpAndSettle();
    expect(find.text('İzinler'), findsOneWidget);
    expect(find.text('Erişilebilirlik hizmeti'), findsOneWidget);
    expect(find.text('Tüm dosyalara erişim'), findsOneWidget);
    expect(find.text('Rahatsız Etmeyin erişimi'), findsOneWidget);
    expect(find.text('Pil kısıtlamasından muaf'), findsOneWidget);
    expect(find.text('Bildirimler'), findsOneWidget);
    expect(find.text('Verildi'), findsNWidgets(3));
    expect(find.widgetWithText(FilledButton, 'Ver'), findsNWidgets(2));
  });

  testWidgets('Ver opens permission by name', (t) async {
    final a = FakeAgent();
    await t.pumpWidget(app(a));
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('Tüm dosyalara erişim'),
          matching: find.byType(ListTile),
        ),
        matching: find.widgetWithText(FilledButton, 'Ver'),
      ),
    );
    expect(a.opened, ['allFiles']);
  });

  testWidgets('refreshes on permissionsChanged', (t) async {
    final a = FakeAgent();
    await t.pumpWidget(app(a));
    await t.pumpAndSettle();
    expect(find.text('Verildi'), findsNWidgets(3));
    a.perms['allFiles'] = true;
    a.permsChanged.add(null);
    await t.pumpAndSettle();
    expect(find.text('Verildi'), findsNWidgets(4));
  });
}
