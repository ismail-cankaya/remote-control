// Satırlar paketin kendi widget'larıdır (ADR-0099); testler onları türünden bulur.
import 'package:digital_balance_ui/src/wheel.dart';
import 'package:digital_balance_ui/src/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart' hide ActionRow, NavRow, SoftButton, SwitchRow;

import 'fake_admin.dart';
import 'fakes.dart';

BalanceRule rule({
  int minutes = 120,
  BalanceAction action = BalanceAction.lock,
  bool skipped = false,
  bool over = false,
  Duration remaining = const Duration(minutes: 40),
}) => BalanceRule(
  id: 1,
  minutes: minutes,
  action: action,
  skipped: skipped,
  over: over,
  remaining: remaining,
);

class BalanceAdmin extends ElevatedFakeAdmin implements BalanceGateway {
  @override
  late final FakeBalance balance = FakeBalance(elevation: elevation);
}

class _Installer implements BalanceInstaller {
  _Installer(this.balance);
  final FakeBalance balance;
  BalanceSetup now = const BalanceSetup(wanted: '1.0.0');
  @override
  Future<BalanceSetup?> state() async => now;
  @override
  Future<BalanceSetupResult> install() async {
    now = const BalanceSetup(wanted: '1.0.0', installed: '1.0.0');
    balance.engine = null;
    return BalanceSetupResult.done;
  }

  @override
  Future<bool> uninstall() async => false;
}

/// Geniş yerleşimde soldan kişiyi, verildiyse üstten başlığı açar.
Future<void> go(WidgetTester t, String person, [String? tab]) async {
  await t.tap(find.text(person).first);
  await settle(t);
  if (tab == null) return;
  await t.tap(find.text(tab).first);
  await settle(t);
}

/// Açık silindirli pencerede saat ve dakikayı klavyeyle yazar.
Future<void> turn(WidgetTester t, int hours, int minutes) async {
  Future<void> type(String label, int v) async {
    final wheel = find.byWidgetPredicate((w) => w is Wheel && w.label == label);
    await t.tap(wheel);
    await settle(t);
    // Rakamlar tek değer sayılsın diye araya zaman girmez.
    for (final d in '$v'.split('')) {
      await t.sendKeyEvent(LogicalKeyboardKey(0x30 + int.parse(d)));
    }
    await settle(t);
  }

  await type('Saat', hours);
  await type('Dakika', minutes);
}

/// Saat aralığı penceresinde [label] saatini seçer.
Future<void> clock(WidgetTester t, String label, int hours, int minutes) async {
  await t.tap(find.widgetWithText(PickField, label));
  await settle(t);
  await turn(t, hours, minutes);
  await t.tap(find.text('Tamam').last);
  await settle(t);
}

void main() {
  final a = agent('pc-1');
  final texts = balanceL10nOf('tr');

  Future<FakeAgentSession> open(
    WidgetTester t, {
    FakeBalance? balance,
    bool dim = true,
    QuickApprover? approver,
  }) async {
    tall(t);
    final s = FakeAgentSession(
      capabilities: caps(
        extra: {Cap.balanceLimit, Cap.adminElevation, if (dim) Cap.balanceDim},
      ),
    );
    if (balance != null) s.balance = balance;
    await t.pumpWidget(
      app(
        DeviceHarness(a, section: DeviceSection.balance),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s]),
        approver: approver,
      ),
    );
    await settle(t);
    return s;
  }

  test('süre metinleri', () {
    String f(Duration d, {bool up = false}) =>
        balanceTime(texts, d, roundUp: up);
    expect(f(Duration.zero), '0 dk');
    expect(f(const Duration(seconds: 59)), '0 dk');
    expect(f(const Duration(seconds: 1), up: true), '1 dk');
    expect(f(const Duration(minutes: 60)), '1 sa');
    expect(f(const Duration(minutes: 80)), '1 sa 20 dk');
    expect(balanceTrayText(texts, rule()), 'Kalan süre: 40 dk');
    expect(balanceTrayText(texts, rule(over: true)), 'Bugünkü süre doldu');
    expect(
      balanceTrayText(texts, rule(over: true, skipped: true)),
      'Süre sınırı bugün uygulanmıyor',
    );
  });

  testWidgets('kullanım görünür, sınır Yönetici Modu\'yla konur', (t) async {
    final s = await open(t);
    await go(t, 'cocuk');
    expect(find.text('1 sa 20 dk kullanıldı'), findsOneWidget);
    expect(find.text('Şu an ekranda'), findsOneWidget);
    await go(t, 'yonetici', 'Süre ve saatler');
    // Tek yönetici hesabına sınır konamaz.
    expect(find.textContaining('Önce sınır konmayacak'), findsOneWidget);

    await go(t, 'cocuk', 'Süre ve saatler');
    await t.tap(find.text('Sınır koy').first);
    await settle(t);
    expect(find.text('cocuk: günlük sınır'), findsOneWidget);
    expect(find.textContaining('parolası gerekir: yonetici'), findsOneWidget);
    expect(find.textContaining('Windows yöneticisi olduğu'), findsNothing);
    await t.tap(find.text('Kaydet'));
    await settle(t);
    await t.enterText(find.byKey(const Key('elevationPassword')), 'gizli');
    await t.tap(find.text('Onayla'));
    await settle(t);
    expect(s.balance.calls.last, 'save:s-cocuk:120:lock');
    expect(find.text('Günlük sınır: 2 sa'), findsOneWidget);
    expect(find.textContaining('40 dk kaldı'), findsWidgets);
  });

  testWidgets('süre ve eylem seçilir; vazgeçilirse istek gitmez', (t) async {
    final s = await open(t);
    s.elevation.set(true);
    s.balance.set('s-cocuk', rules: [rule()]);
    await settle(t);
    await go(t, 'cocuk', 'Süre ve saatler');
    await t.tap(find.text('Değiştir'));
    await settle(t);
    await t.tap(find.byKey(const Key('balanceTime')));
    await settle(t);
    // 0 saat 0 dakika sınır olmaz: en az 1 dakika.
    await turn(t, 0, 0);
    await t.tap(find.text('Tamam'));
    await settle(t);
    expect(find.text('1 dk'), findsOneWidget);
    await t.tap(find.text('Yalnız uyar'));
    await settle(t);
    await t.tap(find.text('Kaydet'));
    await settle(t);
    expect(s.balance.calls.single, 'save:s-cocuk:1:warn');
    expect(find.textContaining('Süre doldu'), findsWidgets);
    await t.tap(find.text('Değiştir'));
    await settle(t);
    await t.tap(find.text('İptal'));
    await settle(t);
    expect(s.balance.calls, hasLength(1));
  });

  testWidgets('karart ve uyut seçilir; eski bilgisayarda görünmez', (t) async {
    final s = await open(t);
    s.elevation.set(true);
    await go(t, 'cocuk', 'Süre ve saatler');
    await t.tap(find.text('Sınır koy').first);
    await settle(t);
    await t.tap(find.text('Karart'));
    await settle(t);
    expect(find.textContaining('açık programlar kapanmaz'), findsOneWidget);
    await t.tap(find.text('Uyut'));
    await settle(t);
    expect(find.textContaining('60 saniye sonra yeniden uyur'), findsOneWidget);
    await t.tap(find.text('Kaydet'));
    await settle(t);
    expect(s.balance.calls.last, 'save:s-cocuk:120:sleep');
    expect(find.textContaining('Uyut'), findsOneWidget);
  });

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('sınır penceresi 360 dp telefonda taşmaz, yazı $scale', (
      t,
    ) async {
      final s = await open(t, balance: FakeBalance()..freeDays = const []);
      s.elevation.set(true);
      await go(t, 'cocuk', 'Süre ve saatler');
      await t.tap(find.text('Sınır koy').first);
      await settle(t);
      t.view.physicalSize = const Size(360, 640);
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await settle(t);
      // Arkadaki geniş sayfa dar pencereye sığmayabilir; sınanan pencerenin kendisidir.
      t.takeException();
      for (final x in ['Yalnız uyar', 'Kilitle', 'Karart', 'Uyut']) {
        expect(find.text(x), findsOne);
      }
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byWidgetPredicate((w) => w is SegmentedButton),
        ),
        findsNothing,
      );
      await t.ensureVisible(find.text('Hafta içi ve hafta sonu'));
      await settle(t);
      await t.tap(find.text('Hafta içi ve hafta sonu'));
      await settle(t);
      await t.ensureVisible(find.widgetWithText(PickField, 'Hafta sonu'));
      await t.tap(find.widgetWithText(PickField, 'Hafta sonu'));
      await settle(t);
      expect(find.byType(Wheel), findsNWidgets(2));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('kullanım saati silindirle seçilir', (t) async {
    final b = FakeBalance()
      ..set('s-cocuk', now: const BalanceNow(reason: BalanceReason.none));
    final s = await open(t, balance: b);
    s.elevation.set(true);
    await go(t, 'cocuk', 'Süre ve saatler');
    await t.tap(
      find.descendant(
        of: find.widgetWithText(ActionRow, 'Kullanım saati yok'),
        matching: find.text('Sınır koy'),
      ),
    );
    await settle(t);
    await t.tap(find.text('Cmt'));
    await settle(t);
    await t.tap(find.text('Saatli'));
    await settle(t);
    await t.tap(find.text('09:00–21:00'));
    await settle(t);
    await clock(t, 'Başlangıç', 7, 45);
    await clock(t, 'Bitiş', 1, 30);
    expect(find.text('Bitiş ertesi gündür.'), findsOne);
    await t.tap(find.text('Tamam'));
    await settle(t);
    await t.tap(find.byType(BackButton).last);
    await settle(t);
    // Pazar serbestken sarkmanın önemi yok, saatliyken yazılır.
    expect(find.textContaining('önceki günden'), findsNothing);
    await t.tap(find.text('Paz'));
    await settle(t);
    await t.tap(find.text('Saatli'));
    await settle(t);
    expect(find.text('Önceki günün saati 01:30 bitiyor.'), findsOne);
    await t.tap(find.byType(BackButton).last);
    await settle(t);
    expect(find.text("önceki günden 01:30'a kadar, 09:00–21:00"), findsOne);
    await t.tap(find.text('Kaydet'));
    await settle(t);
    expect(s.balance.calls.last, contains('6 07:45-01:30,7 09:00-21:00'));
  });

  testWidgets('5.1 bilgisayar yalnız uyarır ve kilitler', (t) async {
    await open(t, dim: false);
    await go(t, 'cocuk', 'Süre ve saatler');
    await t.tap(find.text('Sınır koy').first);
    await settle(t);
    expect(find.text('Kilitle'), findsOneWidget);
    expect(find.text('Karart'), findsNothing);
  });

  testWidgets('yönetici hesabı seçilince standart hesap uyarısı', (t) async {
    final b = FakeBalance()
      ..accounts = const [
        BalanceAccount(sid: 'a', name: r'EV\ali', admin: true),
        BalanceAccount(sid: 'b', name: r'EV\baba', admin: true),
      ];
    await open(t, balance: b);
    await go(t, 'ali', 'Süre ve saatler');
    await t.tap(find.text('Sınır koy').first);
    await settle(t);
    expect(find.textContaining('standart hesaba çevirin'), findsOneWidget);
    expect(find.textContaining('parolası gerekir: baba.'), findsOneWidget);
  });

  testWidgets('bugün uygulama, gün düzeltme ve kaldırma', (t) async {
    final s = await open(t);
    s.elevation.set(true);
    s.balance.set('s-cocuk', rules: [rule()], behind: true);
    await settle(t);
    await go(t, 'cocuk', 'Süre ve saatler');
    await t.tap(find.byType(Switch).last);
    await settle(t);
    expect(s.balance.calls.last, 'skip:s-cocuk:1:true');
    expect(find.textContaining('Bugün uygulanmıyor'), findsWidgets);
    s.balance.set('s-cocuk', behind: true);
    await settle(t);
    await t.tap(find.text('Özet').last);
    await settle(t);
    await t.tap(find.text('Düzelt'));
    await settle(t);
    expect(s.balance.calls.last, 'align:s-cocuk');
    expect(find.text('Düzelt'), findsNothing);
    await go(t, 'cocuk', 'Süre ve saatler');
    await t.tap(find.text('Kaldır'));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Kaldır').last);
    await settle(t);
    expect(s.balance.calls.last, 'remove:s-cocuk:1');
    expect(find.textContaining('Günlük sınır:'), findsNothing);
  });

  for (final (notice, text) in const [
    (
      LimitNotice(
        user: 'ismail',
        limited: ['kardes'],
        admins: ['yonetici', 'baba'],
      ),
      'ismail hesabında sınır yok, ama kardes hesabında süre sınırı var.',
    ),
    (
      LimitNotice(
        user: 'kardes',
        userLimited: true,
        limited: ['kardes'],
        admins: ['yonetici'],
      ),
      'Bilgisayarda açık olan kardes hesabında süre sınırı var.',
    ),
    (
      LimitNotice(limited: ['kardes'], admins: ['yonetici']),
      'kardes hesabında süre sınırı var.',
    ),
  ]) {
    testWidgets('onay kimin sınırı olduğunu yazar, hesap dolu gelir: $text', (
      t,
    ) async {
      final s = await open(t);
      s.elevation
        ..accountRequired = true
        ..notice = notice;
      s.balance.set('s-cocuk', rules: [rule()]);
      await settle(t);
      await go(t, 'cocuk', 'Süre ve saatler');
      await t.tap(find.byType(Switch).last);
      await settle(t);
      expect(
        find.text(
          '$text Bir Windows yönetici hesabıyla onaylanır. '
          'Parola saklanmaz.',
        ),
        findsOneWidget,
      );
      if (notice.admins.length > 1) {
        await t.tap(find.widgetWithText(ActionChip, 'baba'));
        await t.tap(find.widgetWithText(ActionChip, 'yonetici'));
        await t.pump();
      }
      await t.enterText(find.byKey(const Key('elevationPassword')), 'gizli');
      await t.tap(find.text('Onayla'));
      await settle(t);
      expect(s.elevation.calls.last, 'begin:yonetici:gizli');
    });
  }

  testWidgets('sınır varken hesap adı sorulur', (t) async {
    final s = await open(t);
    s.elevation
      ..accountRequired = true
      ..method = ElevationMethod.prompt;
    s.balance.set('s-cocuk', rules: [rule()]);
    await settle(t);
    await go(t, 'cocuk', 'Süre ve saatler');
    await t.tap(find.byType(Switch).last);
    await settle(t);
    final account = find.byKey(const Key('elevationAccount'));
    final pw = find.byKey(const Key('elevationPassword'));
    expect(account, findsOneWidget);
    // Hesap adı boşken gönderilmez.
    await t.enterText(pw, 'gizli');
    await t.tap(find.text('Onayla'));
    await settle(t);
    expect(s.elevation.calls.where((c) => c.startsWith('begin')), isEmpty);
    await t.enterText(account, 'cocuk');
    await t.enterText(pw, 'gizli');
    await t.tap(find.text('Onayla'));
    await settle(t);
    expect(find.textContaining('Bu hesapla açılmaz'), findsOneWidget);
    await t.enterText(account, ' yonetici ');
    await t.enterText(pw, 'gizli');
    await t.tap(find.text('Onayla'));
    await settle(t);
    expect(s.elevation.calls.last, 'begin:yonetici:gizli');
    expect(s.balance.calls.last, 'skip:s-cocuk:1:true');
  });

  testWidgets('siteye sınır: adres yazılır, tarayıcıdan ayrı kural olur', (
    t,
  ) async {
    final s = await open(t);
    s.elevation.set(true);
    s.balance
      ..sites = true
      ..set(
        's-cocuk',
        apps: const [BalanceApp(id: 'a', name: 'A')],
      );
    await settle(t);
    await go(t, 'cocuk', 'Uygulamalar');
    final pick = find.descendant(
      of: find.widgetWithText(ActionRow, 'Uygulamaya sınır koy'),
      matching: find.text('Seç'),
    );
    await t.ensureVisible(pick);
    await t.tap(pick);
    await settle(t);
    await t.enterText(
      find.widgetWithText(TextField, 'Uygulama ya da site ara'),
      'https://www.poki.com/tr',
    );
    await settle(t);
    await t.tap(find.widgetWithText(ListTile, 'poki.com'));
    await settle(t);
    await t.tap(find.text('Kaydet'));
    await settle(t);
    expect(s.balance.calls.last, 'save:s-cocuk:site:poki.com:60:lock');
  });

  group('uygulamalar', () {
    const game = BalanceApp(
      id: 'steam:1',
      name: 'Oyun',
      used: Duration(minutes: 45),
    );

    testWidgets('kullanım listelenir, dokununca sınır konur, düzenlenir', (
      t,
    ) async {
      final s = await open(t);
      s.elevation.set(true);
      s.balance.set(
        's-cocuk',
        apps: [
          game,
          for (var i = 0; i < 7; i++)
            BalanceApp(
              id: 'a$i',
              name: 'Uygulama $i',
              used: Duration(seconds: 40 - i),
            ),
        ],
      );
      await settle(t);
      await go(t, 'cocuk', 'Uygulamalar');
      expect(find.text('45 dk'), findsOneWidget);
      expect(find.text("1 dk'dan az"), findsNWidgets(4));
      await t.tap(find.text('3 uygulama daha'));
      await settle(t);
      expect(find.text("1 dk'dan az"), findsNWidgets(7));

      await t.tap(find.text('Oyun'));
      await settle(t);
      expect(find.text('Oyun: günlük sınır'), findsOneWidget);
      expect(find.textContaining('Bu uygulama öne gelince'), findsOneWidget);
      expect(find.text('Sınırı kaldır'), findsNothing);
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(s.balance.calls.last, 'save:s-cocuk:steam:1:60:lock');
      expect(
        find.text('Günlük sınır: 1 sa · 15 dk kaldı · Kilitle'),
        findsOneWidget,
      );
      expect(find.text('Oyun'), findsOneWidget, reason: 'iki kez yazılmaz');

      await t.tap(find.text('Oyun'));
      await settle(t);
      await t.tap(find.text('Bugün uygulama'));
      await settle(t);
      expect(s.balance.calls.last, 'skip:s-cocuk:1:true');
      await t.tap(find.text('Oyun'));
      await settle(t);
      await t.tap(find.text('Bugün yeniden uygula'));
      await settle(t);
      expect(s.balance.calls.last, 'skip:s-cocuk:1:false');
      await t.tap(find.text('Oyun'));
      await settle(t);
      await t.tap(find.text('Sınırı kaldır'));
      await settle(t);
      expect(find.textContaining('Oyun sınırı kaldırılsın mı'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Kaldır').last);
      await settle(t);
      expect(s.balance.calls.last, 'remove:s-cocuk:1');
    });

    testWidgets('listeden seçilir; bilgisayar tararken beklenir', (t) async {
      final s = await open(t);
      s.elevation.set(true);
      const chrome = BalanceApp(id: 'start:Chrome', name: 'Google Chrome');
      const drawing = BalanceApp(id: 'start:Cizim', name: 'Çizim');
      s.balance
        ..listed = const [BalanceAppList([], ready: false)]
        ..set('s-cocuk', apps: const []);
      await settle(t);
      await go(t, 'cocuk', 'Uygulamalar');
      await t.tap(find.text('Seç'));
      // Çubuk sürekli döner: settle bitmezdi.
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      s.balance.listed = const [
        BalanceAppList([chrome, drawing], ready: true),
      ];
      await t.pump(kAppScanInterval);
      await settle(t);
      expect(find.text('Çizim'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'chrome');
      await settle(t);
      expect(find.text('Çizim'), findsNothing);
      await t.tap(find.text('Google Chrome'));
      await settle(t);
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(s.balance.calls.last, 'save:s-cocuk:start:Chrome:60:lock');
      expect(find.text('Google Chrome'), findsOneWidget);
    });

    testWidgets('5.0 bilgisayarda uygulama bölümü yok', (t) async {
      await open(t);
      await go(t, 'cocuk');
      expect(find.text('Uygulamalar'), findsNothing);
    });

    test('tepsi: bilgisayarın sınırı, yoksa en az kalan uygulama', () {
      BalanceRule app(String name, int left, {bool skipped = false}) =>
          BalanceRule(
            id: left,
            minutes: 60,
            action: BalanceAction.lock,
            remaining: Duration(minutes: left),
            skipped: skipped,
            app: BalanceApp(id: name, name: name),
          );
      String? line(List<BalanceRule> rules) => balanceTrayLine(texts, [
        BalanceAccount(sid: 's', name: 'x', current: true, rules: rules),
      ]);
      expect(line([app('A', 30), app('B', 5)]), 'B: 5 dk kaldı');
      expect(line([app('B', 5), rule()]), 'Kalan süre: 40 dk');
      expect(line([app('B', 5, skipped: true)]), isNull);
    });
  });

  testWidgets('ek süre isteği yanıtlanır', (t) async {
    final s = await open(t);
    s.elevation.set(true);
    s.balance
      ..set('s-cocuk', rules: [rule(over: true, remaining: Duration.zero)])
      ..request('s-cocuk', 1, null);
    await settle(t);
    expect(find.text('cocuk ek süre istiyor'), findsOneWidget);
    expect(find.text('Ek süre iste'), findsNothing, reason: 'telefon istemez');
    await t.tap(find.text('Ver'));
    await settle(t);
    expect(find.text('Özel süre'), findsNothing, reason: '1.1 öncesi motor');
    await t.tap(find.bySemanticsLabel('30 dakika ver'));
    await settle(t);
    expect(s.balance.calls.last, 'answer:s-cocuk:1:9:30');
    expect(find.text('Ver'), findsNothing);
    expect(find.textContaining('cocuk: 30 dk verildi'), findsOneWidget);
    await go(t, 'cocuk', 'Süre ve saatler');
    expect(
      find.textContaining('30 dk kaldı · bugün 30 dk ek süre'),
      findsWidgets,
    );
    s.balance.request('s-cocuk', 1, null);
    await settle(t);
    await go(t, 'Herkes');
    await t.tap(find.text('Reddet'));
    await settle(t);
    expect(s.balance.calls.last, 'answer:s-cocuk:1:9:0');
  });

  test('geçerli kuralın metni', () {
    expect(
      balanceNowText(texts, const BalanceNow(reason: BalanceReason.parent), ''),
      'Ebeveyn kullanıyor, süre sayılmıyor',
    );
    String f(BalanceNow n) => balanceNowText(texts, n, '2026-01-05');
    final open = DateTime(2026, 1, 5, 21), next = DateTime(2026, 1, 7, 9, 5);
    expect(
      f(BalanceNow(reason: BalanceReason.hours, until: open)),
      'Kullanım saati bitişi 21:00',
    );
    expect(
      f(BalanceNow(reason: BalanceReason.hours, over: true, until: next)),
      'Kullanım saati dışında, başlangıç Çar 09:05',
    );
    const left = Duration(minutes: 5);
    expect(
      f(const BalanceNow(reason: BalanceReason.limit, remaining: left)),
      'Günlük sınır: 5 dk kaldı',
    );
    expect(
      f(const BalanceNow(reason: BalanceReason.limit, app: 'Oyun', over: true)),
      'Oyun sınırı: Süre doldu',
    );
    expect(
      f(const BalanceNow(reason: BalanceReason.exempt, app: 'Word')),
      'Word sınıra sayılmıyor',
    );
    expect(
      f(const BalanceNow(reason: BalanceReason.dayOff)),
      'Bugün sınır uygulanmıyor',
    );
    expect(
      f(const BalanceNow(reason: BalanceReason.skipped)),
      'Sınır bugünlük durduruldu',
    );
    expect(
      f(const BalanceNow(reason: BalanceReason.none)),
      'Sınır uygulanmıyor',
    );
  });

  testWidgets('kullanım saati eklenir, değişir, durdurulur, kalkar', (t) async {
    final s = await open(t);
    s.elevation.set(true);
    await go(t, 'cocuk', 'Süre ve saatler');
    expect(find.text('Kullanım saati yok'), findsNothing, reason: '5.4 öncesi');
    s.balance.set('s-cocuk', now: const BalanceNow(reason: BalanceReason.none));
    await settle(t);
    Finder button(String row) => find.descendant(
      of: find.ancestor(of: find.text(row), matching: find.byType(ActionRow)),
      matching: find.byType(SoftButton),
    );
    await t.tap(button('Kullanım saati yok'));
    await settle(t);
    expect(find.text('Serbest'), findsNWidgets(7));
    expect(find.text('Kaydet'), findsNothing, reason: 'değişiklik yok');

    // Pazartesi iki aralık alır, kesişenler birleşir.
    await t.tap(find.text('Pzt'));
    await settle(t);
    expect(find.text('Pazartesi'), findsOne);
    expect(find.text('Kapalı'), findsNothing, reason: 'motor eski');
    await t.tap(find.text('Saatli'));
    await settle(t);
    expect(find.text('09:00–21:00'), findsOne);
    await t.tap(find.text('09:00–21:00'));
    await settle(t);
    await clock(t, 'Bitiş', 12, 0);
    await t.tap(find.text('Tamam'));
    await settle(t);
    Future<void> add(int from, int to) async {
      await t.tap(find.text('Saat aralığı ekle'));
      await settle(t);
      await clock(t, 'Başlangıç', from, 0);
      await clock(t, 'Bitiş', to, 0);
      await t.tap(find.text('Tamam'));
      await settle(t);
    }

    await add(15, 18);
    await add(17, 20);
    expect(find.text('09:00–12:00'), findsOne);
    expect(find.text('15:00–20:00'), findsOne);
    await t.tap(find.byTooltip('Saat aralığını sil').first);
    await settle(t);
    expect(find.text('09:00–12:00'), findsNothing);
    await t.tap(find.text('Geri al'));
    await settle(t);
    expect(find.text('09:00–12:00'), findsOne);

    await t.tap(find.text('Başka günlere kopyala'));
    await settle(t);
    await t.tap(find.text('Hafta içi'));
    await t.pump();
    await t.tap(find.text('Paz'));
    await t.pump();
    await t.tap(find.text('Kopyala'));
    await settle(t);
    await t.tap(find.byType(BackButton).last);
    await settle(t);
    expect(find.text('09:00–12:00, 15:00–20:00'), findsNWidgets(6));
    expect(find.text('Serbest'), findsOne);
    expect(s.balance.calls, isEmpty);
    await t.tap(find.text('Kaydet'));
    await settle(t);
    expect(
      s.balance.calls.last,
      'hours:s-cocuk:123457 09:00-12:00,123457 15:00-20:00:lock',
    );

    await t.tap(button('Kullanım saatleri'));
    await settle(t);
    await t.tap(find.text('Bugün uygulama'));
    await settle(t);
    expect(s.balance.calls.last, 'skip:s-cocuk:50:true');
    await t.tap(find.text('Hepsi serbest'));
    await settle(t);
    await t.tap(find.text('Kaydet'));
    await settle(t);
    await t.tap(find.text('Kaldır').last);
    await settle(t);
    expect(s.balance.calls.last, 'remove:s-cocuk:50');
    expect(find.text('Kullanım saati yok'), findsOneWidget);
  });

  testWidgets('bir gün tamamen kapatılır, bütün hafta kapatılamaz', (t) async {
    final s = await open(
      t,
      balance: FakeBalance()
        ..hoursMax = 60
        ..set('s-cocuk', now: const BalanceNow(reason: BalanceReason.none)),
    );
    s.elevation.set(true);
    await go(t, 'cocuk', 'Süre ve saatler');
    await t.tap(
      find.descendant(
        of: find.widgetWithText(ActionRow, 'Kullanım saati yok'),
        matching: find.byType(SoftButton),
      ),
    );
    await settle(t);
    await t.tap(find.text('Okul düzeni'));
    await settle(t);
    await t.tap(find.text('Paz'));
    await settle(t);
    await t.tap(find.text('Kapalı'));
    await settle(t);
    expect(find.text('Bu gün hiç kullanılamaz.'), findsOne);
    await t.tap(find.text('Başka günlere kopyala'));
    await settle(t);
    await t.tap(find.text('Hepsi'));
    await t.pump();
    await t.tap(find.text('Kopyala'));
    await settle(t);
    await t.tap(find.byType(BackButton).last);
    await settle(t);
    expect(find.text('Kapalı'), findsNWidgets(7));
    expect(find.text('En az bir gün açık olmalı.'), findsOne);
    await t.tap(find.text('Kaydet'));
    await settle(t);
    expect(s.balance.calls, isEmpty);

    await t.tap(find.text('Geri al'));
    await settle(t);
    await t.tap(find.text('Kaydet'));
    await settle(t);
    expect(
      s.balance.calls.last,
      'hours:s-cocuk:1234 09:00-20:30,56 09:00-22:00:lock:7',
    );
    expect(find.textContaining('Paz kapalı'), findsOne);
  });

  testWidgets('kaydedilmemiş saatler sorulmadan silinmez', (t) async {
    final s = await open(
      t,
      balance: FakeBalance()
        ..set('s-cocuk', now: const BalanceNow(reason: BalanceReason.none)),
    );
    s.elevation.set(true);
    await go(t, 'cocuk', 'Süre ve saatler');
    await t.tap(
      find.descendant(
        of: find.widgetWithText(ActionRow, 'Kullanım saati yok'),
        matching: find.byType(SoftButton),
      ),
    );
    await settle(t);
    await t.tap(find.text('Okul düzeni'));
    await settle(t);
    await t.tap(find.byType(BackButton).last);
    await settle(t);
    expect(find.text('Kaydetmeden çıkılsın mı?'), findsOne);
    await t.tap(find.text('Vazgeç').last);
    await settle(t);
    expect(find.text('09:00–20:30'), findsNWidgets(5));
    await t.tap(find.byType(BackButton).last);
    await settle(t);
    await t.tap(find.text('Çık'));
    await settle(t);
    expect(find.text('Kullanım saati yok'), findsOne);
    expect(s.balance.calls, isEmpty);
  });

  testWidgets('uygulanmayan günler ve geçerli kural satırı', (t) async {
    final s = await open(t);
    s.elevation.set(true);
    s.balance.set(
      's-cocuk',
      rules: [rule()],
      now: const BalanceNow(
        reason: BalanceReason.limit,
        rule: 1,
        remaining: Duration(minutes: 40),
      ),
    );
    await settle(t);
    await go(t, 'cocuk');
    expect(
      find.text('Şu an geçerli: Günlük sınır: 40 dk kaldı'),
      findsOneWidget,
    );
    await go(t, 'cocuk', 'Süre ve saatler');
    await t.tap(find.text('Değiştir'));
    await settle(t);
    await t.tap(find.text('Cmt'));
    await t.tap(find.text('Paz'));
    await settle(t);
    await t.tap(find.text('Kaydet'));
    await settle(t);
    expect(s.balance.calls.last, 'save:s-cocuk:120:lock:67');
    expect(find.textContaining('Cmt, Paz uygulanmaz'), findsOneWidget);
  });

  testWidgets('sınıra sayılmayan uygulama eklenir ve çıkarılır', (t) async {
    final s = await open(t);
    s.elevation.set(true);
    s.balance
      ..listed = [
        const BalanceAppList([
          BalanceApp(id: 'start:word', name: 'Word'),
        ], ready: true),
      ]
      ..set(
        's-cocuk',
        apps: const [],
        now: const BalanceNow(reason: BalanceReason.none),
      );
    await settle(t);
    await go(t, 'cocuk', 'Uygulamalar');
    await t.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('Sınıra sayılmayan uygulama'),
          matching: find.byType(ActionRow),
        ),
        matching: find.byType(SoftButton),
      ),
    );
    await settle(t);
    await t.tap(find.text('Word'));
    await settle(t);
    expect(s.balance.calls.last, 'exempt:s-cocuk:start:word:true');
    await t.tap(find.text('Çıkar'));
    await settle(t);
    expect(s.balance.calls.last, 'exempt:s-cocuk:start:word:false');
  });

  test('tepsi satırı uygulanan kuralı izler', () {
    final hours = BalanceRule(
      id: 50,
      minutes: 0,
      action: BalanceAction.lock,
      windows: const [
        BalanceWindow(days: [1], from: '09:00', to: '21:00'),
      ],
      over: true,
      until: DateTime(2026, 1, 6, 9),
    );
    String? line(BalanceNow? now) => balanceTrayLine(texts, [
      BalanceAccount(
        sid: 's',
        name: 'x',
        current: true,
        day: '2026-01-05',
        rules: [rule()],
        hours: hours,
        now: now,
      ),
    ]);
    expect(line(null), 'Kalan süre: 40 dk');
    expect(
      line(const BalanceNow(reason: BalanceReason.hours, rule: 50)),
      'Kullanım saati dışında, başlangıç Sal 09:00',
    );
  });

  group('günlere göre süre (5.6.3)', () {
    /// [hours] null: "Sınır yok".
    Future<void> choose(WidgetTester t, String label, int? hours) async {
      await t.tap(find.widgetWithText(PickField, label));
      await settle(t);
      if (hours == null) {
        await t.tap(find.widgetWithText(SoftButton, 'Sınır yok'));
      } else {
        await turn(t, hours, 0);
        await t.tap(find.text('Tamam'));
      }
      await settle(t);
    }

    testWidgets('hafta içi ve hafta sonu ayrı süre alır', (t) async {
      final s = await open(t, balance: FakeBalance()..freeDays = const []);
      await go(t, 'cocuk', 'Süre ve saatler');
      await t.tap(find.text('Sınır koy').first);
      await settle(t);
      expect(find.text('Sınırın uygulanmadığı günler'), findsNothing);
      await t.tap(find.text('Hafta içi ve hafta sonu'));
      await settle(t);
      await choose(t, 'Hafta içi', 1);
      await choose(t, 'Hafta sonu', null);
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(
        s.balance.calls.last,
        'save:s-cocuk:60:lock:67:60,60,60,60,60,0,0',
      );
      // Yeniden açınca aynı seçim gelir; her güne ayrı da konabilir.
      expect(find.textContaining('Hafta içi: 1 sa'), findsOneWidget);
      await t.tap(find.text('Değiştir').first);
      await settle(t);
      expect(find.text('Hafta sonu'), findsWidgets);
      await t.tap(find.text('Her güne ayrı'));
      await settle(t);
      await choose(t, 'Paz', 2);
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(
        s.balance.calls.last,
        'save:s-cocuk:60:lock:6:60,60,60,60,60,0,120',
      );
    });

    testWidgets('hiçbir güne süre verilmezse kaydedilmez', (t) async {
      final s = await open(t, balance: FakeBalance()..freeDays = const []);
      await go(t, 'cocuk', 'Süre ve saatler');
      await t.tap(find.text('Sınır koy').first);
      await settle(t);
      await t.tap(find.text('Hafta içi ve hafta sonu'));
      await settle(t);
      await choose(t, 'Hafta içi', null);
      await choose(t, 'Hafta sonu', null);
      expect(find.text('En az bir güne süre verin'), findsOneWidget);
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(s.balance.calls, isEmpty);
    });

    testWidgets('okul gecesi düzeni saatleri doldurur', (t) async {
      final b = FakeBalance()
        ..freeDays = const []
        ..set('s-cocuk', now: const BalanceNow(reason: BalanceReason.none));
      final s = await open(t, balance: b);
      await go(t, 'cocuk', 'Süre ve saatler');
      await t.tap(
        find
            .descendant(
              of: find.ancestor(
                of: find.text('Kullanım saati yok'),
                matching: find.byType(ActionRow),
              ),
              matching: find.text('Sınır koy'),
            )
            .first,
      );
      await settle(t);
      await t.tap(find.text('Okul düzeni'));
      await settle(t);
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(
        s.balance.calls.last,
        'hours:s-cocuk:12347 09:00-20:30,56 09:00-22:00:lock',
      );
    });

    testWidgets('tatil eklenir ve kaldırılır', (t) async {
      final today = DateTime.now();
      final day = DateTime(today.year, today.month, today.day);
      final b = FakeBalance()
        ..freeDays = [BalanceHoliday(day, day)]
        ..set('s-cocuk', rules: [rule()]);
      final s = await open(t, balance: b);
      await go(t, 'Genel ayarlar');
      await t.tap(find.text('Tatiller'));
      await settle(t);
      await t.ensureVisible(find.text('Tatil ekle'));
      await settle(t);
      await t.tap(
        find.descendant(
          of: find.widgetWithText(ActionRow, 'Tatil ekle'),
          matching: find.text('Seç'),
        ),
      );
      await settle(t);
      // Bugün zaten tatil: aynı gün ikinci kez eklenmez.
      await t.tap(find.widgetWithText(PickField, 'İlk gün'));
      await settle(t);
      await t.tap(find.text('Tamam'));
      await settle(t);
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(find.textContaining('çakışıyor'), findsOneWidget);
      expect(s.balance.calls, isEmpty);
      final row = find.ancestor(
        of: find.textContaining('${day.day} '),
        matching: find.byType(ActionRow),
      );
      await t.tap(
        find.descendant(of: row.first, matching: find.text('Kaldır')),
      );
      await settle(t);
      expect(s.balance.calls.last, 'holidays:');
      expect(s.balance.freeDays, isEmpty);
    });
  });

  group('hızlı işlemler (5.6.7)', () {
    FakeBalance balance() => FakeBalance()
      ..key = false
      ..parent = const BalanceParent(set: true)
      ..set('s-cocuk', rules: [rule()]);

    testWidgets('her seferinde şifre sorar', (t) async {
      final b = balance();
      await open(t, balance: b);
      expect(find.text('Parmak iziyle onayla'), findsNothing);
      await go(t, 'cocuk');
      await t.tap(find.text('Şimdi kilitle').last);
      await settle(t);
      await t.enterText(find.byKey(const Key('secretProof')), 'yanlis');
      await t.tap(find.text('Onayla'));
      await settle(t);
      expect(find.textContaining('4'), findsWidgets);
      await t.enterText(
        find.byKey(const Key('secretProof')),
        FakeElevation.password,
      );
      await t.tap(find.text('Onayla'));
      await settle(t);
      expect(
        b.calls.last,
        'quick:pause:s-cocuk:0:null:null:${FakeElevation.password}',
      );
      expect(find.text('Kilitli'), findsWidgets);
      await t.tap(find.text('Devam et'));
      await settle(t);
      expect(find.byKey(const Key('secretProof')), findsOne);
    });

    testWidgets('parmak izi açılır, imzalanır; geçersizse şifre', (t) async {
      final b = balance();
      final f = FakeApprover();
      await open(t, balance: b, approver: f);
      await go(t, 'Genel ayarlar');
      await t.tap(find.widgetWithText(SwitchRow, 'Parmak iziyle onayla'));
      await settle(t);
      expect(b.calls, ['quickKey:QUJD']);
      await go(t, 'cocuk');
      // Tek dokunuşla 15 dakika; başkası pencereden seçilir.
      await t.tap(find.text('15 dk ver'));
      await settle(t);
      expect(f.signed.single, endsWith('\nn1\ngive\ns-cocuk\n0\n15'));
      await t.tap(find.text('Başka süre ver'));
      await settle(t);
      await t.tap(find.bySemanticsLabel('30 dakika ver'));
      await settle(t);
      expect(f.signed.last, endsWith('\nn1\ngive\ns-cocuk\n0\n30'));
      expect(b.calls.last, 'quick:give:s-cocuk:30:imza:null:null');
      b.quickError = const RcRemoteException('permission_denied', 'x', {
        'reason': 'bad_signature',
      });
      await t.tap(find.text('Şimdi kilitle').last);
      await settle(t);
      expect(find.byKey(const Key('secretProof')), findsOne);
      await t.tap(find.text('İptal'));
      await settle(t);
      await go(t, 'Genel ayarlar');
      await t.tap(find.widgetWithText(SwitchRow, 'Parmak iziyle onayla'));
      await settle(t);
      expect(b.calls.last, 'quickKey:');
      expect(f.keys, isEmpty);
    });
  });

  testWidgets('izinli ve engelli uygulamalar (5.6.8)', (t) async {
    final b = FakeBalance()
      ..set(
        's-cocuk',
        gate: const BalanceGate(requests: []),
        apps: [const BalanceApp(id: 'o', name: 'Oyun')],
      );
    await open(t, balance: b);
    await go(t, 'cocuk', 'Uygulamalar');
    await t.tap(find.text('Engelle'));
    await settle(t);
    expect(b.calls.last, 'gateApp:s-cocuk:o:block');
    await t.tap(find.text('Yalnız izin verdiklerim açılır'));
    await settle(t);
    expect(b.calls.last, 'gate:s-cocuk:allow');
    expect(find.text('Uygulamaya izin ver'), findsOne);
    await t.tap(find.widgetWithText(ActionRow, 'Ad o'));
    await t.tap(find.text('Kaldır').last);
    await settle(t);
    expect(b.calls.last, 'gateApp:s-cocuk:o:null');
  });

  testWidgets('yeni uygulama isteği yanıtlanır (5.6.9)', (t) async {
    final b = FakeBalance()
      ..set(
        's-cocuk',
        apps: [const BalanceApp(id: 'e', name: 'Eski')],
        gate: const BalanceGate(
          mode: BalanceGateMode.approve,
          requests: [
            BalanceAppRequest(
              id: 9,
              app: BalanceApp(id: 'o', name: 'Oyun'),
            ),
          ],
        ),
      );
    await open(t, balance: b);
    expect(find.text('cocuk, Oyun için izin istiyor'), findsOne);
    await t.tap(find.text('İzin ver'));
    await settle(t);
    expect(b.calls.last, 'appAnswer:s-cocuk:9:true');
    expect(find.text('cocuk, Oyun için izin istiyor'), findsNothing);
  });

  testWidgets('kategoriler (5.6.10)', (t) async {
    final b = FakeBalance()
      ..categorized = []
      ..set(
        's-cocuk',
        apps: [
          const BalanceApp(
            id: 'steam:1',
            name: 'Yarış',
            category: BalanceCategory.game,
          ),
        ],
        rules: [
          const BalanceRule(
            id: 4,
            minutes: 60,
            action: BalanceAction.warn,
            app: BalanceApp(id: 'cat:game', name: 'Oyunlar'),
            category: BalanceCategory.game,
            used: Duration(minutes: 25),
          ),
        ],
      );
    await open(t, balance: b);
    await go(t, 'cocuk', 'Uygulamalar');
    expect(find.textContaining('Ortak süre'), findsOne);
    expect(find.text('25 dk'), findsOne);
    await t.ensureVisible(find.text('Kategoriye sınır koy'));
    await t.tap(
      find.descendant(
        of: find.widgetWithText(ActionRow, 'Kategoriye sınır koy'),
        matching: find.text('Seç'),
      ),
    );
    await settle(t);
    await t.tap(find.text('Video'));
    await settle(t);
    expect(find.textContaining('Video'), findsWidgets);
    await t.tap(find.text('Kaydet'));
    await settle(t);
    expect(b.calls.last, startsWith('save:s-cocuk:cat:video:60'));

    await go(t, 'Genel ayarlar');
    await t.tap(find.text('Uygulama kategorileri'));
    await settle(t);
    await t.tap(find.text('Yarış'));
    await settle(t);
    expect(find.text('Kendiliğinden seçilsin'), findsNothing);
    await t.tap(find.text('Ders'));
    await settle(t);
    expect(b.calls.last, 'category:steam:1:study:false');
    expect(find.text('Elle seçildi'), findsOne);
    await t.tap(find.text('Ad steam:1'));
    await settle(t);
    await t.tap(find.text('Kendiliğinden seçilsin'));
    await settle(t);
    expect(b.calls.last, 'category:steam:1:null:true');
  });

  testWidgets('ödev saati (5.6.11)', (t) async {
    final b = FakeBalance()
      ..set(
        's-cocuk',
        apps: [const BalanceApp(id: 'o', name: 'Oyun')],
        homework: const BalanceHomework(),
      );
    await open(t, balance: b);
    Future<void> tap(String label) async {
      final row = find.widgetWithText(ActionRow, 'Ödev saati');
      await t.ensureVisible(row);
      await t.tap(find.descendant(of: row, matching: find.text(label)));
      await settle(t);
    }

    await go(t, 'cocuk', 'Süre ve saatler');
    await tap('Sınır koy');
    expect(find.textContaining('Ders kategorisindeki'), findsOne);
    expect(find.text('Ödev yok'), findsNWidgets(7));
    expect(find.text('Bugün uygulama'), findsNothing);
    await t.tap(find.text('Pzt'));
    await settle(t);
    expect(find.text('Bu gün ödev saati yok.'), findsOne);
    await t.tap(find.text('Saatli'));
    await settle(t);
    await t.tap(find.text('Başka günlere kopyala'));
    await settle(t);
    await t.tap(find.text('Hafta içi'));
    await t.pump();
    await t.tap(find.text('Kopyala'));
    await settle(t);
    await t.tap(find.byType(BackButton).last);
    await settle(t);
    await t.tap(find.text('Kaydet'));
    await settle(t);
    expect(b.calls.last, 'homework:s-cocuk:12345 17:00-18:00');
    await tap('Değiştir');
    await t.tap(find.text('Bugün uygulama'));
    await settle(t);
    expect(b.calls.last, 'homeworkSkip:s-cocuk:true');
    await t.tap(find.text('Hepsini kaldır'));
    await settle(t);
    await t.tap(find.text('Kaydet'));
    await settle(t);
    expect(b.calls.last, 'homework:s-cocuk:');
  });

  testWidgets('haftalık özet (5.6.12)', (t) async {
    BalanceWeek week(int first, int minutes, {Duration off = Duration.zero}) =>
        BalanceWeek(
          weeksBack: 1,
          previous: const Duration(hours: 3),
          apps: const [
            BalanceApp(id: 'o', name: 'Oyun', used: Duration(minutes: 50)),
          ],
          categories: const {BalanceCategory.game: Duration(minutes: 50)},
          days: [
            for (var i = 0; i < 7; i++)
              BalanceDay(
                day: DateTime(2027, 1, first + i),
                used: Duration(minutes: minutes),
                extra: Duration(minutes: i == 6 ? 15 : 0),
                off: i == 5 ? off : Duration.zero,
              ),
          ],
        );
    final b = FakeBalance()
      ..weeks = [week(11, 60, off: const Duration(minutes: 40)), week(4, 0)]
      ..set(
        's-cocuk',
        apps: [const BalanceApp(id: 'o', name: 'Oyun')],
      );
    await open(t, balance: b);
    await go(t, 'cocuk');
    await t.ensureVisible(find.text('Haftalık ayrıntılar'));
    await t.tap(find.text('Haftalık ayrıntılar'));
    await settle(t);
    expect(b.calls.last, 'week:s-cocuk:0');
    expect(find.text('7 sa'), findsOne);
    expect(find.text('Kayıt eksik: hizmet 40 dk kapalıydı'), findsOne);
    expect(find.text('15 dk ek süre'), findsOne);
    expect(find.text('40 dk kayıt yok'), findsOne);
    await t.tap(find.byTooltip('Önceki hafta'));
    await settle(t);
    expect(b.calls.last, 'week:s-cocuk:1');
    expect(find.textContaining('Kayıt eksik'), findsNothing);
  });

  testWidgets('mola ve göz dinlendirme (5.6.13)', (t) async {
    final b = FakeBalance()
      ..set(
        's-cocuk',
        apps: [const BalanceApp(id: 'o', name: 'Oyun')],
        breaks: const BalanceBreaks(),
      );
    await open(t, balance: b);
    Future<void> tap(String label) async {
      final row = find.widgetWithText(ActionRow, 'Mola ve göz dinlendirme');
      await t.ensureVisible(row);
      await t.tap(find.descendant(of: row, matching: find.text(label)));
      await settle(t);
    }

    await go(t, 'cocuk', 'Süre ve saatler');
    await tap('Ayarla');
    expect(find.text('Zorunlu mola'), findsNothing);
    await t.tap(find.text('Göz dinlendirme hatırlatması'));
    await t.tap(find.text('45 dk'));
    await settle(t);
    await t.tap(find.text('10 dk'));
    await t.tap(find.text('Zorunlu mola'));
    await t.tap(find.text('Kaydet'));
    await settle(t);
    expect(b.calls.last, 'breaks:s-cocuk:true,45,10,true');
    expect(
      find.text('45 dakikada bir 10 dk zorunlu mola · göz dinlendirme'),
      findsOne,
    );
    await tap('Değiştir');
    await t.tap(find.text('Mola yok'));
    await settle(t);
    await t.tap(find.text('Kaydet'));
    await settle(t);
    expect(b.calls.last, 'breaks:s-cocuk:true,0,0,false');
  });

  testWidgets('görevler ve kazanılan süre (5.6.14)', (t) async {
    final b = FakeBalance()
      ..set(
        's-cocuk',
        rules: const [],
        tasks: const [],
        apps: [const BalanceApp(id: 'o', name: 'Oyun')],
      );
    await open(t, balance: b);
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await t.tap(f);
      await settle(t);
    }

    await go(t, 'cocuk', 'Görevler');
    expect(
      find.text('Önce günlük süre koyun, kazanılan süre ona eklenir'),
      findsWidgets,
    );
    b.set('s-cocuk', rules: [rule()]);
    await settle(t);
    await tap(find.text('Ekle'));
    await t.enterText(find.byType(TextField), ' Kitap oku ');
    await settle(t);
    await tap(find.text('20 dk'));
    await tap(find.text('Kaydet'));
    expect(b.calls.last, 'taskSave:s-cocuk:0:Kitap oku:20:true:null');
    // Çocuk bitirdi: hem sayfada hem hesabın başında yanıtlanır.
    b.set(
      's-cocuk',
      tasks: const [
        BalanceTask(
          id: 5,
          name: 'Kitap oku',
          minutes: 20,
          state: BalanceTaskState.waiting,
        ),
      ],
    );
    await settle(t);
    expect(find.text('Henüz yapılmadı'), findsOne);
    await go(t, 'Herkes');
    expect(find.text('cocuk görevini bitirdi: Kitap oku'), findsOne);
    await tap(find.text('Onayla, 20 dk ver'));
    expect(b.calls.last, 'taskAnswer:s-cocuk:5:true');
  });

  testWidgets('koruma rehberi açık kapıları yazar (5.6.6)', (t) async {
    final b = FakeBalance()..set('s-cocuk', rules: [rule()]);
    await open(t, balance: b);
    await go(t, 'Genel ayarlar');
    expect(find.text('Koruma'), findsNothing, reason: 'eski bilgisayar');
    b
      ..doors = const [
        BalanceDoor('admin', 'cocuk'),
        BalanceDoor('uac'),
        BalanceDoor('yeni-tur'),
      ]
      ..set('s-cocuk');
    await settle(t);
    await t.tap(find.text('Koruma'));
    await settle(t);
    expect(find.text('cocuk hesabı Windows yöneticisi'), findsOne);
    expect(find.text('Windows izni şifre sormuyor'), findsOne);
    expect(find.byIcon(Icons.meeting_room_outlined), findsNWidgets(2));
    await t.tap(find.text('Windows izni şifre sorsun'));
    await settle(t);
    expect(find.textContaining('ConsentPromptBehaviorAdmin'), findsOne);
  });

  group('çocuk profilleri (5.6.4)', () {
    testWidgets('eklenir, öneri uygulanır, hesaba bağlanır, silinir', (
      t,
    ) async {
      final b = FakeBalance();
      await open(t, balance: b);
      expect(find.text('Kişi ekle'), findsNothing, reason: 'eski bilgisayar');
      b
        ..set('s-cocuk', profile: '')
        ..set('s-yonetici', profile: '');
      await settle(t);
      await t.tap(find.text('Kişi ekle'));
      await settle(t);
      await t.enterText(find.byType(TextField), 'Ayşe');
      await t.pump();
      await t.tap(find.text('5-7'));
      await t.pump();
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(b.calls, [
        'kid:null:Ayşe:5-7',
        'save:child:2:60:dim:60,60,60,60,60,90,90',
      ]);
      await go(t, 'Ayşe', 'Profil');
      expect(find.text('Ayşe, 5-7 yaş'), findsOneWidget);
      await t.tap(find.text('Göster'));
      await settle(t);
      expect(find.textContaining('Hafta sonu günde 1 sa 30 dk'), findsOne);
      expect(
        find.textContaining('istediğiniz gibi düzenleyebilirsiniz'),
        findsOne,
      );
      await t.tap(find.text('Uygula'));
      await settle(t);
      expect(b.calls.skip(2), [
        'save:child:2:60:dim:60,60,60,60,60,90,90',
        'hours:child:2:12347 08:00-19:30,56 08:00-20:00:dim',
      ]);
      await go(t, 'cocuk', 'Profil');
      final row = find.widgetWithText(ActionRow, 'Hesabı kullanan kişi');
      await t.tap(find.descendant(of: row.first, matching: find.text('Seç')));
      await settle(t);
      await t.tap(find.widgetWithText(SimpleDialogOption, 'Ayşe'));
      await settle(t);
      expect(b.calls.last, 'adopt:s-cocuk:child:2');
      expect(find.textContaining('Ayşe. Onun süresi işler'), findsOne);
      await go(t, 'Ayşe', 'Profil');
      await t.tap(find.text('Sil'));
      await settle(t);
      await t.tap(find.text('Sil').last);
      await settle(t);
      expect(b.calls.last, 'removeKid:child:2');
    });

    testWidgets('sınırı olan hesap denetlenenlerde; kişiye çevrilince geçer', (
      t,
    ) async {
      final b = FakeBalance()..set('s-cocuk', rules: [rule()], profile: '');
      await open(t, balance: b);
      expect(find.text('Denetlediklerim'), findsOne);
      expect(find.text('Windows hesapları'), findsOne);
      await t.tap(find.text('Kişi ekle'));
      await settle(t);
      await t.tap(find.widgetWithText(ChoiceChip, 'cocuk'));
      await t.pump();
      // Hesabın kendi sınırı geçer, yaşa göre süre sorulmaz.
      expect(find.textContaining('bugünkü süresi ve kaydı kişiye'), findsOne);
      expect(find.textContaining('kilitlenmez, kararır'), findsOne);
      await t.tap(find.text('8-12'));
      await t.pump();
      expect(find.text('Okul günü'), findsNothing);
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(b.calls, ['adopt:s-cocuk:cocuk:8-12']);
      final kid = b.accounts.singleWhere((a) => a.kid);
      expect((kid.name, kid.limit!.minutes), ('cocuk', 120));
    });

    testWidgets('yaş süreyi önerir, değiştirilebilir; yaşsız sınır konmaz', (
      t,
    ) async {
      final b = FakeBalance()
        ..set('s-cocuk', profile: '')
        ..set('s-yonetici', profile: '');
      await open(t, balance: b);
      for (final (age, school, free) in const [
        ('2-4', '30 dk', '1 sa'),
        ('5-7', '1 sa', '1 sa 30 dk'),
        ('8-12', '1 sa 30 dk', '2 sa'),
        ('13-17', '2 sa', '3 sa'),
      ]) {
        await t.tap(find.text('Kişi ekle'));
        await settle(t);
        await t.tap(find.text(age));
        await t.pump();
        for (final (label, time) in [
          ('Okul günü', school),
          ('Hafta sonu', free),
        ]) {
          final f = t.widget<DurationField>(
            find.byWidgetPredicate(
              (w) => w is DurationField && w.label == label,
            ),
          );
          expect(balanceTime(texts, Duration(minutes: f.minutes)), time);
        }
        await t.tap(find.text('Vazgeç'));
        await settle(t);
      }
      await t.tap(find.text('Kişi ekle'));
      await settle(t);
      await t.enterText(find.byType(TextField), 'Can');
      await t.pump();
      expect(find.textContaining('sınır konmaz'), findsOne);
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(b.calls, ['kid:null:Can:']);
    });

    testWidgets('eski motorda sınırı olan hesap bağlanmaz, nedeni yazar', (
      t,
    ) async {
      final b = FakeBalance()
        ..canAdopt = false
        ..set('s-cocuk', rules: [rule()], profile: '');
      await open(t, balance: b);
      await t.tap(find.text('Kişi ekle'));
      await settle(t);
      expect(find.widgetWithText(ChoiceChip, 'cocuk'), findsNothing);
      expect(find.textContaining('Dijital dengeyi güncelleyin'), findsOne);
    });

    testWidgets('kullanım saatinde kilit ve uyku seçilemez', (t) async {
      final b = FakeBalance();
      await b.kid(null, 'Ayşe', '');
      b.accounts = [
        for (final a in b.accounts)
          if (a.kid || a.admin) a,
      ];
      final s = await open(t, balance: b);
      s.elevation.set(true);
      await settle(t);
      await go(t, 'Ayşe', 'Süre ve saatler');
      final row = find.widgetWithText(ActionRow, 'Kullanım saati yok');
      await t.tap(
        find.descendant(of: row.last, matching: find.text('Sınır koy')),
      );
      await settle(t);
      final choice = t.widget<ChoiceButtons<BalanceAction>>(
        find.byType(ChoiceButtons<BalanceAction>),
      );
      expect(choice.options.keys, [BalanceAction.warn, BalanceAction.dim]);
    });

    testWidgets('birden çok çocukta kimin kullandığı sorulur', (t) async {
      final b = FakeBalance();
      await b.kid(null, 'Ayşe', '');
      await b.kid(null, 'Ali', '');
      b.set(
        's-cocuk',
        shared: true,
        child: BalanceChild.off,
        profile: '',
        now: const BalanceNow(reason: BalanceReason.parent),
      );
      b.calls.clear();
      await open(t, balance: b);
      await go(t, 'cocuk');
      await t.tap(find.text('Birine ver'));
      await settle(t);
      expect(b.calls, isEmpty);
      await t.tap(find.widgetWithText(NavRow, 'Ali'));
      await settle(t);
      expect(b.calls, ['child:s-cocuk:true:child:3']);
    });

    test('tepsi çocuğun süresini gösterir', () {
      final accounts = [
        BalanceAccount(
          sid: 's',
          name: r'EV\baba',
          current: true,
          shared: true,
          child: BalanceChild.on,
          profile: 'child:1',
          rules: [rule(minutes: 5)],
        ),
        BalanceAccount(
          sid: 'child:1',
          name: 'Ayşe',
          kid: true,
          current: true,
          rules: [rule()],
        ),
      ];
      expect(balanceTrayRule(accounts)!.minutes, 120);
      expect(balanceTrayChild(accounts)!.sid, 's');
      expect(balanceTrayLine(texts, accounts), 'Kalan süre: 40 dk');
    });
  });

  group('ortak hesap (5.6.1)', () {
    FakeBalance only({BalanceParent? parent = const BalanceParent()}) =>
        FakeBalance()
          ..parent = parent
          ..accounts = const [
            BalanceAccount(
              sid: 's-ben',
              name: r'EV\ismail',
              admin: true,
              current: true,
              day: '2026-01-05',
              used: Duration(minutes: 80),
              apps: [BalanceApp(id: 'start:x', name: 'Oyun')],
            ),
          ];

    testWidgets('tek yöneticide neden yazar, ortak yapınca sınır konur', (
      t,
    ) async {
      final s = await open(t, balance: only());
      await go(t, 'ismail', 'Süre ve saatler');
      await t.tap(find.text('Sınır koy').first);
      await settle(t);
      expect(find.textContaining('tek yönetici hesabı'), findsOneWidget);
      await t.tap(find.text('Ortak hesap yap'));
      await settle(t);
      // Hesap adı hazır gelir; yanlış parolada hiçbir şey değişmez.
      expect(
        t
            .widget<TextField>(find.byKey(const Key('secretAccount')))
            .controller!
            .text,
        'ismail',
      );
      await t.enterText(find.byKey(const Key('secretProof')), 'yanlis');
      s.elevation.active = true;
      await t.tap(find.text('Aç'));
      await settle(t);
      expect(find.textContaining('Parola yanlış'), findsOneWidget);
      expect(s.balance.accounts.single.shared, isFalse);
      await t.enterText(
        find.byKey(const Key('secretProof')),
        FakeElevation.password,
      );
      await t.tap(find.text('Aç'));
      await settle(t);
      expect(s.balance.calls.last, 'share:s-ben:true:ismail:gizli');
      // Sınır penceresi kendiliğinden açılır; kilit ve uyku yoktur.
      expect(find.text('ismail: günlük sınır'), findsOneWidget);
      expect(find.text('Kilitle'), findsNothing);
      expect(find.text('Uyut'), findsNothing);
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(s.balance.calls.last, 'save:s-ben:120:dim');
      expect(s.elevation.calls, isEmpty);
    });

    testWidgets('aynı parola Yönetici Modu\'nu da açar', (t) async {
      final s = FakeAgentSession(
        capabilities: caps(
          extra: {Cap.balanceLimit, Cap.adminElevation, Cap.balanceDim},
        ),
      );
      s.elevation.accountRequired = true;
      s.balance
        ..parent = const BalanceParent()
        ..set('s-yonetici');
      tall(t);
      await t.pumpWidget(
        app(
          DeviceHarness(a, section: DeviceSection.balance),
          store: FakeStore([a]),
          gateway: FakeGateway(sessions: [s]),
        ),
      );
      await settle(t);
      await go(t, 'yonetici', 'Profil');
      await t.tap(find.text('Ortak hesap').last);
      await settle(t);
      await t.enterText(
        find.byKey(const Key('secretProof')),
        FakeElevation.password,
      );
      await t.tap(find.text('Aç'));
      await settle(t);
      expect(s.elevation.calls, ['begin:yonetici:gizli']);
      expect(s.balance.calls.single, 'share:s-yonetici:true:yonetici:gizli');
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('"Şimdi çocuk kullanıyor": açmak parola istemez', (t) async {
      final s = await open(
        t,
        balance: only()..set('s-ben', shared: true, child: BalanceChild.always),
      );
      await go(t, 'ismail');
      expect(find.text('Birine ver'), findsNothing);
      s.elevation.active = true;
      await t.tap(find.text('Profil'));
      await settle(t);
      await t.tap(find.text('Benim sürem sayılmasın'));
      await settle(t);
      expect(s.balance.calls.last, 'childOnly:s-ben:true');
      await t.tap(find.text('Özet').last);
      await settle(t);
      expect(find.textContaining('Süreniz sayılmıyor'), findsOneWidget);
      s.elevation.active = false;
      await t.tap(find.text('Birine ver'));
      await settle(t);
      expect(s.balance.calls.last, 'child:s-ben:true');
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Başkası kullanıyor'), findsOneWidget);
      await t.tap(find.text('Geri al'));
      await settle(t);
      expect(s.balance.calls.last, 'child:s-ben:false');
      expect(find.textContaining('Süreniz sayılmıyor'), findsOneWidget);
    });

    testWidgets('uygulamaya dokununca da açıklar; eski bilgisayarda nedeni', (
      t,
    ) async {
      await open(t, balance: only(parent: null));
      expect(find.text('Ortak hesap'), findsNothing);
      expect(find.text('Ebeveyn parolası'), findsNothing);
      await go(t, 'ismail', 'Uygulamalar');
      await t.tap(find.text('Oyun'));
      await settle(t);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining('başka bir Windows yönetici hesabı'),
        ),
        findsOneWidget,
      );
      await t.tap(find.text('Tamam'));
      await settle(t);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('ebeveyn parolası konur, değişir, sıfırlanır, kalkar', (
      t,
    ) async {
      final s = await open(t, balance: only());
      Future<void> type(String key, String v) =>
          t.enterText(find.byKey(Key(key)), v);
      await go(t, 'Genel ayarlar');
      await t.tap(find.text('Ebeveyn parolası'));
      await settle(t);
      await t.tap(find.text('Koy'));
      await settle(t);
      await type('secretProof', FakeElevation.password);
      await type('secretNew', '123');
      await type('secretRepeat', '1234');
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(find.text('En az 4 karakter yazın'), findsOneWidget);
      expect(find.text('İki parola aynı değil'), findsOneWidget);
      expect(s.balance.calls, isEmpty);
      await type('secretNew', '1234');
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(
        s.balance.calls.last,
        'password:1234:null:ismail:${FakeElevation.password}:null',
      );
      expect(find.text('Ebeveyn parolası açık'), findsOneWidget);
      // Unutulunca Windows hesabıyla.
      await t.tap(find.text('Değiştir'));
      await settle(t);
      expect(find.byKey(const Key('secretAccount')), findsNothing);
      await t.tap(find.text('Parolayı unuttum'));
      await settle(t);
      await type('secretProof', FakeElevation.password);
      await type('secretNew', 'yeni5');
      await type('secretRepeat', 'yeni5');
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(s.balance.calls.last, 'password:yeni5:null:ismail:gizli:null');
      // Sıfırlamayı telefonla sınırlamak da parola ister.
      await t.tap(find.text('Unutulursa yalnız telefondan sıfırlansın'));
      await settle(t);
      await type('secretProof', FakeElevation.password);
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(s.balance.calls.last, 'password:null:gizli:null:null:true');
      expect(s.balance.parent!.resetRemote, isTrue);
      await t.tap(find.text('Kaldır'));
      await settle(t);
      await type('secretProof', FakeElevation.password);
      await t.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Kaldır'),
        ),
      );
      await settle(t);
      expect(s.balance.calls.last, 'password::gizli:null:null:null');
      expect(find.text('Ebeveyn parolası yok'), findsOneWidget);
    });

    testWidgets('Yönetici Modu ebeveyn parolasıyla açılır', (t) async {
      final b = only(parent: const BalanceParent(set: true))
        ..set('s-ben', shared: true, rules: [rule(action: BalanceAction.dim)]);
      final s = FakeAgentSession(
        capabilities: caps(
          extra: {Cap.balanceLimit, Cap.adminElevation, Cap.balanceDim},
        ),
      );
      s.elevation
        ..accountRequired = true
        ..parentPassword = '1234';
      final fake = FakeBalance(elevation: s.elevation)
        ..parent = b.parent
        ..accounts = b.accounts;
      s.balance = fake;
      tall(t);
      await t.pumpWidget(
        app(
          DeviceHarness(a, section: DeviceSection.balance),
          store: FakeStore([a]),
          gateway: FakeGateway(sessions: [s]),
        ),
      );
      await settle(t);
      await go(t, 'ismail', 'Süre ve saatler');
      await t.tap(find.text('Bugün uygulama'));
      await settle(t);
      expect(find.byKey(const Key('elevationAccount')), findsNothing);
      await t.tap(find.text('Windows hesabıyla aç'));
      await settle(t);
      expect(find.byKey(const Key('elevationAccount')), findsOneWidget);
      await t.tap(find.text('Ebeveyn parolasıyla aç'));
      await settle(t);
      await t.enterText(find.byKey(const Key('elevationPassword')), '1234');
      await t.tap(find.text('Onayla'));
      await settle(t);
      expect(s.elevation.calls.where((c) => c.startsWith('begin')), [
        'begin:1234',
      ]);
      expect(fake.calls.last, 'skip:s-ben:1:true');
    });
  });

  group('hesabımı başkası da kullanıyor (7.0.0)', () {
    Future<FakeAgentSession> own(WidgetTester t, FakeBalance b) async {
      b.parent = const BalanceParent();
      final s = await open(t, balance: b);
      await go(t, 'yonetici');
      return s;
    }

    testWidgets(
      'kişinin hesabı seçilince kuralları ve süresi geçer, parola bir kez',
      (t) async {
        final b = FakeBalance()
          ..set(
            's-cocuk',
            rules: [rule()],
            hours: () => const BalanceRule(
              id: 9,
              minutes: 0,
              action: BalanceAction.lock,
              windows: [
                BalanceWindow(days: [1, 2], from: '09:00', to: '20:00'),
              ],
            ),
            now: const BalanceNow(reason: BalanceReason.limit),
          );
        final s = await own(t, b);
        await t.tap(find.text('Bu hesabı başkası da kullanıyor'));
        await settle(t);
        await t.tap(find.widgetWithText(NavRow, 'cocuk').last);
        await settle(t);
        await t.enterText(
          find.byKey(const Key('secretProof')),
          FakeElevation.password,
        );
        await t.tap(find.text('Aç'));
        await settle(t);
        expect(b.calls, [
          'share:s-yonetici:true:yonetici:gizli',
          'childOnly:s-yonetici:true',
          'adopt:s-cocuk:cocuk:',
          'profile:s-yonetici:child:2',
        ]);
        expect(find.byKey(const Key('secretProof')), findsNothing);
        expect(
          find.textContaining('cocuk, yonetici hesaplarındaki süre'),
          findsOne,
        );
        // Kişi seçilir, parola istenmez.
        s.elevation.active = false;
        await t.tap(find.text('Birine ver'));
        await settle(t);
        expect(find.text('Bu bilgisayarı kime veriyorsunuz?'), findsOne);
        await t.tap(find.widgetWithText(NavRow, 'cocuk').last);
        await settle(t);
        expect(b.calls.last, 'child:s-yonetici:true:child:2');
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('cocuk kullanıyor'), findsOne);
        expect(find.text('Geri al'), findsOne);
      },
    );

    testWidgets('ilk verişte kişi eklenir, parola konur, süre başlar', (
      t,
    ) async {
      final b = FakeBalance()
        ..parent = const BalanceParent()
        ..set('s-yonetici', current: true, profile: '')
        ..set('s-cocuk', current: false, rules: [rule()], profile: '');
      await open(t, balance: b);
      expect(find.text('Siz kullanıyorsunuz'), findsOne);
      await t.tap(find.text('Birine ver'));
      await settle(t);
      await t.tap(find.text('Yeni kişi'));
      await settle(t);
      // Bilgisayarı verenin hesabı kişiye bağlanamaz.
      expect(find.widgetWithText(ChoiceChip, 'yonetici'), findsNothing);
      await t.enterText(find.byType(TextField).first, 'Ada');
      await t.tap(find.widgetWithText(ChoiceChip, '8-12'));
      await settle(t);
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(b.calls, isEmpty, reason: 'parola yazılmadan bir şey değişmez');
      await t.enterText(
        find.byKey(const Key('secretProof')),
        FakeElevation.password,
      );
      await t.tap(find.text('Aç'));
      await settle(t);
      expect(b.calls, [
        'share:s-yonetici:true:yonetici:gizli',
        'childOnly:s-yonetici:true',
        'kid:null:Ada:8-12',
        'save:child:2:90:dim:90,90,90,90,90,120,120',
        'child:s-yonetici:true:child:2',
      ]);
      expect(find.text('Ada kullanıyor'), findsOne);
      expect(find.text('Başkasına ver'), findsOne);
    });

    testWidgets('sınırı olan hesap seçilince önce kişiye çevrilir', (t) async {
      final b = FakeBalance()
        ..parent = const BalanceParent(set: true)
        ..set(
          's-yonetici',
          current: true,
          shared: true,
          child: BalanceChild.off,
          profile: '',
        )
        ..set('s-cocuk', current: false, rules: [rule()], profile: '');
      await open(t, balance: b);
      await t.tap(find.text('Birine ver'));
      await settle(t);
      await t.tap(find.widgetWithText(NavRow, 'cocuk'));
      await settle(t);
      expect(b.calls, isEmpty);
      expect(find.textContaining('kişiye geçer'), findsOne);
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(b.calls, [
        'adopt:s-cocuk:cocuk:',
        'child:s-yonetici:true:child:2',
      ]);
    });

    testWidgets('denetlenen kişinin kendi hesabında verme düğmesi yok', (
      t,
    ) async {
      final b = FakeBalance()..parent = const BalanceParent();
      await b.kid(null, 'Ada', '');
      b
        ..set('s-yonetici', current: false)
        ..set('s-cocuk', current: true, profile: 'child:2');
      await open(t, balance: b);
      expect(find.text('Birine ver'), findsNothing);
      b.set('s-cocuk', profile: '', rules: [rule()]);
      await settle(t);
      expect(find.text('Birine ver'), findsNothing);
    });

    testWidgets('kapatınca hesap ayrılır, kişi kalır', (t) async {
      final b = FakeBalance();
      await b.kid(null, 'Ali', '');
      b.set(
        's-yonetici',
        shared: true,
        child: BalanceChild.off,
        profile: 'child:2',
      );
      b.calls.clear();
      await own(t, b);
      await t.tap(find.text('Bu hesabı başkası da kullanıyor'));
      await settle(t);
      await t.tap(find.text('Yalnız ben'));
      await settle(t);
      expect(b.calls, [
        'profile:s-yonetici:',
        'share:s-yonetici:false:null:null',
      ]);
      expect(b.accounts.any((a) => a.kid), isTrue);
    });

    testWidgets('parola yazılmadan hiçbir şey değişmez', (t) async {
      final b = FakeBalance();
      await own(t, b);
      await t.tap(find.text('Bu hesabı başkası da kullanıyor'));
      await settle(t);
      await t.tap(find.text('Yeni kişi'));
      await settle(t);
      await t.enterText(find.byType(TextField).first, 'Ali');
      await t.pump();
      await t.tap(find.text('Kaydet'));
      await settle(t);
      await t.tap(find.text('İptal'));
      await settle(t);
      expect(b.calls, isEmpty);
    });
  });

  group('önce cihaz, sonra kişi (6.5.2)', () {
    final b2 = agent('pc-2', name: 'Salon PC', host: '10.0.0.2');
    void narrow(WidgetTester t) {
      t.view.physicalSize = const Size(390, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
    }

    FakeBalance family() => FakeBalance()
      ..key = false
      ..giveMax = 1440
      ..set('s-cocuk', rules: [rule()], apps: const [], tasks: const []);

    Future<FakeAgentSession> openTwo(
      WidgetTester t, {
      required FakeBalance balance,
      Object? error,
    }) async {
      final s = FakeAgentSession(
        capabilities: caps(
          extra: {Cap.balanceLimit, Cap.adminElevation, Cap.balanceDim},
        ),
      )..balance = balance;
      await t.pumpWidget(
        app(
          DeviceHarness(a, section: DeviceSection.balance),
          store: FakeStore([a, b2]),
          gateway: FakeGateway(
            sessions: [
              s,
              // Kapanan oturum yeniden kullanılmaz.
              FakeAgentSession(capabilities: caps(extra: {Cap.balanceLimit})),
            ],
            openError: error,
          ),
        ),
      );
      await settle(t);
      return s;
    }

    Future<FakeAgentSession> openFamily(WidgetTester t, FakeBalance b) =>
        openTwo(t, balance: b);

    testWidgets('telefonda kişi ve başlıkları ayrı sayfadır', (t) async {
      narrow(t);
      await openTwo(t, balance: family());
      expect(t.takeException(), isNull);
      expect(find.byType(DeviceChips), findsOne);
      expect(find.text('Bugün, herkes'), findsOne);
      expect(find.text('1 sa 25 dk'), findsOne, reason: 'iki hesabın toplamı');
      await t.tap(find.text('cocuk'));
      await settle(t);
      expect(find.text('Bugün kalan süre'), findsOne);
      await t.tap(find.text('Diğer ayarlar'));
      await settle(t);
      await t.tap(find.text('Süre ve saatler'));
      await settle(t);
      expect(find.text('Günlük sınır: 2 sa'), findsOne);
      // Çubuktan kişi değişince aynı başlık onun için açılır.
      await t.tap(find.text('Kişi'));
      await settle(t);
      await t.tap(find.text('yonetici').last);
      await settle(t);
      expect(find.text('Süre ve saatler'), findsOne);
      expect(find.text('Günlük sınır yok'), findsOne);
      await t.tap(find.text('Kişi'));
      await settle(t);
      await t.tap(find.text('Herkes').last);
      await settle(t);
      expect(find.byType(BackButton), findsNothing);
      expect(find.text('Bugün, herkes'), findsOne);
    });

    testWidgets('bu kişide olmayan başlıktan özete dönülür', (t) async {
      narrow(t);
      await openTwo(t, balance: family());
      await t.tap(find.text('cocuk'));
      await settle(t);
      await t.tap(find.text('Diğer ayarlar'));
      await settle(t);
      await t.tap(find.text('Görevler'));
      await settle(t);
      await t.tap(find.text('Kişi'));
      await settle(t);
      await t.tap(find.text('yonetici').last);
      await settle(t);
      expect(find.text('Diğer ayarlar'), findsOne);
      expect(find.text('Görevler'), findsNothing);
    });

    testWidgets('2 saat ve özel süre; gün en çok bir', (t) async {
      narrow(t);
      final b = family();
      await openTwo(t, balance: b);
      Future<void> give() async {
        await t.tap(find.text('Başka süre ver'));
        await settle(t);
      }

      Future<void> prove() async {
        await t.enterText(
          find.byKey(const Key('secretProof')),
          FakeElevation.password,
        );
        await t.tap(find.text('Onayla'));
        await settle(t);
      }

      await t.tap(find.text('cocuk'));
      await settle(t);
      await give();
      await t.tap(find.bySemanticsLabel('120 dakika ver'));
      await settle(t);
      await prove();
      expect(b.calls.last, startsWith('quick:give:s-cocuk:120:'));
      expect(find.textContaining('cocuk: 2 sa verildi'), findsOne);
      await give();
      await t.tap(find.text('Özel süre'));
      await settle(t);
      await turn(t, 2, 5);
      await t.tap(find.text('2 sa 5 dk ver'));
      await settle(t);
      await prove();
      expect(b.calls.last, startsWith('quick:give:s-cocuk:125:'));
      await give();
      await t.tap(find.text('Özel süre'));
      await settle(t);
      // Bir günün üstü yok: 24 saatte dakika 0'dır.
      await turn(t, 24, 30);
      expect(find.text('1 gün ver'), findsOne);
      await turn(t, 0, 0);
      expect(find.text('Önce süre seçin'), findsOne);
    });

    testWidgets('kişi sayfasından başka cihaza geçilir', (t) async {
      narrow(t);
      await openTwo(t, balance: family());
      final nav = ProviderScope.containerOf(
        t.element(find.byType(DeviceHarness)),
      );
      await t.tap(find.text('cocuk'));
      await settle(t);
      await t.tap(find.text('Yönettiğiniz cihaz'));
      await settle(t);
      expect(find.text('Hangi cihazı yöneteceksiniz?'), findsOne);
      // Telefonda süre sınırı yok: nedeni yazar, seçilemez.
      await t.tap(find.text('Bu telefon'));
      await settle(t);
      expect(find.text('Hangi cihazı yöneteceksiniz?'), findsOne);
      await t.tap(find.text(b2.displayName).last);
      await settle(t);
      expect(find.byType(BackButton), findsNothing);
      final now = nav.read(navProvider);
      expect((now.deviceId, now.section), ('pc-2', DeviceSection.balance));
    });

    testWidgets('bağlanamayınca da başka cihaz seçilir', (t) async {
      narrow(t);
      await openTwo(
        t,
        balance: family(),
        error: const RcConnectionClosedException(),
      );
      expect(find.text('Yeniden bağlan'), findsOne);
      await t.ensureVisible(find.text(b2.displayName));
      await t.tap(find.text(b2.displayName));
      await settle(t);
      final nav = ProviderScope.containerOf(
        t.element(find.byType(DeviceHarness)),
      ).read(navProvider);
      expect((nav.deviceId, nav.section), ('pc-2', DeviceSection.balance));
    });

    testWidgets('sınırı olanda dört ayar; süre ile eylem ayrı değişir', (
      t,
    ) async {
      narrow(t);
      final b = family()
        ..set('s-cocuk', now: const BalanceNow(reason: BalanceReason.limit));
      final s = await openFamily(t, b);
      s.elevation.set(true);
      await t.tap(find.text('cocuk'));
      await settle(t);
      for (final x in [
        'Günlük süre',
        'Kullanım saatleri',
        'Süre dolunca',
        'Uygulamalar',
        'Diğer ayarlar',
      ]) {
        expect(find.text(x), findsOne, reason: x);
      }
      expect(find.text('Süre koy'), findsNothing);
      expect(find.text('Bu hesabı başkası da kullanıyor'), findsNothing);
      await t.tap(find.text('Günlük süre'));
      await settle(t);
      expect(find.byKey(const Key('balanceTime')), findsOne);
      expect(find.byType(ChoiceButtons<BalanceAction>), findsNothing);
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(b.calls.last, 'save:s-cocuk:120:lock');
      await t.tap(find.text('Süre dolunca'));
      await settle(t);
      expect(find.byKey(const Key('balanceTime')), findsNothing);
      await t.tap(find.text('Yalnız uyar').last);
      await t.pump();
      await t.tap(find.text('Kaydet'));
      await settle(t);
      expect(b.calls.last, 'save:s-cocuk:120:warn');
    });

    testWidgets('sınırı olmayanda yalnız "Süre koy"', (t) async {
      narrow(t);
      final b = family()..set('s-cocuk', rules: []);
      await openFamily(t, b);
      await t.tap(find.text('cocuk'));
      await settle(t);
      expect(find.text('Günlük süre'), findsNothing);
      expect(find.text('Süre dolunca'), findsNothing);
      await t.tap(find.text('Süre koy'));
      await settle(t);
      expect(find.text('cocuk: günlük sınır'), findsOne);
    });

    testWidgets('bütün bilgisayarların bugünü cihazların yanında', (t) async {
      narrow(t);
      await openFamily(t, family());
      await t.ensureVisible(find.text('Bütün bilgisayarlarda bugün'));
      await t.tap(find.text('Bütün bilgisayarlarda bugün'));
      await settle(t);
      expect(find.byType(AllComputersPage), findsOne);
    });

    testWidgets('grafik iki kişinin haftasını toplar', (t) async {
      tall(t);
      final b = family()
        ..weeks = [
          BalanceWeek(
            days: [
              for (var i = 0; i < 7; i++)
                BalanceDay(
                  day: DateTime(2026, 1, i + 1),
                  used: const Duration(hours: 1),
                ),
            ],
          ),
        ];
      await openTwo(t, balance: b);
      expect(b.calls.toSet(), {'week:s-cocuk:0', 'week:s-yonetici:0'});
      expect(find.text('2'), findsNWidgets(6));
      // Bugün, haftanın kaydından değil hesabın kendisinden: 1 sa 25 dk.
      expect(find.text('1,4'), findsOne);
    });
  });

  testWidgets('sayaç kullanılamıyorsa bölüm bunu yazar', (t) async {
    await open(
      t,
      balance: FakeBalance()
        ..error = const RcRemoteException('unavailable', 'x', {
          'reason': 'unsupported',
        }),
    );
    expect(find.textContaining('dijital denge kullanılamıyor'), findsOneWidget);
  });

  group('bu bilgisayar', () {
    testWidgets('ayarlardan açılır, kural değişir', (t) async {
      tall(t);
      final gw = BalanceAdmin();
      gw.balance.set('s-cocuk', rules: [rule()]);
      gw.elevation.set(true);
      await t.pumpWidget(
        app(
          const Scaffold(body: SingleChildScrollView(child: AccessSettings())),
          admin: gw,
        ),
      );
      await settle(t);
      await t.tap(find.text('Dijital denge'));
      await settle(t);
      await settle(t);
      await go(t, 'cocuk', 'Süre ve saatler');
      await t.tap(find.byType(Switch).last);
      await settle(t);
      expect(gw.balance.calls.last, 'skip:s-cocuk:1:true');
    });

    testWidgets('ekrandaki hesap ek süre ister, Yönetici Modu gerekmez', (
      t,
    ) async {
      final gw = BalanceAdmin();
      gw.balance.set('s-cocuk', rules: [rule()]);
      tall(t);
      await t.pumpWidget(
        app(const Scaffold(body: BalanceView(deviceId: null)), admin: gw),
      );
      await settle(t);
      await go(t, 'cocuk', 'Süre ve saatler');
      await t.tap(find.text('İste'));
      await settle(t);
      expect(gw.balance.calls, ['ask:1']);
      expect(find.text('İste'), findsNothing);
      await go(t, 'Herkes');
      expect(find.text('cocuk ek süre istiyor'), findsOneWidget);
    });

    testWidgets('çocuk ekranı: süre, kurallar ve ne görüldüğü (5.6.5)', (
      t,
    ) async {
      tall(t);
      final gw = BalanceAdmin();
      gw.balance
        ..accounts = [
          gw.balance.accounts.first,
          const BalanceAccount(
            sid: 's-yonetici',
            name: r'EV\yonetici',
            admin: true,
            private: true,
          ),
        ]
        ..set(
          's-cocuk',
          rules: [rule(over: true, action: BalanceAction.dim)],
          apps: const [
            BalanceApp(id: 'x', name: 'Oyun', used: Duration(minutes: 70)),
          ],
        );
      await t.pumpWidget(
        app(const Scaffold(body: BalanceView(deviceId: null)), admin: gw),
      );
      await settle(t);
      // Başkasının kullanımı görünmez.
      expect(find.text('yonetici'), findsNothing);
      await go(t, 'Genel ayarlar');
      expect(find.text('Öteki hesaplar'), findsOne);
      await go(t, 'Herkes');
      await t.tap(find.text('Sürem ve kurallarım'));
      await settle(t);
      expect(find.text('Bugünkü süre doldu'), findsOne);
      expect(find.textContaining('Bugünkü süre bitti'), findsOne);
      expect(find.textContaining('Süre dolunca: ekran kararır'), findsOne);
      expect(find.text('Oyun'), findsOne);
      expect(find.textContaining('90 gün kalır'), findsOne);
      expect(find.textContaining('pencere başlıkları'), findsOne);
      await t.tap(find.text('İste'));
      await settle(t);
      expect(gw.balance.calls, ['ask:1']);
      expect(find.text('Ek süre istendi'), findsOne);
    });

    testWidgets('eski serviste satır yok', (t) async {
      tall(t);
      await t.pumpWidget(
        app(
          const Scaffold(body: SingleChildScrollView(child: AccessSettings())),
          admin: ElevatedFakeAdmin(),
        ),
      );
      await settle(t);
      expect(find.text('Dijital denge'), findsNothing);
    });

    testWidgets('tepside kalan süre; sınır kalkınca simge de kalkar', (
      t,
    ) async {
      t.view.physicalSize = const Size(1300, 1600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final gw = BalanceAdmin();
      gw.balance.set('s-cocuk', rules: [rule()]);
      final tray = FakeTray();
      await t.pumpWidget(
        app(
          const PcShell(settings: SettingsPage(wide: true)),
          store: FakeStore(),
          tray: tray,
          admin: gw,
        ),
      );
      await settle(t);
      expect(tray.status, ['Kalan süre: 40 dk']);
      expect(tray.active, [true], reason: 'gizli açılan pencere görünmesin');
      gw.balance.set(
        's-cocuk',
        rules: [rule(over: true, remaining: Duration.zero)],
      );
      await settle(t);
      expect(tray.status.last, 'Bugünkü süre doldu');
      // Menüden ek süre istenir; bekleyen istek varken seçenek kalkar.
      expect(tray.canAsk, isTrue);
      tray.asks_.add(null);
      await settle(t);
      expect(gw.balance.calls, ['ask:1']);
      expect(tray.shown.single.$1, 'Ek süre istendi');
      expect(tray.canAsk, isFalse);
      gw.balance
        ..request('s-cocuk', 1, 0)
        ..askError = const RcRemoteException(
          'conflict',
          'Yeniden istemek için birkaç dakika bekleyin',
        );
      await settle(t);
      tray.asks_.add(null);
      await settle(t);
      expect(tray.shown.last.$1, 'Ek süre istenemedi');
      expect(tray.shown.last.$2, contains('birkaç dakika'));
      // Başka hesabın sınırı bu ekranda gösterilmez.
      gw.balance.set('s-cocuk', rules: const []);
      gw.balance.set('s-yonetici', rules: [rule()]);
      await settle(t);
      expect(tray.status.last, isNull);
      expect(tray.active.last, isFalse);
      tray.statuses_.add(null);
      await settle(t);
      expect(find.byType(ChildPage), findsOneWidget);
      // Görev: çocuk bitirdiğini bildirir, onay bekleyen ve onaylananda düğme yoktur.
      gw.balance.set(
        's-cocuk',
        tasks: const [
          BalanceTask(id: 5, name: 'Kitap oku', minutes: 20, daily: true),
          BalanceTask(
            id: 6,
            name: 'Odanı topla',
            minutes: 15,
            state: BalanceTaskState.waiting,
          ),
        ],
      );
      await settle(t);
      expect(find.text('Her gün · 20 dk kazandırır'), findsOne);
      expect(find.text('15 dk kazandırır · Onay bekliyor'), findsOne);
      await t.ensureVisible(find.text('Bitirdim'));
      await t.tap(find.text('Bitirdim'));
      await settle(t);
      expect(gw.balance.calls.last, 'taskDone:5');
      gw.balance.set('s-cocuk', tasks: const []);
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await settle(t);
      // "Şimdi çocuk kullanıyor": menüden açılır, kapatmak için sayfa açılır.
      expect(tray.child, isNull);
      gw.balance.set(
        's-cocuk',
        shared: true,
        child: BalanceChild.off,
        rules: [rule()],
        now: const BalanceNow(reason: BalanceReason.parent),
      );
      await settle(t);
      expect(tray.status.last, 'Ebeveyn kullanıyor, süre sayılmıyor');
      expect((tray.child, tray.canAsk, tray.active.last), (false, false, true));
      tray.children_.add(null);
      await settle(t);
      expect(gw.balance.calls.last, 'child:s-cocuk:true');
      expect(tray.shown.last.$1, 'Bilgisayarı verdiniz');
      expect(tray.child, isTrue);
      expect(find.byType(LocalBalancePage), findsNothing);
      // Kişiler menüde adıyla seçilir (7.1.0); başkasındayken yalnız geri alınır.
      expect(tray.people, isEmpty);
      gw.elevation.active = true;
      await gw.balance.kid(null, 'Ada', '');
      await gw.balance.kid(null, 'Efe', '');
      gw.balance.set('s-cocuk', child: BalanceChild.off, profile: '');
      await settle(t);
      expect(tray.people.map((p) => p.name), ['Ada', 'Efe']);
      tray.gives_.add(tray.people.last.id);
      await settle(t);
      expect(gw.balance.calls.last, 'child:s-cocuk:true:child:3');
      expect((tray.child, tray.people.isEmpty), (true, true));
      expect(find.byType(LocalBalancePage), findsNothing);
      tray.children_.add(null);
      await settle(t);
      expect(find.byType(LocalBalancePage), findsOneWidget);
      expect(gw.balance.calls.last, 'child:s-cocuk:true:child:3');
    });
  });

  testWidgets('kurulu değilken Ayarlar satırından kurulur (ADR-0099)', (
    t,
  ) async {
    tall(t);
    final gw = BalanceAdmin();
    gw.balance
      ..engine = const BalanceEngine('absent', limits: true)
      ..parent = const BalanceParent();
    await t.pumpWidget(
      app(
        const Scaffold(body: SingleChildScrollView(child: AccessSettings())),
        admin: gw,
        balanceInstaller: _Installer(gw.balance),
      ),
    );
    await settle(t);
    expect(find.text('Bu bilgisayarda kurulu değil'), findsOneWidget);
    await t.tap(find.text('Dijital denge'));
    await settle(t);
    expect(find.textContaining('Önceki sınırlar'), findsOneWidget);
    expect(find.text('Ebeveyn parolası'), findsWidgets);
    await t.tap(find.text('Kur'));
    await settle(t);
    await t.tap(find.text('Kur').last);
    await settle(t);
    await go(t, 'Genel ayarlar');
    expect(
      find.text('Dijital dengeyi bu bilgisayardan kaldır'),
      findsOneWidget,
    );
    await t.tap(find.byType(BackButton));
    await settle(t);
    expect(find.text('Bu bilgisayarda kurulu değil'), findsNothing);
  });

  testWidgets('kurulu değilken eşli cihazda bölüm nasıl kurulacağını yazar', (
    t,
  ) async {
    await open(
      t,
      balance: FakeBalance()
        ..accounts = const []
        ..engine = const BalanceEngine('absent', limits: true)
        ..parent = const BalanceParent(),
    );
    expect(find.text('Bu bilgisayarda kurulu değil'), findsOneWidget);
    expect(find.textContaining('Kur\'a basın'), findsOneWidget);
    expect(find.textContaining('Önceki sınırlar'), findsOneWidget);
  });

  testWidgets('çalışan motorda kurulum yazısı yok', (t) async {
    await open(t);
    expect(find.text('Bu bilgisayarda kurulu değil'), findsNothing);
  });

  testWidgets(
    'bilgisayarda Cihazlar sayfasından kurulur, eşli cihaz olmasa da',
    (t) async {
      tall(t);
      final gw = BalanceAdmin();
      gw.balance
        ..engine = const BalanceEngine('absent')
        ..parent = const BalanceParent();
      await t.pumpWidget(
        app(
          const DevicesScreen(),
          admin: gw,
          balanceInstaller: _Installer(gw.balance),
        ),
      );
      await settle(t);
      expect(find.text('Bu bilgisayarda kurulu değil'), findsOneWidget);
      await t.tap(find.text('Dijital denge'));
      await settle(t);
      await t.tap(find.text('Kur'));
      await settle(t);
      await t.tap(find.text('Kur').last);
      await settle(t);
      await t.tap(find.byType(BackButton));
      await settle(t);
      expect(find.text('Bu bilgisayarda kurulu değil'), findsNothing);
      expect(find.text('Dijital denge'), findsOneWidget);
    },
  );

  testWidgets('telefonda Cihazlar satırı tek bilgisayarın bölümünü açar', (
    t,
  ) async {
    tall(t);
    await t.pumpWidget(app(const DevicesScreen(), store: FakeStore([a])));
    await settle(t);
    await t.tap(find.text('Dijital denge'));
    await settle(t);
    final nav = ProviderScope.containerOf(t.element(find.byType(DevicesScreen)))
        .read(navProvider);
    expect((nav.deviceId, nav.section), ('pc-1', DeviceSection.balance));
  });

  testWidgets('Ayarlar satırı durum okunamasa da görünür', (t) async {
    tall(t);
    final gw = BalanceAdmin()..balance.error = Exception('x');
    await t.pumpWidget(
      app(
        const Scaffold(body: SingleChildScrollView(child: AccessSettings())),
        admin: gw,
        balanceInstaller: _Installer(gw.balance),
      ),
    );
    await settle(t);
    expect(find.text('Dijital denge'), findsOneWidget);
  });
}
