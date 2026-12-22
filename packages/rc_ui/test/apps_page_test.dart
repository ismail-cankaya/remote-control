import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

AppInfo ap(String name, {AppSource source = AppSource.start}) =>
    AppInfo(id: 'id:$name', name: name, source: source);

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  final a = agent('pc-1');

  FakeAgentSession session({List<AppInfo>? apps, List<WindowInfo>? windows}) =>
      FakeAgentSession(capabilities: withApps(caps()))
        ..appList = AppList(
          apps ??
              [
                ap('Zoom'),
                ap('Izgara'),
                ap('Çizim'),
                ap('Dota 2', source: AppSource.steam),
              ],
          ready: true,
        )
        ..openWindows =
            windows ??
            [
              const WindowInfo(
                id: 'w1',
                title: 'Belge1',
                app: 'Word',
                active: true,
              ),
              const WindowInfo(
                id: 'w2',
                title: 'Müzik',
                app: 'Çalar',
                minimized: true,
              ),
            ];

  Future<ProviderContainer> open(
    WidgetTester t,
    FakeAgentSession s, {
    DeviceSection section = DeviceSection.apps,
  }) async {
    tall(t);
    await t.pumpWidget(
      app(
        DeviceHarness(a, section: section),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s]),
      ),
    );
    await settle(t);
    return ProviderScope.containerOf(t.element(find.byType(DevicePage)));
  }

  /// Ekrandaki sıra: önce satır, sonra sütun.
  List<String> order(WidgetTester t, List<String> names) {
    double at(String n) {
      final o = t.getCenter(find.text(n).first);
      return (o.dy / 30).round() * 10000 + o.dx;
    }

    return [...names]..sort((x, y) => at(x).compareTo(at(y)));
  }

  testWidgets('açık pencereler üstte, uygulamalar Türkçe sıralı', (t) async {
    await open(t, session());
    expect(order(t, ['Zoom', 'Dota 2', 'Izgara', 'Çizim', 'Müzik', 'Belge1']), [
      'Belge1',
      'Müzik',
      'Çizim',
      'Dota 2',
      'Izgara',
      'Zoom',
    ]);
    expect(find.text('Word · Önde'), findsOneWidget);
    expect(find.text('Çalar · Simge durumunda'), findsOneWidget);
    expect(find.text('Steam'), findsOneWidget);
  });

  test('Türkçe sıralama', () {
    final l = [
      'Zil',
      'ışık',
      'İnci',
      'Şal',
      'sal',
      '7-Zip',
      'Çay',
      'cam',
      'Word',
    ]..sort(compareTurkish);
    expect(l, [
      '7-Zip',
      'cam',
      'Çay',
      'ışık',
      'İnci',
      'sal',
      'Şal',
      'Word',
      'Zil',
    ]);
  });

  testWidgets('dokununca geçiş; bildirimden ekran açılır', (t) async {
    final s = session();
    s.currentCaps = Capabilities(
      states: {
        ...s.currentCaps.states,
        Cap.screenView: CapabilityState.available,
      },
      sessionActive: true,
    );
    await open(t, s);
    await t.tap(find.text('Müzik'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(s.calls, contains('activate:w2'));
    expect(find.text('Müzik öne getirildi'), findsOneWidget);
    await t.tap(find.text('Ekranı aç'));
    await settle(t);
    expect(find.byType(ScreenTab), findsOneWidget);
  });

  testWidgets('açma: art arda dokunma bir kez açar, liste yenilenir', (
    t,
  ) async {
    final s = session();
    await open(t, s);
    final before = s.windowCalls;
    await t.tap(find.text('Dota 2'));
    await t.tap(find.text('Dota 2'));
    await t.pump();
    await t.tap(find.text('Dota 2'));
    await t.pump(const Duration(milliseconds: 100));
    expect(s.calls.where((c) => c == 'launch:id:Dota 2'), hasLength(1));
    expect(find.text('Dota 2 açılıyor'), findsOneWidget);
    expect(s.windowCalls, greaterThan(before));
  });

  testWidgets('açılamazsa neden yazılır ve yeniden denenebilir', (t) async {
    final s = session()
      ..actionError = const RcRemoteException(
        'permission_denied',
        'Windows uygulamanın açılmasına izin vermedi',
      );
    await open(t, s);
    await t.tap(find.text('Zoom'));
    await settle(t);
    expect(
      find.text('Windows uygulamanın açılmasına izin vermedi'),
      findsOneWidget,
    );
    s.actionError = null;
    await t.tap(find.text('Zoom'));
    await settle(t);
    expect(s.calls.where((c) => c == 'launch:id:Zoom'), hasLength(2));
  });

  testWidgets('arama ı/i ve İ ayırmaz, pencereleri de süzer', (t) async {
    await open(t, session());
    await t.enterText(find.byType(TextField), 'İZG');
    await settle(t);
    expect(find.text('Izgara'), findsOneWidget);
    expect(find.text('Zoom'), findsNothing);
    expect(find.text('Belge1'), findsNothing);
    await t.enterText(find.byType(TextField), 'word');
    await settle(t);
    expect(find.text('Belge1'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'yok böyle');
    await settle(t);
    expect(find.text('Eşleşen uygulama ya da pencere yok'), findsOneWidget);
  });

  testWidgets('tarama sürerken yazar, bitince liste gelir', (t) async {
    final s = session();
    s.appLists.addAll(const [
      AppList([], ready: false),
      AppList([], ready: false),
    ]);
    tall(t);
    await t.pumpWidget(
      app(
        DeviceHarness(a, section: DeviceSection.apps),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s]),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('PC\'deki uygulamalar taranıyor…'), findsOneWidget);
    await t.pump(kAppScanInterval);
    await t.pump(kAppScanInterval);
    await settle(t);
    expect(find.text('PC\'deki uygulamalar taranıyor…'), findsNothing);
    expect(find.text('Zoom'), findsOneWidget);
    expect(s.calls.where((c) => c == 'apps:false'), hasLength(3));
    await t.tap(find.byTooltip('Yenile'));
    await settle(t);
    expect(s.calls.last, 'apps:true');
  });

  testWidgets('pencereler görünürken yoklanır, sayfa değişince durur', (
    t,
  ) async {
    final s = session();
    await open(t, s);
    final n = s.windowCalls;
    await t.pump(kWindowsInterval);
    await t.pump(kWindowsInterval);
    expect(s.windowCalls, n + 2);
    await openSection(t, DeviceSection.files);
    final m = s.windowCalls;
    await t.pump(kWindowsInterval * 3);
    expect(s.windowCalls, m);
  });

  testWidgets(
    'simgeler yalnız görünen satırlar için, en çok 24lük parçalarla',
    (t) async {
      final s = session(
        apps: [for (var i = 100; i < 700; i++) ap('Uygulama $i')],
        windows: [],
      )..icons = (ids) => {for (final id in ids) id: _png};
      await open(t, s);
      final asked = s.iconRequests.expand((l) => l).toList();
      expect(asked, contains('id:Uygulama 100'));
      expect(asked, isNot(contains('id:Uygulama 699')));
      expect(asked.length, lessThan(200));
      expect(asked.toSet().length, asked.length);
      expect(s.iconRequests.every((l) => l.length <= 24), isTrue);
      expect(find.byType(Image), findsWidgets);
    },
  );

  testWidgets('gelmeyen simge bir kez daha istenir, sonra vazgeçilir', (
    t,
  ) async {
    final s = session(apps: [ap('Tek')], windows: [])..icons = (_) => {};
    await open(t, s);
    expect(s.iconRequests, hasLength(2));
  });

  testWidgets('kapatma: pencere listeden düşer', (t) async {
    final s = session();
    await open(t, s);
    await t.tap(find.byTooltip('Müzik penceresini kapat'));
    await t.pump(kCloseCheckDelay);
    await settle(t);
    expect(s.calls, contains('close:w2'));
    expect(find.text('Müzik'), findsNothing);
    expect(find.textContaining('hâlâ açık'), findsNothing);
  });

  testWidgets('kapatma: pencere durursa PC\'de yanıt bekliyor olabilir', (
    t,
  ) async {
    final s = session()..closeAsks = true;
    await open(t, s);
    await t.tap(find.byTooltip('Belge1 penceresini kapat'));
    await t.pump();
    // Sonuç beklenirken düğme pasif.
    await t.tap(
      find.byTooltip('Belge1 penceresini kapat'),
      warnIfMissed: false,
    );
    await t.pump(kCloseCheckDelay);
    await t.pump(const Duration(milliseconds: 100));
    expect(s.calls.where((c) => c == 'close:w1'), hasLength(1));
    expect(
      find.text('Belge1 hâlâ açık; PC\'de yanıt bekliyor olabilir'),
      findsOneWidget,
    );
    await settle(t);
  });

  testWidgets('sabitleme cihaza özel; sabitlenenler üstte', (t) async {
    final c = await open(t, session());
    await t.tap(find.byTooltip('Zoom uygulamasını sabitle'));
    await settle(t);
    expect(c.read(appPrefsProvider).pinnedApps, {
      'pc-1': ['id:Zoom'],
    });
    expect(find.text('Sabitlenenler'), findsOneWidget);
    expect(find.text('Zoom'), findsNWidgets(2));
    await t.tap(find.byTooltip('Zoom sabitlemesini kaldır').first);
    await settle(t);
    expect(c.read(appPrefsProvider).pinnedApps['pc-1'], isEmpty);
    expect(find.text('Sabitlenenler'), findsNothing);
  });

  testWidgets('en çok 24 sabitlenir; kaldırılmış uygulama yer tutmaz', (
    t,
  ) async {
    final apps = [for (var i = 10; i < 40; i++) ap('U$i')];
    final c = await open(t, session(apps: apps, windows: []));
    final prefs = c.read(appPrefsProvider.notifier);
    await prefs.change(
      (p) => p.copyWith(
        pinnedApps: {
          'pc-1': [for (final a in apps.take(24)) a.id],
        },
      ),
    );
    await settle(t);
    await t.ensureVisible(find.byTooltip('U38 uygulamasını sabitle'));
    await t.tap(find.byTooltip('U38 uygulamasını sabitle'));
    await settle(t);
    expect(find.text('En çok 24 uygulama sabitlenebilir'), findsOneWidget);
    expect(c.read(appPrefsProvider).pinnedApps['pc-1'], hasLength(24));
    await prefs.change(
      (p) => p.copyWith(
        pinnedApps: {
          'pc-1': ['kaldırılmış', for (final a in apps.take(23)) a.id],
        },
      ),
    );
    await settle(t);
    await t.tap(find.byTooltip('U38 uygulamasını sabitle'));
    await settle(t);
    final now = c.read(appPrefsProvider).pinnedApps['pc-1']!;
    expect(now, hasLength(24));
    expect(now.last, 'id:U38');
    expect(now, isNot(contains('kaldırılmış')));
  });

  testWidgets('oturum yoksa neden yazılır; eski ajanda bölüm yok', (t) async {
    await open(
      t,
      FakeAgentSession(
        capabilities: withApps(caps(session: false), session: false),
      ),
    );
    expect(find.text('Oturum açık değil'), findsWidgets);
    expect(
      visibleSections(withApps(caps()), 'android').map((s) => s.def.id),
      isNot(contains(DeviceSection.apps)),
    );
  });

  testWidgets('Uygulamalar ile açılır; geçiş İşlemler\'i gösterir', (t) async {
    final c = await open(t, session());
    final nav = c.read(navProvider.notifier);
    final toggle = find.byType(SegmentedButton<AppsView>);
    expect(find.byType(AppsPage), findsOneWidget);
    expect(find.text('İşlem ara'), findsNothing);

    await t.tap(find.descendant(of: toggle, matching: find.text('İşlemler')));
    await settle(t);
    expect(find.text('İşlem ara'), findsOneWidget);
    expect(find.byType(AppsPage), findsNothing);

    // Bölümden çıkıp dönünce yine Uygulamalar.
    nav.openSection(DeviceSection.files);
    await settle(t);
    nav.openSection(DeviceSection.apps);
    await settle(t);
    expect(find.byType(AppsPage), findsOneWidget);
  });

  testWidgets(
    'oturum yokken Uygulamalar nedenini, İşlemler listesini gösterir',
    (t) async {
      final c = await open(
        t,
        FakeAgentSession(
          capabilities: withApps(caps(session: false), session: false),
        ),
      );
      expect(find.text('Oturum açık değil'), findsOneWidget);
      c.read(navProvider.notifier).setAppsView(AppsView.processes);
      await settle(t);
      expect(find.text('İşlem ara'), findsOneWidget);
    },
  );

  testWidgets('eski ajanda geçiş yok, yalnız İşlemler', (t) async {
    await open(t, FakeAgentSession(capabilities: caps()));
    expect(find.byType(SegmentedButton<AppsView>), findsNothing);
    expect(find.text('İşlem ara'), findsOneWidget);
  });

  testWidgets('telefon kutusu açık pencere sayısını yazar', (t) async {
    await open(t, session(), section: DeviceSection.overview);
    final box = t.widget<RcBox>(find.widgetWithText(RcBox, 'Uygulamalar'));
    expect(box.subtitle, '2 açık');
  });

  testWidgets('PC kutusu: sabitlenenler açar, pencereler geçirir', (t) async {
    tall(t);
    final s = session();
    await t.pumpWidget(
      app(
        Scaffold(
          body: DevicePage(
            deviceId: 'pc-1',
            overview: (_, caps) => PcOverview(deviceId: 'pc-1', caps: caps),
          ),
        ),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s]),
        prefs: const AppPrefs(
          pinnedApps: {
            'pc-1': ['id:yok', 'id:Zoom'],
          },
        ),
      ),
    );
    await settle(t);
    await t.tap(find.text('Zoom'));
    await t.tap(find.text('Müzik'));
    await settle(t);
    expect(s.calls, containsAll(['launch:id:Zoom', 'activate:w2']));
    expect(find.text('Dota 2'), findsNothing);
  });

  testWidgets('klavye: Tab ile satıra gelinir, Enter açar', (t) async {
    final s = session(apps: [ap('Zoom')], windows: []);
    await open(t, s);
    await t.tap(find.byType(TextField));
    for (var i = 0; i < 6 && !s.calls.contains('launch:id:Zoom'); i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      final focused = FocusManager.instance.primaryFocus!.context!;
      if (find
          .descendant(
            of: find.byWidget(focused.widget),
            matching: find.text('Zoom'),
          )
          .evaluate()
          .isNotEmpty) {
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await settle(t);
      }
    }
    expect(s.calls, contains('launch:id:Zoom'));
  });

  testWidgets('eskimiş pencere ve uygulama: güncelleme değil, neden yazılır', (
    t,
  ) async {
    final s = session()
      ..actionError = const RcRemoteException('invalid_params', 'yok');
    await open(t, s);
    await t.tap(find.text('Müzik'));
    await settle(t);
    expect(find.text('Müzik artık açık değil'), findsOneWidget);
    await t.tap(find.byTooltip('Belge1 penceresini kapat'));
    await settle(t);
    expect(find.text('Belge1 artık açık değil'), findsOneWidget);
    await t.tap(find.text('Zoom'));
    await settle(t);
    expect(find.textContaining('Zoom PC\'nin listesinde yok'), findsOneWidget);
    expect(s.calls, contains('apps:true'));
  });

  testWidgets('ilk tarama yarıda hata verirse yazılır ve yenilenebilir', (
    t,
  ) async {
    final s = session();
    s.appLists.add(const AppList([], ready: false));
    s.appsErrorAfter = 1;
    tall(t);
    await t.pumpWidget(
      app(
        DeviceHarness(a, section: DeviceSection.apps),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s]),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pump(kAppScanInterval);
    await settle(t);
    expect(find.text('PC\'deki uygulamalar taranıyor…'), findsNothing);
    final l10n = RcLocalizations.of(t.element(find.byType(AppsPage)));
    expect(
      find.text(
        describeError(
          l10n,
          const RcRemoteException('unavailable', 'yanıt yok'),
        ),
      ),
      findsOneWidget,
    );
    s.appsErrorAfter = null;
    await t.tap(find.byTooltip('Yenile'));
    await settle(t);
    expect(find.text('Zoom'), findsOneWidget);
  });

  testWidgets('simge isteği hata verirse simgesiz sayılmaz, yinelenir', (
    t,
  ) async {
    final s = session(apps: [ap('Tek')], windows: [])
      ..icons = (_) => throw const RcConnectionClosedException();
    await open(t, s);
    expect(s.iconRequests, hasLength(1));
    s.icons = (ids) => {for (final id in ids) id: _png};
    await t.pump(const Duration(seconds: 5));
    await settle(t);
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('aynı simge iki satırdayken biri gidince istek düşmez', (
    t,
  ) async {
    final s = session(apps: [], windows: [])
      ..icons = (ids) => {for (final id in ids) id: _png};
    final c = await open(t, s);
    final sub = c.listen(appIconsProvider('pc-1'), (_, _) {});
    c.read(appIconsProvider('pc-1').notifier)
      ..request('X')
      ..request('X')
      ..cancel('X');
    await settle(t);
    expect(sub.read()['X'], isNotNull);
    sub.close();
  });
}
