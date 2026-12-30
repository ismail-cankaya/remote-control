import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

void main() {
  final a = agent('pc-1');

  Future<FakeAgentSession> open(
    WidgetTester t, {
    Capabilities? capabilities,
    SystemInfo? sys,
    DeviceSection section = DeviceSection.keys,
  }) async {
    tall(t);
    final s = FakeAgentSession(
      info: androidInfo,
      capabilities: capabilities ?? androidCaps(),
      sys: sys,
    );
    await t.pumpWidget(
      app(
        DeviceHarness(a, section: section),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s]),
      ),
    );
    await settle(t);
    return s;
  }

  testWidgets('android agent shows controls section not processes', (t) async {
    await open(t);
    expect(find.text('İşlemler'), findsNothing);
    expect(find.text('Telefon'), findsOneWidget);
    for (final label in [
      'Geri',
      'Ana ekran',
      'Son uygulamalar',
      'Bildirimler',
      'Hızlı ayarlar',
      'Güç menüsü',
      'Ekranı kilitle',
    ]) {
      expect(find.widgetWithText(OutlinedButton, label), findsOneWidget);
    }
    // PC güç düğmeleri gizli.
    expect(find.text('Kapat'), findsNothing);
    expect(find.text('Yeniden başlat'), findsNothing);
    await openSection(t, DeviceSection.audio);
    // Akış kaydırıcıları ve zil kipi
    for (final s in ['Medya', 'Zil', 'Bildirim', 'Alarm', 'Arama']) {
      expect(find.text(s), findsOneWidget);
    }
    expect(find.text('Normal'), findsOneWidget);
    expect(find.text('Titreşim'), findsOneWidget);
    expect(find.text('Sessiz'), findsOneWidget);
  });

  testWidgets('global action button calls globalAction(back)', (t) async {
    final s = await open(t);
    await t.tap(find.widgetWithText(OutlinedButton, 'Geri'));
    await settle(t);
    expect(s.calls, contains('global:back'));
  });

  testWidgets('no_permission disables actions with hint', (t) async {
    // Bölüm nedeniyle pasif: ne düğmeler ne de kilit çalışır.
    await open(t, capabilities: androidCaps(accessibility: false));
    expect(find.text('Telefonda erişilebilirlik izni verilmedi'), findsWidgets);
    final back = t.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Geri'),
    );
    expect(back.onPressed, isNull);
    final lock = t.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Ekranı kilitle'),
    );
    expect(lock.onPressed, isNull);
  });

  testWidgets('genel eylem yoksa kilit ayrı düğme olarak kalır', (t) async {
    final s = await open(
      t,
      capabilities: Capabilities(
        states: {
          ...androidCaps().states,
          Cap.androidGlobalAction: CapabilityState.unsupported,
        },
        sessionActive: true,
      ),
    );
    await t.tap(find.text('Kilitle'));
    await settle(t);
    expect(s.calls, contains('lock'));
  });

  testWidgets('ringer silent rejected shows hint', (t) async {
    final s = await open(t, section: DeviceSection.audio);
    s.ringerError = const RcRemoteException('permission_denied', 'izin yok', {
      'reason': 'notification_policy',
    });
    await t.tap(find.text('Sessiz'));
    await settle(t);
    expect(s.calls, contains('ringer:silent'));
    expect(
      find.text('Telefonda Rahatsız Etmeyin erişimi verilmedi'),
      findsOneWidget,
    );
  });

  testWidgets('ringer change and stream slider call the agent', (t) async {
    final s = await open(t, section: DeviceSection.audio);
    await t.tap(find.text('Titreşim'));
    await settle(t);
    expect(s.calls, contains('ringer:vibrate'));
    final ring = find.descendant(
      of: find.ancestor(of: find.text('Zil'), matching: find.byType(Row)).first,
      matching: find.byType(Slider),
    );
    await t.drag(ring, const Offset(-400, 0));
    await settle(t);
    expect(s.calls.where((c) => c.startsWith('stream:ring:')), isNotEmpty);
  });

  testWidgets('android battery details and model', (t) async {
    await open(
      t,
      section: DeviceSection.overview,
      sys: SystemInfo(
        hostname: 'Pixel 8',
        osVersion: 'Android 15 (API 35)',
        uptime: const Duration(hours: 1),
        cpu: const CpuInfo('', 9, null),
        memory: const MemoryInfo(8000000000, 5000000000),
        disks: const [],
        network: const [],
        battery: const BatteryInfo(
          76,
          false,
          temperatureC: 31.5,
          health: 'good',
        ),
        model: 'Google Pixel 8',
      ),
    );
    await openDetails(t);
    expect(find.text('Google Pixel 8'), findsOneWidget);
    expect(find.text('%76 · 31,5 °C · İyi'), findsOneWidget);
  });
}
