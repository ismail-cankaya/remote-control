import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fake_admin.dart';
import 'fakes.dart';

Future<void> password(WidgetTester t, String pw) async {
  await t.enterText(find.byKey(const Key('elevationPassword')), pw);
  await t.tap(find.text('Onayla'));
  await settle(t);
}

void main() {
  group('eşleşmiş bilgisayarın ayarları', () {
    Future<FakeAgentSession> open(
      WidgetTester t, {
      bool supported = true,
      bool page = false,
      bool strict = false,
    }) async {
      tall(t);
      final s = FakeAgentSession(
        capabilities: caps(
          extra: {if (supported) Cap.adminElevation, Cap.adminAudit},
        ),
      );
      s.elevation.strict = strict;
      final a = agent('pc-1');
      await t.pumpWidget(
        app(
          page ? DeviceHarness(a) : PcSettingsHarness(a),
          store: FakeStore([a]),
          gateway: FakeGateway(sessions: [s]),
        ),
      );
      await settle(t);
      return s;
    }

    testWidgets('açılır, kalan süre sayılır, dokunma süreyi tazeler, kapanır', (
      t,
    ) async {
      final s = await open(t);
      expect(find.textContaining('parolayla açılır'), findsOneWidget);
      await t.tap(find.widgetWithText(SwitchRow, 'Yönetici Modu'));
      await settle(t);
      await password(t, 'yanlış');
      expect(find.textContaining('Kalan deneme: 4'), findsOneWidget);
      await password(t, FakeElevation.password);
      expect(find.byKey(const Key('elevationPassword')), findsNothing);
      expect(find.textContaining('10 dk sonra kapanır'), findsOneWidget);

      // Art arda dokunmalar tek istek olur.
      await t.tapAt(t.getTopLeft(find.byType(AdminModeActivity)));
      await t.tapAt(t.getTopLeft(find.byType(AdminModeActivity)));
      await settle(t);
      expect(s.elevation.calls.where((c) => c == 'touch'), hasLength(1));

      await t.tap(find.widgetWithText(SwitchRow, 'Yönetici Modu'));
      await settle(t);
      expect(s.elevation.calls.last, 'end');
      expect(find.textContaining('parolayla açılır'), findsOneWidget);
    });

    testWidgets('karşı taraf kapatınca anahtar kapanır', (t) async {
      final s = await open(t);
      s.elevation.set(true);
      await settle(t);
      expect(find.textContaining('sonra kapanır'), findsOneWidget);
      s.elevation.set(false);
      await settle(t);
      expect(find.textContaining('parolayla açılır'), findsOneWidget);
    });

    testWidgets('cihaz sayfasında durmaz; açıkken simge ayarlara götürür', (
      t,
    ) async {
      final s = await open(t, page: true);
      void absent() {
        expect(find.text('Yönetici Modu'), findsNothing);
        expect(find.text('Denetim günlüğü'), findsNothing);
      }

      absent();
      expect(find.byTooltip('Yönetici Modu açık'), findsNothing);
      s.elevation.set(true);
      await settle(t);
      absent();
      await openSection(t, DeviceSection.files);
      absent();
      final nav = ProviderScope.containerOf(t.element(find.byType(DevicePage)));
      await t.tap(find.byTooltip('Yönetici Modu açık'));
      await settle(t);
      expect(nav.read(navProvider).settings, SettingsSection.devices);
      expect(nav.read(navProvider).settingsDeviceId, 'pc-1');
    });

    testWidgets('sıkı modda kilit simgesi parolayı açar', (t) async {
      final s = await open(t, page: true, strict: true);
      await t.tap(find.byTooltip("Yönetici Modu'nu aç"));
      await settle(t);
      await password(t, FakeElevation.password);
      expect(s.elevation.active, isTrue);
      expect(find.byTooltip("Yönetici Modu'nu aç"), findsNothing);
      expect(find.byTooltip('Yönetici Modu açık'), findsOneWidget);
    });

    testWidgets('eski sürümde anahtar yok', (t) async {
      await open(t, supported: false);
      expect(find.text('Yönetici Modu'), findsNothing);
    });

    testWidgets('bilgisayardaki soru reddedilirse nedeni yazılır', (t) async {
      final s = await open(t);
      s.elevation
        ..method = ElevationMethod.prompt
        ..beginError = const RcRemoteException('permission_denied', 'x', {
          'reason': 'rejected',
        });
      await t.tap(find.widgetWithText(SwitchRow, 'Yönetici Modu'));
      await settle(t);
      expect(s.elevation.calls, ['begin:null']);
      expect(find.text("PC'de reddedildi"), findsOneWidget);
    });
  });

  group('bu bilgisayar', () {
    Future<ElevatedFakeAdmin> open(WidgetTester t) async {
      tall(t);
      final a = ElevatedFakeAdmin()
        ..settings_ = const AgentSettings(
          elevationMethod: ElevationMethod.password,
          elevationIdleMinutes: 10,
        );
      await t.pumpWidget(
        app(const Scaffold(body: SettingsPage(wide: true)), admin: a),
      );
      await settle(t);
      ProviderScope.containerOf(t.element(find.byType(SettingsPage)))
          .read(navProvider.notifier)
          .openSettings(SettingsSection.access);
      await settle(t);
      return a;
    }

    testWidgets(
      'ayar değişikliği parolayı açar, sonra kendiliğinden kaydedilir',
      (t) async {
        final a = await open(t);
        await t.tap(find.text('Uzaktan Ctrl+Alt+Del'));
        await settle(t);
        await password(t, FakeElevation.password);
        expect(a.calls, contains('sas true'));
        await t.tap(find.text('30 dk'));
        await settle(t);
        expect(find.byKey(const Key('elevationPassword')), findsNothing);
        expect(a.calls.last, 'idle 30');
      },
    );

    testWidgets('vazgeçilirse ayar değişmez ve neden yazılır', (t) async {
      final a = await open(t);
      await t.tap(find.text('Uzaktan Ctrl+Alt+Del'));
      await settle(t);
      await t.tap(find.text('İptal'));
      await settle(t);
      expect(a.calls, isNot(contains('sas true')));
      expect(find.textContaining('Yönetici Modu gerekli'), findsOneWidget);
    });

    testWidgets('eşleştirme, sayfa değişse de parolayı sorar', (t) async {
      final a = await open(t);
      await t.tap(find.text('Eşleştir'));
      await settle(t);
      await password(t, FakeElevation.password);
      expect(a.calls, contains('start'));
    });
  });
}
