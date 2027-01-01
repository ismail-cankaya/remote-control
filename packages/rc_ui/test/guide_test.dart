import 'dart:async';
import 'dart:convert';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fake_admin.dart';
import 'fakes.dart';
import 'golden/golden_fonts.dart';

const _fresh = AppPrefs(guideSeen: false);

/// Yazıları kesilen kutu var mı.
void expectNoCut(WidgetTester t, String where) {
  void visit(RenderObject o) {
    if (o is RenderParagraph && o.didExceedMaxLines) {
      fail('$where: yazı kesildi: ${o.text.toPlainText()}');
    }
    o.visitChildren(visit);
  }

  visit(t.binding.rootElement!.renderObject!);
}

class _Switch implements RemoteControlSwitch {
  var on = false;
  var turned = 0;
  @override
  Future<bool> isOn() async => on;
  @override
  Future<void> turnOn() async {
    turned++;
    on = true;
  }
}

/// Kayıtları hiç gelmeyen depo.
class _Hung extends FakeStore {
  @override
  Future<List<PairedAgent>> load() => Completer<List<PairedAgent>>().future;
}

/// Kimsenin yönetmediği cihaz.
FakeAdmin _unused() => FakeAdmin()..clients = [];

Widget _pc({
  AppPrefs prefs = _fresh,
  FakePrefsStore? store,
  PairedAgentStore? agents,
  FakeAdmin? admin,
}) => app(
  const FirstOpen(
    child: PairingHost(child: PcShell(settings: SettingsPage(wide: true))),
  ),
  prefs: prefs,
  prefsStore: store,
  store: agents,
  admin: admin ?? _unused(),
);

Widget _phone({_Switch? remote, AppPrefs prefs = _fresh, FakeAdmin? admin}) =>
    app(
      const FirstOpen(
        child: PairingHost(
          child: PhoneShell(settings: SettingsPage(wide: false)),
        ),
      ),
      prefs: prefs,
      admin: admin ?? _unused(),
      android: true,
      remoteControl: remote,
    );

void main() {
  setUpAll(loadRealFonts);

  void size(WidgetTester t, Size s) {
    t.view
      ..physicalSize = s
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  test('kayıt yoksa rehber görülmemiştir, eski kayıtta görülmüştür', () async {
    expect((await loadAppPrefs(FakePrefsStore()))!.guideSeen, isFalse);
    expect(
      (await loadAppPrefs(FakePrefsStore(jsonEncode({'v': 1}))))!.guideSeen,
      isTrue,
    );
    expect(AppPrefs.fromJson(_fresh.toJson()).guideSeen, isFalse);
  });

  group('ilk açılış', () {
    testWidgets('yeni kurulumda rehber açılır; Geç bir daha göstermez', (
      t,
    ) async {
      size(t, const Size(1280, 900));
      final store = FakePrefsStore();
      await t.pumpWidget(_pc(store: store));
      await settle(t);
      expect(find.text('Hoş geldiniz'), findsOneWidget);
      expect(find.byType(PcShell), findsNothing);
      await t.tap(find.text('Geç'));
      await settle(t);
      expect(find.byType(PcShell), findsOneWidget);
      expect(store.last.guideSeen, isTrue);
    });

    testWidgets('görülmüşse hiç çıkmaz', (t) async {
      size(t, const Size(1280, 900));
      await t.pumpWidget(_pc(prefs: const AppPrefs()));
      await t.pump();
      expect(find.byType(GuidePage), findsNothing);
      expect(find.byType(PcShell), findsOneWidget);
      await settle(t);
    });

    testWidgets('cihazı olan kurulumda çıkmaz ve görüldü sayılır', (t) async {
      size(t, const Size(1280, 900));
      final store = FakePrefsStore();
      await t.pumpWidget(_pc(store: store, agents: FakeStore([agent('pc-1')])));
      await settle(t);
      expect(find.byType(GuidePage), findsNothing);
      expect(store.last.guideSeen, isTrue);
    });

    testWidgets('başka cihaz bu bilgisayarı yönetiyorsa çıkmaz', (t) async {
      size(t, const Size(1280, 900));
      await t.pumpWidget(_pc(admin: FakeAdmin()));
      await settle(t);
      expect(find.byType(GuidePage), findsNothing);
    });

    testWidgets('kayıtlar okunamazsa 2 sn sonra uygulama açılır', (t) async {
      size(t, const Size(1280, 900));
      await t.pumpWidget(_pc(agents: _Hung()));
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(PcShell), findsNothing);
      await t.pump(const Duration(milliseconds: 1100));
      await t.pump();
      expect(find.byType(GuidePage), findsNothing);
      expect(find.byType(PcShell), findsOneWidget);
    });
  });

  Future<void> next(WidgetTester t, String label) async {
    await t.tap(find.text(label).last);
    await settle(t);
  }

  Future<void> toLast(WidgetTester t, {String? choose}) async {
    await next(t, 'Başla');
    if (choose != null) await next(t, choose);
    await next(t, 'Devam');
    await next(t, 'Devam');
  }

  group('rehberin sonu', () {
    testWidgets('bilgisayar yönetecekse Cihaz ekle açılır', (t) async {
      size(t, const Size(1280, 900));
      await t.pumpWidget(_pc());
      await settle(t);
      await toLast(t);
      await next(t, 'Cihaz ekle');
      expect(find.byType(AddDeviceScreen), findsOneWidget);
    });

    testWidgets('bilgisayar yönetilecekse kod gösterilir', (t) async {
      size(t, const Size(1280, 900));
      final admin = _unused();
      await t.pumpWidget(_pc(admin: admin));
      await settle(t);
      await toLast(t, choose: 'Bu bilgisayar yönetilsin');
      await next(t, 'Kodu göster');
      expect(admin.calls, contains('start'));
      expect(find.byType(ThisDeviceScreen), findsOneWidget);
    });

    testWidgets('telefon kapalıysa önce sorulur; vazgeçilirse açılmaz', (
      t,
    ) async {
      size(t, const Size(390, 844));
      final admin = _unused();
      final remote = _Switch();
      await t.pumpWidget(_phone(remote: remote, admin: admin));
      await settle(t);
      await toLast(t, choose: 'Bu telefon yönetilsin');
      await next(t, 'Kodu göster');
      expect(find.text('Telefon uzaktan kontrole açılsın mı?'), findsOneWidget);
      await next(t, 'İptal');
      expect(remote.turned, 0);
      expect(admin.calls, isNot(contains('start')));
    });

    testWidgets('telefon onaylanınca açılır ve kod istenir', (t) async {
      size(t, const Size(390, 844));
      final admin = _unused();
      final remote = _Switch();
      await t.pumpWidget(_phone(remote: remote, admin: admin));
      await settle(t);
      await toLast(t, choose: 'Bu telefon yönetilsin');
      await next(t, 'Kodu göster');
      await next(t, 'Aç');
      expect(remote.turned, 1);
      expect(admin.calls, contains('start'));
    });

    testWidgets('telefon zaten açıksa sorulmaz', (t) async {
      size(t, const Size(390, 844));
      final admin = _unused();
      await t.pumpWidget(_phone(remote: _Switch()..on = true, admin: admin));
      await settle(t);
      await toLast(t, choose: 'Bu telefon yönetilsin');
      await next(t, 'Kodu göster');
      expect(admin.calls, contains('start'));
    });
  });

  testWidgets('geri bir önceki sayfaya gider', (t) async {
    size(t, const Size(390, 844));
    await t.pumpWidget(_phone());
    await settle(t);
    await next(t, 'Başla');
    await next(t, 'Devam');
    expect(find.text('Neler yapabilirsiniz?'), findsOneWidget);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('Hangi cihaz yönetecek?'), findsOneWidget);
    await next(t, 'Geri');
    expect(find.text('Hoş geldiniz'), findsOneWidget);
  });

  testWidgets('dil ilk sayfada değişir ve rehber görülmemiş kalır', (t) async {
    size(t, const Size(390, 844));
    await t.pumpWidget(_phone());
    await settle(t);
    await next(t, 'English');
    expect(find.text('Welcome'), findsOneWidget);
    expect(find.text('Türkçe'), findsOneWidget);
  });

  testWidgets('boş Cihazlar kartından rehber yeniden açılır ve kod istenir', (
    t,
  ) async {
    size(t, const Size(1280, 900));
    final admin = _unused();
    await t.pumpWidget(_pc(prefs: const AppPrefs(), admin: admin));
    await settle(t);
    expect(find.text('Henüz cihaz yok'), findsOneWidget);
    await next(t, 'Rehberi yeniden aç');
    expect(find.text('Hoş geldiniz'), findsOneWidget);
    expect(find.text('English'), findsNothing);
    await toLast(t, choose: 'Bu bilgisayar yönetilsin');
    await next(t, 'Kodu göster');
    expect(find.byType(GuidePage), findsNothing);
    expect(admin.calls, contains('start'));
  });

  for (final lang in AppLanguage.values) {
    for (final (name, s, scale) in const [
      ('dar telefon', Size(320, 600), 1.0),
      ('büyük yazı', Size(390, 844), 2.0),
      ('geniş', Size(1280, 800), 1.0),
    ]) {
      testWidgets('sığar: $name ${lang.name}', (t) async {
        size(t, s);
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final phone = s.width < 600;
        final l = lookupRcLocalizations(Locale(lang.name));
        final prefs = AppPrefs(language: lang);
        for (final controls in [true, false]) {
          await t.pumpWidget(
            app(
              GuidePage(key: UniqueKey(), firstOpen: true, onEnd: (_) {}),
              prefs: prefs,
              android: phone,
            ),
          );
          await settle(t);
          expectNoCut(t, 'hoş geldiniz');
          await next(t, l.guideStart);
          final pick = find.text(
            phone
                ? (controls ? l.guidePhoneControls : l.guidePhoneControlled)
                : (controls ? l.guidePcControls : l.guidePcControlled),
          );
          await t.ensureVisible(pick);
          await t.tap(pick);
          await settle(t);
          expectNoCut(t, 'yön');
          await next(t, l.guideNext);
          for (final f in [
            l.panelScreenTab,
            l.panelFilesTab,
            l.guideFxMouse,
            l.guideFxPower,
            l.sectionNotifications,
            l.sectionBalance,
          ]) {
            final tile = find.descendant(
              of: find.byType(InkWell),
              matching: find.text(f),
            );
            await t.ensureVisible(tile.first);
            await t.tap(tile.first);
            await settle(t);
            expectNoCut(t, f);
          }
          await next(t, l.guideNext);
          expectNoCut(t, 'ilk cihaz');
        }
      });
    }
  }
}
