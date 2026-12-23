import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/screens/panel/power_section.dart';
import 'package:rc_ui/src/screens/settings/remote_pc_settings.dart';

import 'fake_admin.dart';
import 'fakes.dart';

PairedClient client(String id, String name) => PairedClient(
  clientId: id,
  name: name,
  platform: 'android',
  pairedAt: DateTime.utc(2026, 12, 1),
  lastSeenAt: DateTime.utc(2026, 12, 24, 10),
);

const rule = AutomationRule(
  id: 'r1',
  trigger: AutomationTrigger.battery,
  action: AutomationAction.sleep,
  percent: 20,
);

Future<void> password(WidgetTester t) async {
  await t.enterText(
    find.byKey(const Key('elevationPassword')),
    FakeElevation.password,
  );
  await t.tap(find.text('Onayla'));
  await settle(t);
}

void main() {
  FakeAgentSession session({bool supported = true}) => FakeAgentSession(
    capabilities: caps(
      extra: {Cap.adminElevation, if (supported) Cap.adminRemote},
    ),
  );

  Future<ProviderContainer> open(WidgetTester t, FakeAgentSession s) async {
    tall(t);
    final a = agent('pc-1');
    s.admin
      ..clients = [client('client-1', 'Telefonum'), client('c2', 'Tablet')]
      ..automations_ = const Automations(rules: [rule], battery: true);
    await t.pumpWidget(
      app(
        Scaffold(
          body: SingleChildScrollView(
            child: Consumer(
              builder: (_, ref, _) {
                ref.watch(agentSessionProvider(a.deviceId));
                return ref.watch(pairedAgentProvider(a.deviceId)) == null
                    ? const Text('cihaz yok')
                    : RemotePcSettings(a);
              },
            ),
          ),
        ),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s]),
      ),
    );
    await settle(t);
    return ProviderScope.containerOf(t.element(find.byType(Scaffold)));
  }

  testWidgets('ayar parolayla değişir; listeler yalnız Yönetici Modu ile', (
    t,
  ) async {
    final s = session();
    await open(t, s);
    expect(find.text('Bilgisayarın ayarları'), findsOneWidget);
    expect(find.text('Yalnız bilgisayardan değiştirilir'), findsOneWidget);
    expect(find.text('Tablet'), findsNothing);
    expect(s.admin.calls, isEmpty);

    await t.tap(find.text('Pano paylaşımı'));
    await settle(t);
    await password(t);
    expect(s.admin.calls, contains('change false null null'));
    expect(find.text('Tablet'), findsOneWidget);
    expect(find.textContaining('Bu cihaz ·'), findsOneWidget);
    expect(find.text('Otomasyonlar'), findsOneWidget);

    // Süre doldu: listeler kapanır.
    s.elevation.set(false);
    await settle(t);
    expect(find.text('Tablet'), findsNothing);
    expect(find.text('Otomasyonlar'), findsNothing);
  });

  testWidgets('öteki yöneticinin değişikliği hemen görünür', (t) async {
    final s = session()..elevation.active = true;
    await open(t, s);
    SwitchRow row() =>
        t.widget(find.widgetWithText(SwitchRow, 'Pano paylaşımı'));
    expect(row().value, isTrue);
    s.admin.events_.add(
      const RcEvent('admin.settings.changed', {
        'elevationMethod': 'password',
        'allowClipboard': false,
        'strictMode': true,
      }),
    );
    s.admin.clients = [client('c3', 'Yeni telefon')];
    s.admin.events_.add(const RcEvent('admin.devices.changed'));
    s.admin.automations_ = const Automations();
    s.admin.events_.add(const RcEvent('admin.automations.changed'));
    await settle(t);
    expect(row().value, isFalse);
    expect(find.text('Yeni telefon'), findsOneWidget);
    expect(find.text('Tablet'), findsNothing);
    expect(find.byTooltip('Kuralı sil'), findsNothing);
  });

  testWidgets('başka cihazın eşleşmesi kaldırılır', (t) async {
    final s = session()..elevation.active = true;
    await open(t, s);
    await t.tap(find.bySemanticsLabel(RegExp('Tablet.*')).last);
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'İptal et').last);
    await settle(t);
    expect(s.admin.calls, contains('revoke c2'));
    expect(find.text('Tablet'), findsNothing);
    expect(find.text('cihaz yok'), findsNothing);
  });

  testWidgets('kendi eşleşmesini kaldıran telefonda bilgisayar da silinir', (
    t,
  ) async {
    final s = session()..elevation.active = true;
    await open(t, s);
    await t.tap(find.bySemanticsLabel(RegExp('Telefonum.*')).last);
    await settle(t);
    expect(find.textContaining('listeden çıkar'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'İptal et').last);
    await settle(t);
    expect(s.admin.calls, contains('revoke client-1'));
    expect(find.text('cihaz yok'), findsOneWidget);
  });

  testWidgets('eski sürümde bölüm görünmez', (t) async {
    await open(t, session(supported: false));
    expect(find.text('Bilgisayarın ayarları'), findsNothing);
  });

  testWidgets('sıkı modda bölümler parola ister, genel bakış açık kalır', (
    t,
  ) async {
    tall(t);
    final s = session()..elevation.strict = true;
    final a = agent('pc-1');
    await t.pumpWidget(
      app(
        DeviceHarness(a),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s]),
      ),
    );
    await settle(t);
    expect(find.text("Yönetici Modu'nu aç"), findsNothing);
    await openSection(t, DeviceSection.power);
    expect(find.textContaining('sıkı mod açık'), findsOneWidget);
    expect(find.byType(PowerSection), findsNothing);
    await t.tap(find.text("Yönetici Modu'nu aç"));
    await settle(t);
    await password(t);
    expect(find.textContaining('sıkı mod açık'), findsNothing);
    expect(find.byType(PowerSection), findsOneWidget);
  });

  testWidgets('sıkı mod bilgisayarda parolayla açılır', (t) async {
    tall(t);
    final admin = ElevatedFakeAdmin()
      ..settings_ = const AgentSettings(
        elevationMethod: ElevationMethod.password,
        strictMode: false,
      );
    await t.pumpWidget(
      app(
        const Scaffold(body: SingleChildScrollView(child: AccessSettings())),
        admin: admin,
      ),
    );
    await settle(t);
    await t.tap(find.text('Sıkı mod'));
    await settle(t);
    await password(t);
    expect(admin.calls, contains('strict true'));
    // Başka bir pencereden ya da telefondan gelen değişiklik.
    admin.events_.add(
      const RcEvent('admin.settings.changed', {
        'elevationMethod': 'prompt',
        'strictMode': false,
      }),
    );
    await settle(t);
    expect(
      t.widget<SwitchRow>(find.widgetWithText(SwitchRow, 'Sıkı mod')).value,
      isFalse,
    );
  });
}
