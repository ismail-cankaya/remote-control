import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/screens/panel/audio_section.dart';
import 'package:rc_ui/src/screens/panel/power_section.dart';
import 'package:rc_ui/src/voice/voice_command.dart';
import 'package:rc_ui/src/voice/voice_runner.dart';

import 'fake_admin.dart';
import 'fakes.dart';

void main() {
  group('yöneten cihaz', () {
    Future<FakeLock> open(WidgetTester t, {bool supported = true}) async {
      tall(t);
      final s = FakeAgentSession(
        capabilities: caps(
          extra: {
            Cap.adminElevation,
            Cap.adminRemote,
            if (supported) Cap.lockSettings,
          },
        ),
      );
      final a = agent('pc-1');
      await t.pumpWidget(
        app(
          PcSettingsHarness(a),
          store: FakeStore([a]),
          gateway: FakeGateway(sessions: [s]),
        ),
      );
      await settle(t);
      if (supported) {
        await t.tap(find.text('Ayar kilidi'));
        await settle(t);
      }
      return s.lockApi;
    }

    testWidgets('desteklemeyen bilgisayarda satır yok', (t) async {
      await open(t, supported: false);
      expect(find.text('Ayar kilidi'), findsNothing);
    });

    testWidgets('onay istenir, geri alınır, reddedilince yazılır', (t) async {
      final l = await open(t);
      await t.tap(find.text('misafir'));
      await settle(t);
      await t.tap(find.text('Onay iste'));
      await settle(t);
      expect(l.calls, ['set:s1']);
      expect(find.text('Onay bekleniyor'), findsOneWidget);
      await t.tap(find.text('İptal'));
      await settle(t);
      expect(l.calls.last, 'cancel');
      expect(find.textContaining('Onay verilmedi'), findsNothing);

      await t.tap(find.text('Onay iste'));
      await settle(t);
      l.push(l.on(LockPhase.off));
      await settle(t);
      expect(find.textContaining('Onay verilmedi'), findsOneWidget);
    });

    testWidgets('kilitliyken hesap hemen değişir, kilit sorularak kalkar', (
      t,
    ) async {
      final l = await open(t);
      l.push(l.on(LockPhase.on));
      await settle(t);
      expect(find.text('Kilitli: cocuk'), findsOneWidget);
      // Son hesabın işareti kalkmaz.
      expect(
        t
            .widget<CheckboxListTile>(
              find.widgetWithText(CheckboxListTile, 'cocuk'),
            )
            .onChanged,
        isNull,
      );
      await t.tap(find.text('misafir'));
      await settle(t);
      expect(l.calls.last, 'set:s1,s2');
      await t.tap(find.text('Kilidi kaldır'));
      await settle(t);
      await t.tap(find.text('Kilidi kaldır').last);
      await settle(t);
      expect(l.calls.last, 'remove');
      expect(find.text('Onay iste'), findsOneWidget);
    });

    testWidgets('verilen yönetici hesabı seçilince uyarır', (t) async {
      final l = await open(t);
      expect(find.textContaining('Kendi hesabınız,'), findsOneWidget);
      l.push(
        const DeviceLock(
          accounts: [
            LockAccount(sid: 's1', name: 'cocuk'),
            LockAccount(sid: 's3', name: 'anne', own: true, admin: true),
          ],
        ),
      );
      await settle(t);
      expect(find.textContaining('Kendi hesabınız,'), findsNothing);
      expect(find.textContaining('Birine verdiğinizde'), findsOneWidget);
      expect(find.text('Bu hesap yönetici'), findsNothing); // seçili değil
      await t.tap(find.text('anne'));
      await settle(t);
      expect(find.text('Bu hesap yönetici'), findsOneWidget);
      await t.tap(find.text('Onay iste'));
      await settle(t);
      expect(l.calls, ['set:s1,s3']);
    });

    testWidgets('işlevler onaydan önce seçilir, sonra onaysız değişir', (
      t,
    ) async {
      final l = await open(t);
      await t.tap(find.widgetWithText(SwitchListTile, 'Dosyalar'));
      await settle(t);
      await t.ensureVisible(find.text('Onay iste'));
      await t.tap(find.text('Onay iste'));
      await settle(t);
      expect(l.calls, ['set:s1,s2+files']);
      l.push(l.on(LockPhase.on));
      await settle(t);
      await t.tap(find.widgetWithText(SwitchListTile, 'Kamera'));
      await settle(t);
      expect(l.calls.last, 'set:s1+files+camera');
      // Yönetenin kendi uygulaması kapanmaz.
      expect(find.text('Kilitli'), findsNothing);

      await t.tap(find.widgetWithText(SwitchListTile, 'Uygulamanın tamamı'));
      await settle(t);
      expect(l.calls.last, 'set:s1+files+camera+app');
      expect(find.byType(SwitchListTile), findsOneWidget);

      l.functions = null; // 7.4.3 seçtirmez
      l.push(l.on(LockPhase.on));
      await settle(t);
      expect(find.byType(SwitchListTile), findsNothing);
    });

    testWidgets('izin isteği, kurtarma kodu ve yedek yönetici', (t) async {
      final l = await open(t);
      l.push(l.managed(asking: true));
      await settle(t);
      expect(find.textContaining('izin istiyor'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, '10 dk izin ver'));
      await settle(t);
      expect(l.calls.last, 'permit:true');
      expect(find.textContaining('İzin sürüyor'), findsOneWidget);
      await t.tap(find.text('Bitir'));
      await settle(t);
      expect(l.calls.last, 'permit:false');

      await t.tap(find.text('Kodu al'));
      await settle(t);
      expect(find.text('4821 7730 1956'), findsOneWidget);
      await t.tap(find.text('Yazdım, bitir'));
      await settle(t);
      expect(find.text('4821 7730 1956'), findsNothing);
      await t.ensureVisible(find.text('Yenile'));
      await t.tap(find.text('Yenile')); // eskisi geçersiz olacağı için sorar
      await settle(t);
      expect(find.text('Yeni kod alınsın mı?'), findsOneWidget);
      await t.tap(find.text('Vazgeç'));
      await settle(t);
      expect(l.calls.where((c) => c == 'code'), hasLength(1));

      await t.ensureVisible(find.text('Yedek yönetici ekle'));
      await t.tap(find.text('Yedek yönetici ekle'));
      await settle(t);
      await t.tap(find.text('Tablet'));
      await settle(t);
      expect(l.calls.last, 'manager:tablet:true');
      await t.tap(find.byTooltip('Kaldır'));
      await settle(t);
      await t.tap(find.text('Kaldır').last);
      await settle(t);
      expect(l.calls.last, 'manager:tablet:false');
    });

    testWidgets('başka cihaz yönetiyorsa yalnız adı yazar', (t) async {
      final l = await open(t);
      l.push(l.on(LockPhase.on, mine: false, manager: 'Tablet'));
      await settle(t);
      expect(find.text('Kilidi Tablet yönetiyor'), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNothing);
      l.push(l.on(LockPhase.on, mine: false, gone: true, manager: 'Tablet'));
      await settle(t);
      expect(find.textContaining('artık eşleşmiş değil'), findsOneWidget);
      expect(find.text('Onay iste'), findsOneWidget);
    });
  });

  group('kilitlenen bilgisayar', () {
    Future<ElevatedFakeAdmin> open(WidgetTester t, Widget page) async {
      tall(t);
      final admin = ElevatedFakeAdmin();
      await t.pumpWidget(
        app(
          PairingHost(child: Scaffold(body: page)),
          admin: admin,
        ),
      );
      await settle(t);
      return admin;
    }

    testWidgets('istek her sayfada sorulur; yanlış parola pencerede kalır', (
      t,
    ) async {
      final l = (await open(t, const Text('başka sayfa'))).lock;
      l.parentPassword = 'ebeveyn';
      l.push(l.on(LockPhase.pending));
      await settle(t);
      expect(find.textContaining('Telefonum bu bilgisayarın'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      await t.enterText(find.byType(TextField), 'yanlış');
      await t.tap(find.text('Onayla'));
      await settle(t);
      expect(find.textContaining('Kalan deneme: 4'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'ebeveyn');
      await t.tap(find.text('Onayla'));
      await settle(t);
      expect(l.now.state, LockPhase.on);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('parola yoksa önce konur', (t) async {
      final l = (await open(t, const Text('başka sayfa'))).lock;
      l.push(l.on(LockPhase.pending));
      await settle(t);
      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(3));
      await t.enterText(fields.at(0), 'anne');
      await t.enterText(fields.at(1), 'windows');
      await t.enterText(fields.at(2), 'ebeveyn');
      await t.tap(find.text('Onayla'));
      await settle(t);
      expect(l.calls, ['parent:anne:windows', 'answer:true']);
    });

    testWidgets(
      'reddedilir; geri alınan istek pencereyi kapatır, yenisi açar',
      (t) async {
        final l = (await open(t, const Text('başka sayfa'))).lock;
        l.push(l.on(LockPhase.pending));
        await settle(t);
        await t.tap(find.text('Reddet'));
        await settle(t);
        expect(l.calls, ['answer:false']);
        l.push(l.on(LockPhase.pending));
        await settle(t);
        expect(find.byType(AlertDialog), findsOneWidget);
        l.push(l.on(LockPhase.off));
        await settle(t);
        expect(find.byType(AlertDialog), findsNothing);
        l.push(l.on(LockPhase.pending));
        await settle(t);
        expect(find.byType(AlertDialog), findsOneWidget);
      },
    );

    testWidgets('kilitliyken ayar ebeveyn parolası ister', (t) async {
      final admin = await open(
        t,
        const SingleChildScrollView(child: AccessSettings()),
      );
      admin.elevation
        ..accountRequired = true
        ..parentPassword = 'ebeveyn'
        ..lockedBy = 'Telefonum';
      admin.lock.push(admin.lock.on(LockPhase.on, mine: false));
      await settle(t);
      expect(find.text('Telefonum şu hesabı kilitledi: cocuk'), findsOneWidget);
      await t.tap(find.widgetWithText(SwitchRow, 'Yönetici Modu'));
      await settle(t);
      expect(find.text('Bu bölümü Telefonum kilitledi'), findsOneWidget);
      // Kod alınmamış: yalnız izin ve ebeveyn parolası.
      expect(find.textContaining('Kurtarma koduyla'), findsNothing);
      await t.enterText(find.byType(TextField).last, 'ebeveyn');
      await t.tap(find.text('Onayla'));
      await settle(t);
      expect(admin.elevation.active, isTrue);
    });

    Future<ElevatedFakeAdmin> locked(WidgetTester t) async {
      final admin = await open(
        t,
        const SingleChildScrollView(child: AccessSettings()),
      );
      admin.elevation
        ..accountRequired = true
        ..parentPassword = 'ebeveyn'
        ..lockedBy = 'Telefonum';
      admin.lock.push(admin.lock.managed(recovery: true));
      await settle(t);
      await t.tap(find.widgetWithText(SwitchRow, 'Yönetici Modu'));
      await settle(t);
      return admin;
    }

    testWidgets('izin istenir; reddedilir, sonra verilince parolasız açılır', (
      t,
    ) async {
      final admin = await locked(t);
      await t.tap(find.text('İzin iste'));
      await settle(t);
      expect(admin.lock.calls, ['ask']);
      expect(find.text('İzin istendi, yanıt bekleniyor'), findsOneWidget);
      admin.lock.push(admin.lock.managed(recovery: true));
      await settle(t);
      expect(find.text('İzin verilmedi'), findsOneWidget);

      admin.elevation.permit = true;
      admin.lock.push(admin.lock.managed(permit: const Duration(minutes: 10)));
      await settle(t);
      expect(find.byType(AlertDialog), findsNothing);
      expect(admin.elevation.calls, ['begin:null']);
      // İzin kilidi kaldırmaya yetmez.
      expect(find.textContaining('İzin sürüyor'), findsOneWidget);
      expect(
        t
            .widget<SoftButton>(
              find.widgetWithText(SoftButton, 'Kilidi kaldır'),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets('kurtarma kodu kilidi kaldırır', (t) async {
      final admin = await locked(t);
      await t.tap(find.text('Kurtarma koduyla kilidi kaldır'));
      await settle(t);
      await t.enterText(find.byType(TextField).last, '1');
      await t.tap(find.widgetWithText(FilledButton, 'Kilidi kaldır').last);
      await settle(t);
      expect(find.textContaining('Kalan deneme: 4'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, '4821 7730 1956');
      await t.tap(find.widgetWithText(FilledButton, 'Kilidi kaldır').last);
      await settle(t);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Kilit kalktı'), findsOneWidget);
      expect(admin.elevation.active, isFalse);
    });
  });

  group('kilitli işlev', () {
    Future<(FakeAdmin, WidgetTester)> open(
      WidgetTester t,
      FakeAdmin admin,
    ) async {
      t.view
        ..physicalSize = const Size(400, 1400)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final a = agent('pc-1');
      await t.pumpWidget(
        app(
          DeviceHarness(a),
          admin: admin,
          store: FakeStore([a]),
          gateway: FakeGateway(sessions: [FakeAgentSession()]),
        ),
      );
      await settle(t);
      return (admin, t);
    }

    testWidgets('açılmaz, izin sürerken açılır, bitince yeniden kapanır', (
      t,
    ) async {
      final admin = PhoneFakeAdmin();
      admin.lock
        ..functions = {LockFunction.power}
        ..now = admin.lock.phone(LockPhase.on, mine: false);
      await open(t, admin);
      expect(find.text('Kilitli'), findsOneWidget);
      await t.tap(find.widgetWithText(RcBox, 'Güç'));
      await settle(t);
      expect(find.text('Bu bölümü Telefonum kilitledi'), findsOneWidget);
      expect(find.byType(PowerSection), findsNothing);
      await t.tap(find.text('Aç'));
      await settle(t);
      await t.tap(find.text('İzin iste'));
      await settle(t);
      admin.lock.push(
        admin.lock.phone(
          LockPhase.on,
          mine: false,
          permit: const Duration(minutes: 10),
        ),
      );
      await settle(t);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(PowerSection), findsOneWidget);
      admin.lock.push(admin.lock.phone(LockPhase.on, mine: false));
      await settle(t);
      expect(find.byType(PowerSection), findsNothing);
    });

    testWidgets('bilgisayarda ebeveyn parolası açar', (t) async {
      final admin = ElevatedFakeAdmin();
      admin.elevation
        ..accountRequired = true
        ..parentPassword = 'ebeveyn'
        ..lockedBy = 'Telefonum';
      admin.lock
        ..functions = {LockFunction.audio}
        ..now = admin.lock.on(LockPhase.on, mine: false);
      await open(t, admin);
      await t.tap(find.widgetWithText(RcBox, 'Ses ve medya'));
      await settle(t);
      expect(find.byType(AudioSection), findsNothing);
      await t.tap(find.text('Aç'));
      await settle(t);
      await t.enterText(find.byType(TextField).last, 'ebeveyn');
      await t.tap(find.text('Onayla'));
      await settle(t);
      expect(find.byType(AudioSection), findsOneWidget);
    });

    testWidgets('uygulamanın tamamı: yalnız kilit ekranı, izinle kaldığı yer', (
      t,
    ) async {
      final admin = PhoneFakeAdmin();
      await open(t, admin);
      await t.tap(find.widgetWithText(RcBox, 'Güç'));
      await settle(t);
      admin.lock
        ..functions = {LockFunction.app}
        ..push(admin.lock.phone(LockPhase.on, mine: false));
      await settle(t);
      expect(find.text('Uygulama kilitli'), findsOneWidget);
      expect(find.byType(PowerSection), findsNothing);
      expect(find.textContaining('Kurtarma kodu'), findsNothing); // kod yok
      await t.tap(find.text('İzin iste'));
      await settle(t);
      expect(admin.lock.calls, ['ask']);
      expect(find.text('İzin istendi, yanıt bekleniyor'), findsOneWidget);
      admin.lock.push(
        admin.lock.phone(LockPhase.on, mine: false, recovery: true),
      );
      await settle(t);
      expect(find.text('İzin verilmedi'), findsOneWidget);
      admin.lock.push(
        admin.lock.phone(
          LockPhase.on,
          mine: false,
          recovery: true,
          permit: const Duration(minutes: 10),
        ),
      );
      await settle(t);
      expect(find.text('Uygulama kilitli'), findsNothing);
      expect(find.byType(PowerSection), findsOneWidget);
      // İzin bitti: kod kilidi kaldırır.
      admin.lock.push(
        admin.lock.phone(LockPhase.on, mine: false, recovery: true),
      );
      await settle(t);
      await t.tap(find.text('Kurtarma koduyla kilidi kaldır'));
      await settle(t);
      await t.enterText(find.byType(TextField), '4821 7730 1956');
      await t.tap(find.widgetWithText(FilledButton, 'Kilidi kaldır'));
      await settle(t);
      expect(find.text('Uygulama kilitli'), findsNothing);
    });

    testWidgets('uygulamanın tamamı bilgisayarda ebeveyn parolasıyla açılır', (
      t,
    ) async {
      final admin = ElevatedFakeAdmin();
      admin.elevation
        ..accountRequired = true
        ..parentPassword = 'ebeveyn'
        ..lockedBy = 'Telefonum';
      admin.lock
        ..functions = {LockFunction.app}
        ..now = admin.lock.on(LockPhase.on, mine: false);
      await open(t, admin);
      expect(find.textContaining('Telefonum yönetiyor.'), findsOneWidget);
      await t.tap(find.text('Ebeveyn parolasıyla aç'));
      await settle(t);
      await t.enterText(find.byType(TextField).last, 'ebeveyn');
      await t.tap(find.text('Onayla'));
      await settle(t);
      expect(find.text('Uygulama kilitli'), findsNothing);
    });

    testWidgets('yeni kilit isteği kilit ekranının üstünde sorulur', (t) async {
      final admin = PhoneFakeAdmin();
      admin.lock
        ..functions = {LockFunction.app}
        ..now = admin.lock.phone(LockPhase.on, mine: false);
      await open(t, admin);
      admin.lock.push(
        const DeviceLock(
          state: LockPhase.pending,
          phone: true,
          manager: 'Tablet',
          functions: {},
          closed: {LockFunction.app},
        ),
      );
      await settle(t);
      expect(find.textContaining('Tablet bu telefonun'), findsOneWidget);
      await t.tap(find.text('Reddet'));
      await settle(t);
      expect(admin.lock.calls, ['answer:false']);
    });

    test('sesli komut kilitli işlevi yapmaz', () async {
      final l10n = await RcLocalizations.delegate.load(const Locale('tr'));
      final c = caps().withLocked({
        for (final f in LockFunction.values) ...f.caps,
      });
      for (final a in [
        VoiceAction.shutdown,
        VoiceAction.volumeUp,
        VoiceAction.play,
        VoiceAction.next,
      ]) {
        await expectLater(
          runVoice(VoiceCommand(a), FakeAgentSession(), c, l10n),
          throwsA(isA<VoiceFunctionLocked>()),
        );
      }
    });
  });

  group('telefon', () {
    testWidgets('yöneten hesap seçmeden kilitler, sınırlar yazılır', (t) async {
      tall(t);
      final s = FakeAgentSession(capabilities: caps(extra: {Cap.lockSettings}));
      final l = s.lockApi..now = s.lockApi.phone(LockPhase.off);
      final a = agent('tel-1');
      await t.pumpWidget(
        app(
          LockPage(a),
          store: FakeStore([a]),
          gateway: FakeGateway(sessions: [s]),
        ),
      );
      await settle(t);
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(find.text('Kilit neyi engelleyemez?'), findsOneWidget);
      await t.tap(find.text('Onay iste'));
      await settle(t);
      expect(l.calls, ['set:']);
      l.push(l.phone(LockPhase.on));
      await settle(t);
      expect(find.text('Kilitli'), findsOneWidget);
      expect(find.text('Kodu al'), findsOneWidget);
    });

    Future<PhoneFakeAdmin> phone(
      WidgetTester t,
      DeviceLock Function(FakeLock l) now,
    ) async {
      final admin = PhoneFakeAdmin();
      admin.lock.now = now(admin.lock);
      await t.pumpWidget(
        app(
          const PairingHost(
            child: Scaffold(
              body: SingleChildScrollView(child: AccessSettings()),
            ),
          ),
          admin: admin,
        ),
      );
      await settle(t);
      return admin;
    }

    testWidgets('onay parolasızdır', (t) async {
      final admin = await phone(t, (l) => l.phone(LockPhase.pending));
      expect(find.textContaining('bu telefonun ayarlarını'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await t.tap(find.text('Onayla'));
      await settle(t);
      expect(admin.lock.calls, ['answer:true']);
    });

    Future<void> revoke(WidgetTester t) async {
      await t.ensureVisible(find.text('İptal et'));
      await t.tap(find.text('İptal et'));
      await settle(t);
      await t.tap(find.text('İptal et').last);
      await settle(t);
    }

    testWidgets('kilitli ayar izin gelince kaldığı yerden sürer', (t) async {
      final admin = await phone(t, (l) => l.phone(LockPhase.on, mine: false));
      await revoke(t);
      expect(find.text('Bu bölümü Telefonum kilitledi'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await t.tap(find.text('İzin iste'));
      await settle(t);
      expect(admin.calls, isNot(contains('revoke c1')));
      admin.lock.push(
        admin.lock.phone(
          LockPhase.on,
          mine: false,
          permit: const Duration(minutes: 10),
        ),
      );
      await settle(t);
      expect(find.byType(AlertDialog), findsNothing);
      expect(admin.calls, contains('revoke c1'));
    });

    testWidgets('kurtarma kodu kilidi kaldırır ve işlem sürer', (t) async {
      final admin = await phone(
        t,
        (l) => l.phone(LockPhase.on, mine: false, recovery: true),
      );
      await revoke(t);
      await t.tap(find.text('Kurtarma koduyla kilidi kaldır'));
      await settle(t);
      await t.enterText(find.byType(TextField), '482177301956');
      await t.tap(find.widgetWithText(FilledButton, 'Kilidi kaldır'));
      await settle(t);
      expect(find.byType(AlertDialog), findsNothing);
      expect(admin.calls, contains('revoke c1'));
    });
  });
}
