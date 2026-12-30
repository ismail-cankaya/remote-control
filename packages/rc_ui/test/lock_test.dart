import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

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
      expect(
        find.textContaining('Bu ayarları Telefonum kilitledi'),
        findsOneWidget,
      );
      // Windows hesabına geçiş yok.
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextButton),
        ),
        findsOneWidget,
      );
    });
  });
}
