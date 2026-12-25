import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart' hide app;

class _Updater implements AppUpdater {
  UpdateInfo? next = const UpdateInfo(
    current: '6.0.0',
    latest: '6.1.0',
    notes: {'tr': 'Klasör eşitleme', 'en': 'Folder sync'},
  );
  UpdateInfo? last = const UpdateInfo(current: '6.0.0');
  var checks = 0, installs = 0;
  Completer<UpdateResult>? pending;

  @override
  Future<UpdateInfo?> check() async {
    checks++;
    return next;
  }

  @override
  Future<UpdateInfo?> state() async => last;
  @override
  Future<UpdateResult> install() {
    installs++;
    return (pending = Completer()).future;
  }
}

void main() {
  late _Updater u;
  setUp(() => u = _Updater());

  Future<void> open(
    WidgetTester t,
    Widget home, {
    AppPrefs prefs = const AppPrefs(),
  }) async {
    tall(t);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          pairedAgentStoreProvider.overrideWithValue(FakeStore()),
          agentDiscoveryProvider.overrideWithValue(FakeDiscovery()),
          appUpdaterProvider.overrideWithValue(u),
          initialAppPrefsProvider.overrideWithValue(prefs),
          appPrefsStoreProvider.overrideWithValue(FakePrefsStore()),
          clientDescriptionProvider.overrideWithValue(
            const ClientDescription(
              name: 'x',
              platform: 'android',
              appVersion: '1',
            ),
          ),
        ],
        child: RcApp(home: Scaffold(body: home)),
      ),
    );
    await settle(t);
    addTearDown(() => t.pumpWidget(const SizedBox()));
  }

  testWidgets('yeni sürüm haber verilir, tek dokunuşla kurulur', (t) async {
    await open(t, const DevicesScreen());
    expect(find.text('Yeni sürüm hazır: 6.1.0'), findsOneWidget);
    expect(find.text('Klasör eşitleme'), findsOneWidget);
    await t.tap(find.text('Kur'));
    await t.pump();
    expect((u.installs, find.text('Hazırlanıyor…').evaluate().length), (1, 1));
    u.last = const UpdateInfo(current: '6.0.0', running: true, percent: 40);
    await t.pump(kUpdatePoll);
    await t.pump();
    expect(find.text('İndiriliyor: %40'), findsOneWidget);
    u.pending!.complete(UpdateResult.untrusted);
    await t.pump();
    await t.pump();
    expect(
      find.textContaining('güvenlik denetiminden geçmedi'),
      findsOneWidget,
    );
    expect(find.text('Yeniden dene'), findsOneWidget);
    await t.tap(find.text('Yeniden dene'));
    await t.pump();
    u.pending!.complete(UpdateResult.started);
    await t.pump();
    await t.pump();
    expect(find.textContaining('Kurulum başladı'), findsOneWidget);
    expect(find.text('Kur'), findsNothing);
  });

  testWidgets('Sonra denince listede kalmaz, Hakkında\'da durur', (t) async {
    await open(t, const DevicesScreen());
    await t.tap(find.text('Sonra'));
    await settle(t);
    expect(find.text('Yeni sürüm hazır: 6.1.0'), findsNothing);
  });

  testWidgets('güncelken ve yayın yokken kart yok', (t) async {
    u.next = const UpdateInfo(current: '6.0.0', reason: UpdateResult.missing);
    await open(t, const Column(children: [UpdateNotice(), UpdateSettings()]));
    expect(find.text('Kur'), findsNothing);
    expect(find.text('Henüz yayımlanmış bir sürüm yok.'), findsOneWidget);
    u.next = const UpdateInfo(current: '6.0.0');
    await t.tap(find.text('Şimdi denetle').last);
    await settle(t);
    expect(find.text('Uygulama güncel.'), findsOneWidget);
  });

  testWidgets('ayar kapalıyken kendiliğinden sorulmaz', (t) async {
    await open(
      t,
      const UpdateSettings(),
      prefs: const AppPrefs(updateCheck: false),
    );
    expect(u.checks, 0);
    await t.tap(find.text('Şimdi denetle').last);
    await settle(t);
    expect(u.checks, 1);
    expect(find.text('Kur'), findsOneWidget);
  });

  testWidgets('günde bir kez sorulur', (t) async {
    await open(t, const UpdateSettings());
    expect(u.checks, 1);
    await t.pump(kUpdateInterval);
    await settle(t);
    expect(u.checks, 2);
  });

  testWidgets('anahtarsız kopya ve yarım kalan geçiş açıklanır', (t) async {
    u.next = const UpdateInfo(
      current: '6.0.0',
      reason: UpdateResult.unsupported,
    );
    await open(t, const UpdateSettings());
    expect(find.textContaining('sürüm anahtarıyla derlenmediği'), findsOne);
    expect(find.byType(Switch), findsNothing);

    u = _Updater()
      ..last = const UpdateInfo(current: '6.0.0', failedTarget: '6.1.0');
    await t.pumpWidget(const SizedBox());
    await open(t, const UpdateNotice());
    expect(find.textContaining('geçiş tamamlanamadı'), findsOneWidget);
  });
}
