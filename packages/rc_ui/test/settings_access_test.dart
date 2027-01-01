import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fake_admin.dart';
import 'fakes.dart' hide app;

/// Ayarlar → Bu PC'ye erişim.
void main() {
  Future<ProviderContainer> open(
    WidgetTester t,
    Future<AdminGateway> Function() connect, {
    SettingsSection section = SettingsSection.access,
  }) async {
    tall(t);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          adminGatewayProvider.overrideWith((ref) => connect()),
          pairedAgentStoreProvider.overrideWithValue(FakeStore()),
          agentDiscoveryProvider.overrideWithValue(FakeDiscovery()),
          localAddressesProvider.overrideWith((ref) async => ['10.0.0.2']),
        ],
        child: const RcApp(home: Scaffold(body: SettingsPage(wide: true))),
      ),
    );
    await settle(t);
    final c = ProviderScope.containerOf(t.element(find.byType(SettingsPage)));
    c.read(navProvider.notifier).openSettings(section);
    await settle(t);
    return c;
  }

  bool sw(WidgetTester t, String title) => t
      .widget<SwitchRow>(
        find.ancestor(of: find.text(title), matching: find.byType(SwitchRow)),
      )
      .value;
  ElevationMethod? method(WidgetTester t) => t
      .widget<RadioGroup<ElevationMethod>>(
        find.byType(RadioGroup<ElevationMethod>),
      )
      .groupValue;
  const hidden = 'Yönetici bağlantısında göstergeyi gizleme';
  const sas = 'Uzaktan Ctrl+Alt+Del';
  const clipboard = 'Pano paylaşımı';

  testWidgets('otomasyon eklenir, kapatılır, silinir', (t) async {
    final a = FakeAdmin()..automations_ = const Automations();
    await open(t, () async => a);
    await t.ensureVisible(find.text('Ekle'));
    await settle(t);
    await t.tap(find.text('Ekle'));
    await settle(t);
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Ekle'),
      ),
    );
    await settle(t);
    expect(a.automations_!.rules.single.toJson(), {
      'id': 'r1',
      'enabled': true,
      'trigger': {'kind': 'left', 'clientId': 'c1', 'minutes': 5},
      'action': 'lock',
    });
    const title = 'Çağrı Telefonu 5 dakikadır ağda yoksa';
    expect(find.text(title), findsOneWidget);
    expect(find.textContaining('henüz görülmedi'), findsOneWidget);
    final row = find.ancestor(
      of: find.text(title),
      matching: find.byType(SettingRow),
    );
    await t.ensureVisible(row);
    await settle(t);
    await t.tap(find.descendant(of: row, matching: find.byType(Switch)));
    await settle(t);
    expect(a.automations_!.rules.single.enabled, isFalse);
    await t.tap(find.byTooltip('Kuralı sil'));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Kuralı sil'));
    await settle(t);
    expect(a.automations_!.rules, isEmpty);
  });

  testWidgets('geri gelince: eylemler tetiğe uyar; eski serviste bölüm yok', (
    t,
  ) async {
    final a = FakeAdmin()..automations_ = const Automations();
    await open(t, () async => a);
    await t.ensureVisible(find.text('Ekle'));
    await settle(t);
    await t.tap(find.text('Ekle'));
    await settle(t);
    await t.tap(find.text('Cihaz ağdan çıkınca'));
    await settle(t);
    await t.tap(find.text('Cihaz ağa geri gelince').last);
    await settle(t);
    expect(find.text('Sesi aç'), findsOneWidget);
    expect(find.text('Ne kadar süre yoksa'), findsNothing);
    await t.tap(find.widgetWithText(FilledButton, 'Ekle').last);
    await settle(t);
    expect(a.automations_!.rules.single.action, AutomationAction.unmute);
    await t.pumpWidget(const SizedBox());
    await open(t, () async => FakeAdmin());
    expect(find.text('Otomasyonlar'), findsNothing);
  });

  Future<void> addRule(WidgetTester t, String when) async {
    await t.ensureVisible(find.text('Ekle'));
    await settle(t);
    await t.tap(find.text('Ekle'));
    await settle(t);
    if (find.text(when).evaluate().isEmpty) {
      await t.tap(find.text('Cihaz ağdan çıkınca'));
      await settle(t);
      await t.tap(find.text(when).last);
      await settle(t);
    }
  }

  testWidgets('saat ve pil kuralı; bekleyen kapatma iptal edilir', (t) async {
    final a = FakeAdmin()
      ..automations_ = Automations(
        battery: true,
        shutdownAt: DateTime.now().add(const Duration(minutes: 2)),
      );
    await open(t, () async => a);
    final cancel = find.descendant(
      of: find.ancestor(
        of: find.textContaining('saatinde kapanacak'),
        matching: find.byType(ActionRow),
      ),
      matching: find.text('İptal et'),
    );
    await t.ensureVisible(cancel);
    await settle(t);
    await t.tap(cancel);
    await settle(t);
    expect(a.calls, contains('cancelShutdown'));
    a.automations_ = const Automations(battery: true);
    await t.pumpWidget(const SizedBox());
    await open(t, () async => a);

    await addRule(t, 'Belli bir saatte');
    await t.tap(find.byType(FilterChip).at(5));
    await t.tap(find.byType(FilterChip).at(6));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Ekle').last);
    await settle(t);
    expect(a.automations_!.rules.single.toJson()['trigger'], {
      'kind': 'time',
      'time': '23:30',
      'days': [1, 2, 3, 4, 5],
    });
    expect(find.text('Hafta içi, saat 23:30'), findsOneWidget);
    expect(find.textContaining('henüz görülmedi'), findsNothing);

    await addRule(t, 'Bilgisayarın pili azalınca');
    await t.tap(find.widgetWithText(FilledButton, 'Ekle').last);
    await settle(t);
    expect(a.automations_!.rules.last.toJson()['trigger'], {
      'kind': 'battery',
      'percent': 20,
    });
  });

  testWidgets('cihaz yokken yalnız saat; gün seçilmezse eklenmez', (t) async {
    final a = FakeAdmin()
      ..clients = []
      ..automations_ = const Automations();
    await open(t, () async => a);
    await addRule(t, 'Belli bir saatte');
    expect(find.text('Cihaz'), findsNothing);
    for (var i = 0; i < 7; i++) {
      await t.tap(find.byType(FilterChip).at(i));
    }
    await settle(t);
    expect(
      t
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Ekle').last)
          .onPressed,
      isNull,
    );
  });

  testWidgets('kural geçmişi; büyük yazıda taşmaz', (t) async {
    final a = FakeAdmin()
      ..automations_ = const Automations()
      ..history = [
        AutomationEntry(
          DateTime(2026, 12, 23, 10, 5),
          const AutomationRule(
            trigger: AutomationTrigger.left,
            action: AutomationAction.lock,
            clientId: 'c1',
            minutes: 5,
          ),
          error: 'no_session',
        ),
      ];
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await open(t, () async => a);
    await t.ensureVisible(find.text('Kural geçmişi'));
    await settle(t);
    await t.tap(find.text('Kural geçmişi'));
    await settle(t);
    expect(find.text('Bilgisayarı kilitle'), findsOneWidget);
    expect(find.textContaining('23 Ara 10:05'), findsOneWidget);
    expect(find.textContaining('oturumu açık değildi'), findsOneWidget);
    await t.tap(find.widgetWithText(TextButton, 'Tamam').last);
    await settle(t);
    await addRule(t, 'Belli bir saatte');
    expect(find.byType(FilterChip), findsNWidgets(7));
  });

  testWidgets('hizmete ulaşılamıyorsa hata ve Yeniden dene', (t) async {
    var attempts = 0;
    await open(t, () async {
      if (++attempts == 1) {
        throw const RcUnreachableException('127.0.0.1', 47801);
      }
      return FakeAdmin();
    });
    expect(
      find.textContaining('Arka plan servisine bağlanılamadı'),
      findsOneWidget,
    );
    expect(find.text('Eşleştir'), findsNothing);
    await t.tap(find.text('Yeniden dene'));
    await settle(t);
    expect(attempts, 2);
    expect(find.text('Çağrı Telefonu'), findsOneWidget);
  });

  testWidgets('kumanda iptali onay ister', (t) async {
    final fake = FakeAdmin();
    await open(t, () async => fake);
    await t.tap(find.text('İptal et'));
    await settle(t);
    expect(fake.calls, isNot(contains('revoke c1')));
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('İptal et'),
      ),
    );
    await settle(t);
    expect(fake.calls, contains('revoke c1'));
    expect(find.text('Çağrı Telefonu'), findsNothing);
    expect(find.text('Eşleşmiş kumanda yok'), findsOneWidget);
  });

  testWidgets('Eşleştir, Bu cihaz sayfasını açar ve oturumu başlatır', (
    t,
  ) async {
    final fake = FakeAdmin();
    final c = await open(t, () async => fake);
    await t.tap(find.text('Eşleştir'));
    await settle(t);
    expect(c.read(navProvider).settings, SettingsSection.thisDevice);
    expect(fake.calls, contains('start'));
    expect(c.read(pairingOfferProvider)?.code, '042684');
    // Açık oturum varken yeniden basınca kod değişmez.
    c.read(navProvider.notifier).openSettings(SettingsSection.access);
    await settle(t);
    await t.tap(find.text('Eşleştir'));
    await settle(t);
    expect(fake.calls.where((x) => x == 'start'), hasLength(1));
  });

  testWidgets('onay yöntemi ve izinler kaydedilir', (t) async {
    final fake = FakeAdmin();
    await open(t, () async => fake);
    expect(method(t), ElevationMethod.password);
    await t.tap(find.text("PC'de onay"));
    await settle(t);
    expect(fake.calls, contains('elevation prompt'));
    expect(method(t), ElevationMethod.prompt);
    expect(sw(t, hidden), isFalse);
    await t.tap(find.text(hidden));
    await settle(t);
    expect(fake.calls, contains('hidden true'));
    expect(sw(t, hidden), isTrue);
    expect(sw(t, sas), isFalse);
    await t.tap(find.text(sas));
    await settle(t);
    expect(fake.calls, contains('sas true'));
    expect(sw(t, sas), isTrue);
    expect(method(t), ElevationMethod.prompt);
  });

  testWidgets('pano paylaşımı kaydedilir; eski ajanda satır yok', (t) async {
    final fake = FakeAdmin();
    await open(t, () async => fake);
    expect(find.text(clipboard), findsNothing);
    expect(find.text(sas), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    fake.settings_ = const AgentSettings(
      elevationMethod: ElevationMethod.password,
      allowClipboard: true,
    );
    await open(t, () async => fake);
    expect(sw(t, clipboard), isTrue);
    await t.tap(find.text(clipboard));
    await settle(t);
    expect(fake.calls, contains('clipboard false'));
    expect(sw(t, clipboard), isFalse);
    fake.setError = const RcRemoteException('internal', 'disk dolu');
    await t.tap(find.text(clipboard));
    await settle(t);
    expect(find.textContaining('Ayar kaydedilemedi'), findsOneWidget);
    expect(sw(t, clipboard), isFalse);
  });

  testWidgets('sesi sormadan dinleme kapalı gelir ve kaydedilir', (t) async {
    const audio = 'Sesi sormadan dinleme';
    final fake = FakeAdmin()
      ..settings_ = const AgentSettings(
        elevationMethod: ElevationMethod.password,
        allowAudio: false,
      );
    await open(t, () async => fake);
    expect(sw(t, audio), isFalse);
    await t.tap(find.text(audio));
    await settle(t);
    expect(fake.calls, contains('audio true'));
    expect(sw(t, audio), isTrue);
  });

  testWidgets('sormadan görüşme kapalı gelir ve kaydedilir', (t) async {
    const call = 'Sormadan görüşme';
    final fake = FakeAdmin()
      ..settings_ = const AgentSettings(
        elevationMethod: ElevationMethod.password,
        allowDirectCall: false,
      );
    await open(t, () async => fake);
    expect(sw(t, call), isFalse);
    await t.tap(find.text(call));
    await settle(t);
    expect(fake.calls, contains('call true'));
    expect(sw(t, call), isTrue);
  });

  testWidgets('kaydedilemezse eski değer kalır, neden görünür', (t) async {
    final fake = FakeAdmin()
      ..setError = const RcRemoteException('internal', 'disk dolu');
    await open(t, () async => fake);
    for (final text in ["PC'de onay", hidden, sas]) {
      await t.tap(find.text(text));
      await settle(t);
      expect(find.textContaining('Ayar kaydedilemedi'), findsOneWidget);
      ScaffoldMessenger.of(t.element(find.byType(SettingsPage)))
          .removeCurrentSnackBar();
      await settle(t);
    }
    expect(method(t), ElevationMethod.password);
    expect(sw(t, hidden), isFalse);
    expect(sw(t, sas), isFalse);
  });

  testWidgets('ajan ayarları desteklemiyorsa yalnız kumandalar', (t) async {
    final fake = FakeAdmin()..settings_ = null;
    await open(t, () async => fake);
    expect(find.text('Çağrı Telefonu'), findsOneWidget);
    expect(find.text('Yönetici kontrolü onayı'), findsNothing);
    expect(find.byType(Switch), findsNothing);
  });

  testWidgets('Port satırı yalnız ajan bildirirse', (t) async {
    final fake = FakeAdmin();
    await open(t, () async => fake, section: SettingsSection.connection);
    expect(find.text('Port'), findsNothing);
    await t.pumpWidget(const SizedBox());
    fake.settings_ = const AgentSettings(
      elevationMethod: ElevationMethod.password,
      port: 47800,
    );
    await open(t, () async => fake, section: SettingsSection.connection);
    expect(find.text('Port'), findsOneWidget);
    expect(find.text('47800'), findsOneWidget);
  });
}
