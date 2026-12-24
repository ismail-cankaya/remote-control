import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fake_admin.dart';
import 'fakes.dart';

class GuardAdmin extends ElevatedFakeAdmin implements NetguardGateway {
  @override
  final FakeNetguard netguard = FakeNetguard()..manager = false;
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
    expect(find.text('Yasaklı siteler'), findsNothing);
    await t.tap(find.text('Aç'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'parola');
    await t.pump();
    await t.tap(find.text('Aç').last);
    await settle(t);
    await t.tap(find.text('Site ekle'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'ornek.com');
    await t.pump();
    await t.tap(find.text('Ekle'));
    await settle(t);
    expect((s.netguard.list['sites']! as List).single['site'], 'ornek.com');
    expect(find.text('Uygulandı'), findsOneWidget);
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
    await t.tap(find.text('Serbest'));
    await settle(t);
    expect(find.text('Güvenlik ağı bu cihazda çalışmıyor'), findsOneWidget);
    expect(find.text('Bekliyor'), findsOneWidget);
    guard.fail = null;
    guard.changes_.add(null);
    await t.tap(find.text('Gönder'));
    await settle(t);
    expect(guard.list['mode'], 'free');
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
}
