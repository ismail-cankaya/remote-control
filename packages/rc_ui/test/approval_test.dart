import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

/// Parola yerine telefonun parmak izi (7.6.0, ADR-0114).
void main() {
  late FakePrefsStore prefs;

  FakeAgentSession session({bool? key = false}) =>
      FakeAgentSession(capabilities: caps(extra: {Cap.adminElevation}))
        ..elevation.key = key;

  Future<void> start(
    WidgetTester t,
    Widget home,
    FakeAgentSession s,
    FakeApprover f, {
    ApproveBy by = ApproveBy.any,
  }) async {
    tall(t);
    prefs = FakePrefsStore();
    await t.pumpWidget(
      app(
        home,
        store: FakeStore([agent('pc-1')]),
        gateway: FakeGateway(sessions: [s]),
        approver: f,
        prefs: AppPrefs(approveBy: by),
        prefsStore: prefs,
      ),
    );
    await settle(t);
  }

  final pw = find.byKey(const Key('elevationPassword'));
  Future<void> password(WidgetTester t, String text) async {
    await t.enterText(pw, text);
    await t.tap(find.text('Onayla'));
    await settle(t);
  }

  group('Yönetici Modu', () {
    Future<void> toggle(WidgetTester t) async {
      await t.tap(find.widgetWithText(SwitchRow, 'Yönetici Modu'));
      await settle(t);
    }

    testWidgets('parola bir kez sorulur, sonra parmak izi yeter', (t) async {
      final s = session();
      final f = FakeApprover();
      await start(t, PcSettingsHarness(agent('pc-1')), s, f);
      await toggle(t);
      expect(find.textContaining('sonra parmak iziniz yeter'), findsOne);
      await password(t, 'yanlis');
      expect(f.keys, isEmpty, reason: 'yanlış parolayla anahtar üretilmez');
      await password(t, FakeElevation.password);
      expect(s.elevation.active, isTrue);
      expect(s.elevation.calls.last, 'key:QUJD:null:${FakeElevation.password}');
      expect(f.keys, {'pc-1'});
      await toggle(t);
      expect(s.elevation.active, isFalse);

      await toggle(t);
      expect(pw, findsNothing);
      expect(s.elevation.active, isTrue);
      expect(s.elevation.calls.last, 'signed:imza:Yönetici Modu');
      expect(f.signed.single, 'rc-elevation\npc-1\nn1\nYönetici Modu');
      expect(f.titles.single, endsWith('/Parola ile onayla'));
    });

    testWidgets('vazgeçince ve imza tutmayınca parola sorulur', (t) async {
      final s = session(key: true);
      final f = FakeApprover()
        ..keys.add('pc-1')
        ..signature = null;
      await start(t, PcSettingsHarness(agent('pc-1')), s, f);
      await toggle(t);
      expect(pw, findsOne);
      await t.tap(find.text('İptal'));
      await settle(t);
      f.signature = 'imza';
      s.elevation.signError = const RcRemoteException(
        'permission_denied',
        'x',
        {'reason': 'bad_signature'},
      );
      await toggle(t);
      await password(t, FakeElevation.password);
      expect(s.elevation.active, isTrue);
      expect(s.elevation.calls.last, startsWith('key:'));
    });

    testWidgets('anahtar tanıtılamazsa iş yine onaylanır', (t) async {
      final s = session()
        ..elevation.keyError = const RcConnectionClosedException();
      final f = FakeApprover();
      await start(t, PcSettingsHarness(agent('pc-1')), s, f);
      await toggle(t);
      await password(t, FakeElevation.password);
      expect(s.elevation.active, isTrue);
      expect(f.keys, isEmpty);
    });

    for (final (name, key, by) in [
      ('ayar kapalı', true, ApproveBy.off),
      ('eski bilgisayar', null, ApproveBy.any),
    ]) {
      testWidgets('$name: yalnız parola', (t) async {
        final s = session(key: key);
        final f = FakeApprover()..keys.add('pc-1');
        await start(t, PcSettingsHarness(agent('pc-1')), s, f, by: by);
        await toggle(t);
        expect(pw, findsOne);
        expect(find.textContaining('sonra parmak iziniz yeter'), findsNothing);
        await password(t, FakeElevation.password);
        expect(s.elevation.calls.where((c) => c.startsWith('key')), isEmpty);
        expect(f.signed, isEmpty);
      });
    }

    testWidgets('bilgisayarda onay seçiliyse soru orada çıkar', (t) async {
      final s = session()..elevation.method = ElevationMethod.prompt;
      final f = FakeApprover()..keys.add('pc-1');
      await start(t, PcSettingsHarness(agent('pc-1')), s, f);
      await toggle(t);
      expect(s.elevation.calls, contains('begin:null'));
      expect(f.signed, isEmpty);
    });
  });

  group('ayar sayfası', () {
    Finder radio(String text) =>
        find.widgetWithText(RadioListTile<ApproveBy>, text);

    testWidgets(
      'açılır, bilgisayar parolayla tanıtılır, yol değişince yeniden sorar',
      (t) async {
        final s = session();
        final f = FakeApprover();
        await start(t, const ApprovalPage(), s, f, by: ApproveBy.off);
        expect(find.text('Bilgisayarlar'), findsNothing);
        await t.tap(find.byType(SwitchRow));
        await settle(t);
        expect(prefs.last.approveBy, ApproveBy.any);
        expect(find.text('İlk onayda parola bir kez sorulur'), findsOne);

        await t.tap(find.text('Aç'));
        await settle(t);
        await password(t, FakeElevation.password);
        expect(s.elevation.active, isFalse, reason: 'yalnız anahtar tanıtılır');
        expect(find.text('Parola bir daha sorulmaz'), findsOne);
        expect(f.only, isEmpty);

        await t.tap(radio('Yalnız parmak izi'));
        await settle(t);
        expect(prefs.last.approveBy, ApproveBy.fingerprint);
        expect(f.keys, isEmpty);
        expect(s.elevation.calls.last, 'key::null:null');
        expect(find.text('Aç'), findsOne);
        await t.tap(find.text('Aç'));
        await settle(t);
        await password(t, FakeElevation.password);
        expect(f.only, {'pc-1'});

        await t.tap(find.text('Kapat'));
        await settle(t);
        expect(f.keys, isEmpty);
        await t.tap(find.byType(SwitchRow));
        await settle(t);
        expect(prefs.last.approveBy, ApproveBy.off);
      },
    );

    testWidgets('7.6.0 öncesinin anahtarı ayar açılınca durur', (t) async {
      final f = FakeApprover()..keys.add('pc-1');
      await start(
        t,
        const ApprovalPage(),
        session(key: true),
        f,
        by: ApproveBy.off,
      );
      await t.tap(find.byType(SwitchRow));
      await settle(t);
      expect(f.keys, {'pc-1'});
      expect(find.text('Parola bir daha sorulmaz'), findsOne);
    });

    testWidgets('sınır varsa yalnız parmak izi önerilir', (t) async {
      final s = session()..elevation.accountRequired = true;
      await start(t, const ApprovalPage(), s, FakeApprover());
      expect(find.textContaining('yalnız parmak izini seçin'), findsOne);
      await t.tap(radio('Yalnız parmak izi'));
      await settle(t);
      expect(find.textContaining('yalnız parmak izini seçin'), findsNothing);
    });

    testWidgets('telefonun yapamadığı seçilemez', (t) async {
      final f = FakeApprover()
        ..hasPin = false
        ..hasFinger = true;
      await start(t, const ApprovalPage(), session(), f, by: ApproveBy.off);
      await t.tap(find.byType(SwitchRow));
      await settle(t);
      expect(prefs.last.approveBy, ApproveBy.fingerprint);
      expect(find.textContaining('yalnız parmak izi çalışır'), findsOne);
      await t.tap(radio('Parmak izi veya telefon şifresi'));
      await settle(t);
      expect(prefs.last.approveBy, ApproveBy.fingerprint);
    });

    testWidgets('ekran kilidi yoksa açılamaz', (t) async {
      final f = FakeApprover()..ready = false;
      await start(t, const ApprovalPage(), session(), f, by: ApproveBy.off);
      expect(find.textContaining('ekran kilidi ya da parmak izi'), findsOne);
      await t.tap(find.byType(SwitchRow));
      await settle(t);
      expect(prefs.writes, isEmpty);
    });

    testWidgets('eski ve soruyu kendi soran bilgisayar yazılır', (t) async {
      final s = session(key: null);
      await start(t, const ApprovalPage(), s, FakeApprover());
      expect(find.text('Bu bilgisayardaki uygulamayı güncelleyin'), findsOne);
      s.elevation
        ..key = false
        ..method = ElevationMethod.prompt
        ..set(false);
      await settle(t);
      expect(find.textContaining('kendi ekranında soruyor'), findsOne);
    });
  });

  group('Dijital denge ve Güvenlik ağı', () {
    FakeAgentSession limited() {
      final s = FakeAgentSession(
        capabilities: caps(
          extra: {Cap.balanceLimit, Cap.adminElevation, Cap.netguard},
        ),
      )..elevation.key = false;
      s.balance = FakeBalance(elevation: s.elevation)
        ..key = false
        ..parent = const BalanceParent(set: true)
        ..set(
          's-cocuk',
          rules: const [
            BalanceRule(
              id: 1,
              minutes: 120,
              action: BalanceAction.lock,
              skipped: false,
              over: false,
              remaining: Duration(minutes: 40),
            ),
          ],
        );
      return s;
    }

    Widget page(DeviceSection section) =>
        DeviceHarness(agent('pc-1'), section: section);
    final finger = find.text('Parmak iziyle onayla', skipOffstage: false);

    testWidgets('sayfadaki anahtar ayarı da açar', (t) async {
      final s = limited();
      final f = FakeApprover();
      await start(t, page(DeviceSection.balance), s, f, by: ApproveBy.off);
      await t.tap(find.text('Genel ayarlar'));
      await settle(t);
      await t.ensureVisible(finger);
      await settle(t);
      await t.tap(finger);
      await settle(t);
      await password(t, FakeElevation.password);
      expect(s.balance.calls.where((c) => c.startsWith('quickKey')), [
        'quickKey:QUJD', // Yönetici Modu istedi
        'quickKey:QUJD',
      ]);
      expect(prefs.last.approveBy, ApproveBy.any);
      expect(f.keys, {'pc-1'});
    });

    testWidgets('ayar açıkken parolanın tanıttığı anahtar ezilmez', (t) async {
      final s = limited();
      s.elevation.accountRequired = false;
      final f = FakeApprover();
      await start(t, page(DeviceSection.balance), s, f);
      await t.tap(find.text('Genel ayarlar'));
      await settle(t);
      await t.ensureVisible(finger);
      await settle(t);
      await t.tap(finger);
      await settle(t);
      await password(t, FakeElevation.password);
      expect(s.elevation.calls.last, startsWith('key:QUJD'));
      expect(s.balance.calls, ['quickKey:QUJD'], reason: 'yalnız reddedilen');
      expect(f.keys, {'pc-1'});
    });

    testWidgets('hızlı işlemin parolası telefonu tanıtır', (t) async {
      final s = limited();
      final f = FakeApprover();
      await start(t, page(DeviceSection.balance), s, f);
      await t.tap(find.text('cocuk').first);
      await settle(t);
      await t.tap(find.text('Şimdi kilitle').last);
      await settle(t);
      await t.enterText(
        find.byKey(const Key('secretProof')),
        FakeElevation.password,
      );
      await t.tap(find.text('Onayla'));
      await settle(t);
      expect(s.elevation.calls.last, startsWith('key:QUJD'));
      expect(f.keys, {'pc-1'});
    });

    testWidgets('Güvenlik ağının parolası da tanıtır', (t) async {
      final s = limited()..netguard = FakeNetguard();
      final f = FakeApprover();
      await start(t, page(DeviceSection.networkGuard), s, f);
      await t.tap(find.text('Aç'));
      await settle(t);
      await t.enterText(find.byType(TextField), FakeElevation.password);
      await t.pump();
      await t.tap(find.text('Aç').last);
      await settle(t);
      expect(s.elevation.calls.last, startsWith('key:QUJD'));
      expect(s.netguard.calls.last.$1, isNot('netguard.lock'));
      expect(find.text('Site yasakla'), findsOne);
    });
  });

  testWidgets('satır yalnız telefonda görünür', (t) async {
    await t.pumpWidget(app(const Scaffold(body: ApprovalGroup())));
    await settle(t);
    expect(find.byType(NavRow), findsNothing);
    await t.pumpWidget(const SizedBox());
    await start(
      t,
      const Scaffold(body: ApprovalGroup()),
      session(),
      FakeApprover(),
      by: ApproveBy.fingerprint,
    );
    expect(find.text('Yalnız parmak izi'), findsOne);
  });
}
