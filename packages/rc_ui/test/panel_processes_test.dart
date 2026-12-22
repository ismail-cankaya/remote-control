import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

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
  ProcessInfo(
    pid: 40,
    name: 'WINWORD.EXE',
    cpuPercent: 4,
    memoryBytes: 300 * 1048576,
    sessionId: 1,
  ),
];

void main() {
  final a = agent('pc-1');

  Future<FakeAgentSession> openProcesses(
    WidgetTester t, {
    FakeAgentSession? session,
  }) async {
    tall(t);
    final s = session ?? FakeAgentSession(procs: _procs);
    await t.pumpWidget(
      app(
        DeviceHarness(a),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s]),
      ),
    );
    await settle(t);
    // Eski ajan: uygulama yeteneği yok, bölüm doğrudan İşlemler'i gösterir.
    await t.tap(find.text('Uygulamalar'));
    await settle(t);
    return s;
  }

  List<String> names(WidgetTester t) => [
    for (final w in t.widgetList<ListTile>(find.byType(ListTile)))
      if (w.title case Text(:final data?)) data,
  ];

  testWidgets('process list sorted by cpu and searchable', (t) async {
    await openProcesses(t);
    expect(names(t), [
      'Chrome.exe',
      'WINWORD.EXE',
      'explorer.exe',
      'İndirici.exe',
    ]);
    expect(find.text('PID 20 · %12,3 · 900,0 MB'), findsOneWidget);

    await t.tap(find.text('Bellek'));
    await settle(t);
    expect(names(t), [
      'İndirici.exe',
      'Chrome.exe',
      'WINWORD.EXE',
      'explorer.exe',
    ]);

    await t.enterText(find.byType(TextField), 'chrome');
    await settle(t);
    expect(names(t), ['Chrome.exe']);
    // Türkçe İ/ı ve büyük/küçük harf duyarsız.
    await t.enterText(find.byType(TextField), 'indir');
    await settle(t);
    expect(names(t), ['İndirici.exe']);
    await t.enterText(find.byType(TextField), 'wınword');
    await settle(t);
    expect(names(t), ['WINWORD.EXE']);
    await t.enterText(find.byType(TextField), 'yok');
    await settle(t);
    expect(find.text('Eşleşen işlem yok'), findsOneWidget);
  });

  testWidgets('kill asks confirmation then calls killProcess and refreshes', (
    t,
  ) async {
    final s = await openProcesses(t);
    final before = s.procCalls;
    await t.tap(
      find.byTooltip('Sonlandır').first,
    ); // Chrome.exe (en yüksek CPU)
    await settle(t);
    expect(find.text('Chrome.exe sonlandırılsın mı?'), findsOneWidget);
    await t.tap(find.text('İptal'));
    await settle(t);
    expect(s.calls, isEmpty);

    await t.tap(find.byTooltip('Sonlandır').first);
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Sonlandır'));
    await settle(t);
    expect(s.calls, ['kill:20:Chrome.exe']);
    expect(s.procCalls, greaterThan(before));
    expect(names(t), isNot(contains('Chrome.exe')));
    expect(find.text('İşlem sonlandırıldı'), findsOneWidget);
  });

  testWidgets('killing explorer warns desktop will close', (t) async {
    Future<void> askKill(String name) async {
      await t.tap(
        find.descendant(
          of: find.widgetWithText(ListTile, name),
          matching: find.byTooltip('Sonlandır'),
        ),
      );
      await settle(t);
    }

    await openProcesses(
      t,
      session: FakeAgentSession(
        procs: [
          ..._procs,
          const ProcessInfo(
            pid: 50,
            name: 'DWM.EXE',
            cpuPercent: 0,
            memoryBytes: 1,
            sessionId: 1,
          ),
        ],
      ),
    );
    const warning = 'Masaüstü ve görev çubuğu kapanır';
    await askKill('explorer.exe');
    expect(find.textContaining(warning), findsOneWidget);
    await t.tap(find.text('İptal'));
    await settle(t);

    await askKill('DWM.EXE');
    expect(find.textContaining(warning), findsOneWidget);
    await t.tap(find.text('İptal'));
    await settle(t);

    await askKill('Chrome.exe');
    expect(find.textContaining(warning), findsNothing);
    expect(find.text('Kaydedilmemiş işler kaybolabilir.'), findsOneWidget);
  });

  testWidgets('refresh button reloads list', (t) async {
    final s = await openProcesses(t);
    final before = s.procCalls;
    await t.tap(find.byTooltip('Yenile'));
    await settle(t);
    expect(s.procCalls, before + 1);
  });

  testWidgets('protected process shows permission message', (t) async {
    final s = FakeAgentSession(procs: _procs)
      ..actionError = const RcRemoteException(
        'permission_denied',
        'Bu işlem korunuyor ve sonlandırılamaz',
      );
    await openProcesses(t, session: s);
    await t.tap(find.byTooltip('Sonlandır').first);
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Sonlandır'));
    await settle(t);
    expect(find.text('Bu işlem korunuyor ve sonlandırılamaz'), findsOneWidget);
  });

  testWidgets('kill button hidden when process.kill unavailable', (t) async {
    await openProcesses(
      t,
      session: FakeAgentSession(
        procs: _procs,
        capabilities: caps(except: {Cap.processKill}),
      ),
    );
    expect(find.text('Chrome.exe'), findsOneWidget);
    expect(find.byTooltip('Sonlandır'), findsNothing);
  });

  testWidgets('process tab hidden for non-windows agent', (t) async {
    tall(t);
    final s = FakeAgentSession(
      capabilities: caps(except: {Cap.processList, Cap.processKill}),
    );
    await t.pumpWidget(
      app(
        DeviceHarness(a),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s]),
      ),
    );
    await settle(t);
    expect(find.byType(PhoneOverview), findsOneWidget);
    expect(find.text('Uygulamalar'), findsNothing);
  });

  testWidgets('client name can be changed and is used in hello', (t) async {
    final store = FakeStore();
    await t.pumpWidget(
      app(const Scaffold(body: SettingsPage(wide: false)), store: store),
    );
    await settle(t);
    final c = ProviderScope.containerOf(t.element(find.byType(SettingsPage)));
    final defaultName = c.read(clientDescriptionProvider).name;
    expect((await c.read(clientIdentityProvider)()).name, defaultName);

    await t.tap(find.text('Uygulama'));
    await settle(t);
    await t.tap(find.text('Bu kumandanın adı'));
    await settle(t);
    expect(find.widgetWithText(TextField, defaultName), findsOneWidget);

    // Boş ad kaydedilemez.
    await t.enterText(find.byType(TextField), '   ');
    await t.pump();
    expect(
      t
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Kaydet'))
          .onPressed,
      isNull,
    );

    await t.enterText(find.byType(TextField), '  Salon Tableti ');
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Kaydet'));
    await settle(t);
    expect(store.name, 'Salon Tableti');
    final id = await c.read(clientIdentityProvider)();
    expect(id.name, 'Salon Tableti');
    expect(id.clientId, 'client-1');
  });
}
