import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/screens/panel/android_controls_section.dart';
import 'package:rc_ui/src/screens/panel/files_tab.dart';

import 'device_page_test.dart' show withScreen;
import 'fakes.dart';

const _procs = [
  ProcessInfo(
    pid: 10,
    name: 'explorer.exe',
    cpuPercent: 1.5,
    memoryBytes: 150 * 1048576,
    sessionId: 1,
  ),
  ProcessInfo(
    pid: 20,
    name: 'Chrome.exe',
    cpuPercent: 12.25,
    memoryBytes: 900 * 1048576,
    sessionId: 1,
  ),
  ProcessInfo(
    pid: 30,
    name: 'İndirici.exe',
    cpuPercent: 0,
    memoryBytes: 2000 * 1048576,
    sessionId: 1,
  ),
];

void main() {
  Future<FakeAgentSession> open(
    WidgetTester t, {
    FakeAgentSession? session,
    double width = 1280,
  }) async {
    t.view.physicalSize = Size(width, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final s =
        session ??
        FakeAgentSession(capabilities: withScreen(caps()), procs: _procs);
    await t.pumpWidget(
      app(
        const PcShell(thisDevice: SizedBox(), settings: SizedBox()),
        store: FakeStore([agent('a')]),
        gateway: FakeGateway(sessions: [s]),
      ),
    );
    await settle(t);
    ProviderScope.containerOf(t.element(find.byType(PcShell)))
        .read(navProvider.notifier)
        .openDevice('a');
    await settle(t);
    return s;
  }

  final page = find.byType(PcOverview);
  Finder p(String s) => find.descendant(of: page, matching: find.text(s));

  testWidgets('ses kaydırma setVolume çağırır', (t) async {
    final s = await open(t);
    await t.drag(
      find.descendant(of: page, matching: find.byType(Slider)),
      const Offset(60, 0),
    );
    await settle(t);
    expect(s.calls.where((c) => c.startsWith('setVolume')), isNotEmpty);
  });

  testWidgets('güç düğmeleri onay ister; Kilitle istemez', (t) async {
    final s = await open(t);
    await t.tap(p('Uyku'));
    await settle(t);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(s.calls, isNot(contains('sleep')));
    await t.tap(find.widgetWithText(FilledButton, 'Uyku').last);
    await settle(t);
    expect(s.calls, contains('sleep'));
    await t.tap(p('Kapat'));
    await settle(t);
    expect(find.byType(AlertDialog), findsOneWidget);
    await t.tap(find.text('İptal'));
    await settle(t);
    expect(s.calls.where((c) => c.startsWith('shutdown')), isEmpty);
    await t.tap(p('Kilitle'));
    await settle(t);
    expect(s.calls, contains('lock'));
  });

  testWidgets('işlem kutudan onayla sonlandırılır; Tümü tabloyu açar', (
    t,
  ) async {
    final s = await open(t);
    await t.tap(find.byTooltip('Chrome.exe: Sonlandır'));
    await settle(t);
    expect(find.text('Chrome.exe sonlandırılsın mı?'), findsOneWidget);
    expect(s.calls.where((c) => c.startsWith('kill')), isEmpty);
    await t.tap(find.widgetWithText(FilledButton, 'Sonlandır'));
    await settle(t);
    expect(s.calls.where((c) => c.startsWith('kill')), hasLength(1));
    await t.tap(
      find.descendant(
        of: find.widgetWithText(RcBox, 'İşlemler'),
        matching: find.text('Tümü'),
      ),
    );
    await settle(t);
    expect(find.byType(ProcessTable), findsOneWidget);
  });

  testWidgets('klasör kısayolu Dosyalar\'ı o klasörden açar', (t) async {
    await open(t);
    await t.tap(p('Yerel Disk (C:)'));
    await settle(t);
    expect(find.byType(FilesTab), findsOneWidget);
    expect(find.text('Users'), findsOneWidget);
  });

  testWidgets('bekleyen kapatma bandı görünür', (t) async {
    await open(
      t,
      session: FakeAgentSession(
        pending: PowerPending(
          PowerAction.shutdown,
          DateTime.now().toUtc().add(const Duration(minutes: 5)),
        ),
      ),
    );
    expect(find.textContaining('saatinde kapanacak'), findsOneWidget);
  });

  testWidgets('dar ve geniş pencerede taşma yok', (t) async {
    for (final w in [480.0, 800.0, 1000.0, 1600.0]) {
      await open(t, width: w);
      expect(t.takeException(), isNull, reason: '$w');
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('Android: güç ve işlem kutusu yok, ses akışları bir kez', (
    t,
  ) async {
    await open(
      t,
      session: FakeAgentSession(info: androidInfo, capabilities: androidCaps()),
    );
    expect(find.byType(AndroidKeysSection), findsOneWidget);
    expect(find.byType(AndroidAudioSection), findsOneWidget);
    expect(p('İşlemler'), findsNothing);
    expect(p('Yeniden başlat'), findsNothing);
    expect(t.takeException(), isNull);
  });

  group('İşlemler tablosu', () {
    Future<FakeAgentSession> table(WidgetTester t) async {
      final s = await open(t);
      ProviderScope.containerOf(t.element(find.byType(PcShell)))
          .read(navProvider.notifier)
          .openSection(DeviceSection.apps, appsView: AppsView.processes);
      await settle(t);
      return s;
    }

    List<String> names(WidgetTester t) {
      final found = [
        for (final x in _procs)
          if (find.text(x.name).evaluate().isNotEmpty) x.name,
      ];
      return found..sort(
        (a, b) => t
            .getTopLeft(find.text(a))
            .dy
            .compareTo(t.getTopLeft(find.text(b)).dy),
      );
    }

    testWidgets('başlığa tıklayınca sıralar; satır 32', (t) async {
      await table(t);
      expect(names(t), ['Chrome.exe', 'explorer.exe', 'İndirici.exe']);
      await t.tap(find.byTooltip('Bellek sütununa göre sırala'));
      await settle(t);
      expect(names(t), ['İndirici.exe', 'Chrome.exe', 'explorer.exe']);
      await t.tap(find.byTooltip('Ad sütununa göre sırala'));
      await settle(t);
      expect(names(t), ['Chrome.exe', 'explorer.exe', 'İndirici.exe']);
      expect(
        t.getTopLeft(find.text('explorer.exe')).dy -
            t.getTopLeft(find.text('Chrome.exe')).dy,
        32,
      );
      expect(find.text('%12,3'), findsOneWidget);
    });

    testWidgets('arama ve onaylı sonlandırma', (t) async {
      final s = await table(t);
      await t.enterText(find.byType(TextField), 'indir');
      await settle(t);
      expect(names(t), ['İndirici.exe']);
      await t.tap(find.byTooltip('İndirici.exe: Sonlandır'));
      await settle(t);
      await t.tap(find.widgetWithText(FilledButton, 'Sonlandır'));
      await settle(t);
      expect(s.calls.where((c) => c.startsWith('kill')), hasLength(1));
    });
  });
}
