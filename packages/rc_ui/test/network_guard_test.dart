import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netguard_ui/netguard_ui.dart'
    show GuardLanguage, GuardStore, guardLanguage;
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/screens/guard_hub.dart';
import 'package:rc_ui/src/screens/network_guard.dart';
import 'package:rc_ui/src/screens/settings/pc_alert_settings.dart';

import 'a11y_pages.dart' show openGuardTab;
import 'fake_admin.dart';
import 'fakes.dart';

class GuardAdmin extends ElevatedFakeAdmin implements NetguardGateway {
  @override
  final FakeNetguard netguard = FakeNetguard()..manager = false;
}

class _Alerts implements PcAlerts {
  Set<PcAlertKind> kinds = {};
  @override
  Future<PcAlertState> get(String deviceId) async =>
      (kinds: kinds, error: null);
  @override
  Future<void> set(PairedAgent agent, Set<PcAlertKind> k) async => kinds = k;
  @override
  Future<bool> ask() async => true;
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Installer implements GuardInstaller, GuardRemover {
  GuardSetup now = const GuardSetup(wanted: '0.8.0', windows: true);
  late GuardAdmin admin;
  @override
  Future<GuardSetup?> state() async => now;
  @override
  Future<GuardSetupResult> install() async {
    now = const GuardSetup(wanted: '0.8.0', installed: '0.8.0', windows: true);
    admin.netguard.state = 'ready';
    return GuardSetupResult.done;
  }

  bool removes = true;
  @override
  Future<bool> uninstall() async {
    if (!removes) return false;
    now = const GuardSetup(wanted: '0.8.0', windows: true);
    admin.netguard.state = 'absent';
    return true;
  }
}

class _PerDevice extends FakeGateway {
  _PerDevice(this.by);
  final Map<String, FakeAgentSession> by;
  @override
  Future<AgentSession> open(PairedAgent a) async => by[a.deviceId]!;
}

/// Güvenlik ağı sayfasının uygulamayla bağı; ekranların kendi testleri network-guard'dadır.
void main() {
  final a = agent('pc-1');

  Future<FakeAgentSession> open(
    WidgetTester t, {
    FakeNetguard? guard,
    QuickApprover? approver,
    bool strict = false,
  }) async {
    tall(t);
    final s = FakeAgentSession(
      capabilities: caps(extra: {Cap.netguard, Cap.adminElevation}),
    );
    if (guard != null) s.netguard = guard;
    s.elevation.strict = strict;
    await t.pumpWidget(
      app(
        DeviceHarness(a, section: DeviceSection.networkGuard),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s]),
        approver: approver,
      ),
    );
    await settle(t);
    return s;
  }

  test('motor yoksa bölüm görünmez', () {
    Iterable<DeviceSection> ids(Set<String> c, String platform) =>
        visibleSections(caps(extra: c), platform).map((s) => s.def.id);
    expect(ids({}, 'windows'), isNot(contains(DeviceSection.networkGuard)));
    for (final p in ['windows', 'android']) {
      expect(ids({Cap.netguard}, p), contains(DeviceSection.networkGuard));
    }
  });

  testWidgets('parolayla açılır, site eklenir, sayfadan çıkınca kilitlenir', (
    t,
  ) async {
    final s = await open(t, strict: true); // kanıtını kendi sorar
    expect(find.text('Site yasakla'), findsNothing);
    await t.tap(find.text('Aç'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'parola');
    await t.pump();
    await t.tap(find.text('Aç').last);
    await settle(t);
    await t.tap(find.text('Site yasakla'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'ornek.com');
    await t.pump();
    await t.tap(find.text('Ekle'));
    await settle(t);
    expect((s.netguard.list['sites']! as List).single['site'], 'ornek.com');
    expect(find.text('Uygulandı'), findsOneWidget);
    expect(find.text('${a.displayName}: ornek.com yasaklandı'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await settle(t);
    expect(s.netguard.calls.last.$1, 'netguard.lock');
  });

  testWidgets('parmak izi ajanın beklediği metni imzalar', (t) async {
    final approver = FakeApprover()..keys.add('pc-1');
    final s = await open(
      t,
      guard: FakeNetguard()..key = true,
      approver: approver,
    );
    await t.tap(find.text('Aç'));
    await settle(t);
    expect(approver.signed, ['rc-netguard-unlock\npc-1\nn1']);
    expect(s.netguard.unlocked, isTrue);
  });

  testWidgets('hata nedeni ajanın sözüyle yazar', (t) async {
    final guard = FakeNetguard()..unlocked = true;
    await open(t, guard: guard);
    guard.fail = const RcRemoteException(
      'unavailable',
      'Güvenlik ağı bu cihazda çalışmıyor',
      {'reason': 'guard_stopped'},
    );
    await openGuardTab(t, 'Siteler');
    await t.tap(find.text('Serbest'));
    await settle(t);
    expect(
      find.textContaining('Güvenlik ağı bu cihazda çalışmıyor'),
      findsWidgets,
    );
    expect(find.text('Bekliyor'), findsOneWidget);
    guard.fail = null;
    guard.changes_.add(null);
    await t.tap(find.text('Gönder'));
    await settle(t);
    expect(guard.list['mode'], 'free');
  });

  testWidgets('bekleyen değişiklik sayfa kapanınca da durur', (t) async {
    final store = MemoryGuardStore();
    final guard = FakeNetguard()..unlocked = true;
    Future<void> show() async {
      await t.pumpWidget(
        app(
          DeviceHarness(a, section: DeviceSection.networkGuard),
          store: FakeStore([a]),
          gateway: FakeGateway(
            sessions: [
              FakeAgentSession(capabilities: caps(extra: {Cap.netguard}))
                ..netguard = guard,
            ],
          ),
          guardStore: store,
        ),
      );
      await settle(t);
    }

    tall(t);
    await show();
    guard.fail = const RcConnectionClosedException();
    await openGuardTab(t, 'Siteler');
    await t.tap(find.text('Serbest'));
    await settle(t);
    await t.pumpWidget(const SizedBox());
    await settle(t);
    expect(store.values.keys.single, contains('pc-1'));
    guard.fail = null;
    await show();
    await settle(t);
    expect(guard.list['mode'], 'free');
    expect(store.values, isEmpty);
  });

  testWidgets('değişiklik ortak kuralı olan telefona da gider', (t) async {
    tall(t);
    final b = PairedAgent.fromJson({
      ...agent('tel-9', name: 'Çocuğun telefonu').toJson(),
      'platform': 'android',
    });
    final here = FakeNetguard()..unlocked = true;
    final there = FakeNetguard()..unlocked = true;
    final alerts = _Alerts();
    await t.pumpWidget(
      app(
        DeviceHarness(a, section: DeviceSection.networkGuard),
        store: FakeStore([a, b]),
        gateway: FakeGateway(
          sessions: [
            for (final g in [here, there])
              FakeAgentSession(capabilities: caps(extra: {Cap.netguard}))
                ..netguard = g,
          ],
        ),
        pcAlerts: alerts,
      ),
    );
    await settle(t);
    await openGuardTab(t, 'Koruma ve yönetim');
    await t.ensureVisible(find.text('Aynı kuralları alacak cihaz ekle'));
    await t.tap(find.text('Aynı kuralları alacak cihaz ekle'));
    await settle(t);
    await t.tap(find.text('Çocuğun telefonu').last);
    await settle(t);
    await openGuardTab(t, 'Siteler');
    await t.ensureVisible(find.text('Serbest'));
    await t.tap(find.text('Serbest'));
    await settle(t);
    expect(here.list['mode'], 'free');
    expect(there.list['mode'], 'free');
  });

  group('cihaz çubuğu (6.5.3)', () {
    final b = agent('pc-2', name: 'Oda');

    Future<void> two(
      WidgetTester t,
      AgentGateway g, {
      GuardStore? store,
    }) async {
      tall(t);
      await t.pumpWidget(
        app(
          DeviceHarness(a, section: DeviceSection.networkGuard),
          store: FakeStore([a, b]),
          gateway: g,
          guardStore: store,
        ),
      );
      await settle(t);
    }

    FakeAgentSession session({bool guard = true, bool manager = true}) =>
        FakeAgentSession(capabilities: caps(extra: {if (guard) Cap.netguard}))
          ..netguard = (FakeNetguard()..manager = manager);

    Future<void> choose(WidgetTester t) async {
      await t.tap(find.text('Yönettiğin cihaz'));
      await settle(t);
      expect(find.text('Hangi cihazı yöneteceksin?'), findsOne);
    }

    testWidgets('yetkiyi yazar; başka cihaza geçer', (t) async {
      await two(
        t,
        _PerDevice({'pc-1': session(), 'pc-2': session(manager: false)}),
      );
      expect(find.textContaining('Kuralları sen yönetiyorsun'), findsOne);
      final nav = ProviderScope.containerOf(
        t.element(find.byType(DeviceHarness)),
      );
      await choose(t);
      expect(find.text('Kuralları bu cihaz yönetiyor'), findsOne);
      await t.tap(find.text('Kuralları başka bir cihaz yönetiyor'));
      await settle(t);
      final now = nav.read(navProvider);
      expect((now.deviceId, now.section), ('pc-2', DeviceSection.networkGuard));
    });

    testWidgets('yönetici değilse yetkisi olmadığını yazar', (t) async {
      await two(
        t,
        _PerDevice({'pc-1': session(manager: false), 'pc-2': session()}),
      );
      expect(find.textContaining('Yetkin yok'), findsOne);
    });

    testWidgets('motoru olmayan cihaz seçilemez', (t) async {
      await two(
        t,
        _PerDevice({'pc-1': session(), 'pc-2': session(guard: false)}),
      );
      await choose(t);
      await t.tap(find.text('Kurulu değil'));
      await settle(t);
      expect(find.text('Hangi cihazı yöneteceksin?'), findsOne);
    });

    testWidgets('kapalı cihazda bekleyenler görünür, vazgeçilir', (t) async {
      final store = MemoryGuardStore();
      final s = session()..netguard.unlocked = true;
      await two(t, _PerDevice({'pc-1': s}), store: store);
      s.netguard.fail = const RcConnectionClosedException();
      await openGuardTab(t, 'Siteler');
      await t.tap(find.text('Serbest'));
      await settle(t);
      await t.pumpWidget(const SizedBox());
      await settle(t);
      expect(store.values, isNotEmpty);

      await two(
        t,
        FakeGateway(openError: const RcConnectionClosedException()),
        store: store,
      );
      expect(find.text('Yeniden bağlan'), findsOne);
      expect(find.text('Yönettiğin cihaz'), findsOne);
      expect(find.text('Gönderilmeyi bekleyen'), findsOne);
      expect(find.text('Serbest'), findsOne);
      await t.tap(find.text('Vazgeç'));
      await settle(t);
      expect(find.text('Gönderilmeyi bekleyen'), findsNothing);
      expect(store.values, isEmpty);
    });
  });

  testWidgets('telefonun Güvenlik ağı uyarısı açılır ve ayarlardan kapanır', (
    t,
  ) async {
    tall(t);
    final phone = PairedAgent.fromJson({
      ...agent('tel-9').toJson(),
      'platform': 'android',
    });
    final alerts = _Alerts();
    await t.pumpWidget(
      app(
        DeviceHarness(phone, section: DeviceSection.networkGuard),
        store: FakeStore([phone]),
        gateway: FakeGateway(
          sessions: [
            FakeAgentSession(capabilities: caps(extra: {Cap.netguard})),
          ],
        ),
        pcAlerts: alerts,
      ),
    );
    await settle(t);
    await t.tap(find.text('Bildirimleri aç'));
    await settle(t);
    expect(alerts.kinds, {PcAlertKind.guard});
    await t.pumpWidget(
      app(
        Scaffold(body: PcAlertSettings(phone)),
        store: FakeStore([phone]),
        pcAlerts: alerts,
      ),
    );
    await settle(t);
    expect(find.byType(Switch), findsOneWidget);
    await t.tap(find.byType(Switch));
    await settle(t);
    expect(alerts.kinds, isEmpty);
    expect(find.byType(Switch), findsNothing);
  });

  testWidgets('bilgisayarın başında yönetici ayarlardan seçilir', (t) async {
    tall(t);
    final admin = GuardAdmin();
    await t.pumpWidget(
      app(
        const Scaffold(body: SingleChildScrollView(child: AccessSettings())),
        admin: admin,
      ),
    );
    await settle(t);
    await t.tap(find.text('Güvenlik ağı'));
    await settle(t);
    expect(find.text('Güvenlik ağı kurulu'), findsOneWidget);
    expect(find.text('Yasaklı siteler'), findsNothing);
  });

  testWidgets('motor kurulu değilse ayarlarda satır yok', (t) async {
    tall(t);
    await t.pumpWidget(
      app(
        const Scaffold(body: SingleChildScrollView(child: AccessSettings())),
        admin: GuardAdmin()..netguard.state = 'absent',
      ),
    );
    await settle(t);
    expect(find.text('Güvenlik ağı'), findsNothing);
  });

  testWidgets('motor ayarlardan kurulur', (t) async {
    tall(t);
    final admin = GuardAdmin()..netguard.state = 'absent';
    await t.pumpWidget(
      app(
        const Scaffold(body: SingleChildScrollView(child: AccessSettings())),
        admin: admin,
        guardInstaller: _Installer()..admin = admin,
      ),
    );
    await settle(t);
    expect(find.textContaining('Kurulu değil'), findsOneWidget);
    await t.tap(find.text('Güvenlik ağı'));
    await settle(t);
    await t.tap(find.text('Kur'));
    await settle(t);
    await t.tap(find.text('Kur').last);
    await settle(t);
    expect(find.text('Güvenlik ağı kurulu'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await settle(t);
    expect(find.textContaining('Kurulu değil'), findsNothing);
    expect(find.textContaining('Kuralları hangi cihazın'), findsOneWidget);
  });

  testWidgets('eklenti bu cihazdan kaldırılır', (t) async {
    tall(t);
    final admin = GuardAdmin();
    final installer = _Installer()
      ..admin = admin
      ..now = const GuardSetup(wanted: '0.8.0', installed: '0.8.0')
      ..removes = false;
    await t.pumpWidget(
      app(
        const Scaffold(body: NetworkGuardSection(deviceId: null)),
        admin: admin,
        guardInstaller: installer,
      ),
    );
    await settle(t);
    Future<void> remove() async {
      await t.tap(find.text('Kaldır'));
      await settle(t);
      await t.tap(find.text('Kaldır').last);
      await settle(t);
    }

    await remove();
    expect(find.text('Güvenlik ağı kaldırılamadı'), findsOneWidget);
    installer.removes = true;
    await remove();
    expect(find.text('Güvenlik ağını bu cihazdan kaldır'), findsNothing);
  });

  testWidgets('sayfa uygulamanın dilinde', (t) async {
    addTearDown(() => guardLanguage = GuardLanguage.tr);
    tall(t);
    await t.pumpWidget(
      app(
        DeviceHarness(a, section: DeviceSection.networkGuard),
        store: FakeStore([a]),
        gateway: FakeGateway(
          sessions: [
            FakeAgentSession(capabilities: caps(extra: {Cap.netguard})),
          ],
        ),
        prefs: const AppPrefs(language: AppLanguage.en),
      ),
    );
    await settle(t);
    expect(find.text('Approval is needed to see the rules'), findsOneWidget);
  });

  test('kısa durum', () {
    Map<String, Object?> ready(Map<String, Object?> m) => {
      'state': 'ready',
      'status': m,
    };
    const ok = {'active': true};
    for (final (s, want) in [
      ({'state': 'absent'}, GuardGlance.absent),
      ({'state': 'stopped'}, GuardGlance.stopped),
      ({'state': 'yeni'}, GuardGlance.stopped),
      ({'state': 'update'}, GuardGlance.update),
      (ready({'hasManager': false, 'health': ok}), GuardGlance.noManager),
      (ready({'hasManager': true, 'health': ok}), GuardGlance.other),
      (
        ready({'hasManager': true, 'health': ok, 'role': 'backup'}),
        GuardGlance.managed,
      ),
      (
        ready({
          'hasManager': true,
          'health': {'active': false},
        }),
        GuardGlance.problem,
      ),
    ]) {
      expect(guardGlance(s), want, reason: '$s');
    }
  });

  testWidgets('Cihazlar sayfasından hepsi tek yerde; dokununca cihaz açılır', (
    t,
  ) async {
    tall(t);
    await t.pumpWidget(
      app(
        const PhoneShell(thisDevice: SizedBox(), settings: SizedBox()),
        store: FakeStore([a, agent('pc-2', name: 'Oda')]),
        gateway: _PerDevice({
          'pc-1': FakeAgentSession(capabilities: caps(extra: {Cap.netguard})),
          'pc-2': FakeAgentSession(capabilities: caps()),
        }),
      ),
    );
    await settle(t);
    await t.tap(find.text('Güvenlik ağı'));
    await settle(t);
    expect(find.text('Kuralları bu cihaz yönetiyor'), findsOneWidget);
    expect(find.text('Kurulu değil'), findsOneWidget);
    await t.tap(find.text('Kurulu değil'));
    await settle(t);
    expect(find.textContaining('Uzaktan kurulamaz'), findsOneWidget);
    await t.tap(find.text('Kuralları bu cihaz yönetiyor'));
    await settle(t);
    expect(find.byType(NetworkGuardSection), findsOneWidget);
  });
}
