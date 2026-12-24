import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

const _ready = BtInputState(
  phase: BtPhase.ready,
  hosts: [btPc, BtHost('BB', 'Kulaklık')],
);
const _live = BtInputState(phase: BtPhase.connected, hosts: [btPc], host: btPc);

Future<(FakeBtInputDevice, FakePadDevice, FakePrefsStore)> _open(
  WidgetTester t,
  BtInputState s, {
  AppPrefs prefs = const AppPrefs(),
}) async {
  tall(t);
  final d = FakeBtInputDevice(s);
  final pad = FakePadDevice();
  final store = FakePrefsStore();
  await t.pumpWidget(
    app(
      const BluetoothInputPage(),
      btInput: d,
      padDevice: pad,
      prefs: prefs,
      prefsStore: store,
    ),
  );
  await settle(t);
  return (d, pad, store);
}

/// Bekleyen raporlar gider.
Future<void> _flush(WidgetTester t) async {
  for (var i = 0; i < 40; i++) {
    await t.pump(BtSender.gap);
  }
}

final _idle = [
  for (final id in HidId.all) (id, [...hidIdle[id]!]),
];

Matcher _reports(List<(int, List<int>)> l) => predicate<List<(int, List<int>)>>(
  (a) => a.map((r) => '$r').join() == l.map((r) => '$r').join(),
  '$l',
);

List<int> _key(int mods, [int key = 0]) => [
  ...keyboardReport(mods, [if (key != 0) key]),
];

void main() {
  group('durumlar', () {
    testWidgets('profil kapalıysa nedeni ve Wi-Fi yolu yazar', (t) async {
      await _open(t, const BtInputState(phase: BtPhase.unsupported));
      expect(find.text('Bu telefon Bluetooth klavye olamıyor'), findsOneWidget);
      expect(find.textContaining('Wi-Fi'), findsOneWidget);
    });

    for (final (phase, button, call) in [
      (BtPhase.permission, 'İzin ver', 'permission'),
      (BtPhase.off, "Bluetooth'u aç", 'enable'),
      (BtPhase.failed, 'Tekrar dene', 'retry'),
      (BtPhase.ready, 'Telefonu görünür yap', 'discoverable'),
      (BtPhase.ready, 'Bluetooth ayarları', 'settings'),
    ]) {
      testWidgets('${phase.name}: $button', (t) async {
        final (d, _, _) = await _open(t, BtInputState(phase: phase));
        await t.tap(find.text(button));
        expect(d.calls, ['open null', call]);
      });
    }

    testWidgets('bilgisayar seçilir, vazgeçilir; diğer cihazlar gizli', (
      t,
    ) async {
      final (d, _, _) = await _open(t, _ready);
      expect(find.text('Kulaklık'), findsNothing);
      await t.tap(find.text('Diğer eşlenmiş cihazları göster'));
      await t.pump();
      expect(find.text('Kulaklık'), findsOneWidget);
      await t.tap(find.text('SALON'));
      expect(d.calls.last, 'connect AA');
      d.emit(const BtInputState(phase: BtPhase.connecting, host: btPc));
      await t.pump();
      await t.pump();
      expect(find.text('SALON bağlanıyor…'), findsOneWidget);
      await t.tap(find.text('İptal'));
      expect(d.calls.last, 'disconnect');
    });

    testWidgets('son bilgisayar tek düğmeyle; kendiliğinden bağlanmaz', (
      t,
    ) async {
      final (d, _, _) = await _open(
        t,
        const BtInputState(phase: BtPhase.ready, hosts: [btPc], host: btPc),
        prefs: const AppPrefs(btHost: 'AA'),
      );
      expect(d.calls, ['open AA']);
      await t.tap(find.text('SALON bilgisayarına bağlan'));
      expect(d.calls.last, 'connect AA');
    });

    testWidgets('kendiliğinden bağlanan bilgisayar sorulur', (t) async {
      final (d, _, _) = await _open(
        t,
        const BtInputState(phase: BtPhase.ready, pending: btPc),
      );
      expect(find.text('SALON bağlandı'), findsOneWidget);
      await t.tap(find.text('Hayır, bağlantıyı kes'));
      expect(d.calls.last, 'answer false');
      await t.tap(find.text('Evet, kullan'));
      expect(d.calls.last, 'answer true');
    });

    testWidgets('kopma ve bağlanamama ayrı yazılır', (t) async {
      final (d, _, _) = await _open(
        t,
        const BtInputState(phase: BtPhase.ready, notice: BtNotice.lost),
      );
      expect(find.text('Bağlantı koptu'), findsOneWidget);
      d.emit(
        const BtInputState(
          phase: BtPhase.ready,
          notice: BtNotice.connectFailed,
        ),
      );
      await settle(t);
      expect(find.text('Bağlanılamadı'), findsOneWidget);
      d.emit(
        const BtInputState(phase: BtPhase.ready, notice: BtNotice.refused),
      );
      await settle(t);
      expect(
        find.text('Bilgisayar telefonu klavye olarak tanımıyor'),
        findsOneWidget,
      );
      expect(find.text('Bağlanılamadı'), findsNothing);
    });
  });

  testWidgets('bağlanınca bilgisayar hatırlanır, ekran açık kalır', (t) async {
    final (d, pad, store) = await _open(t, _ready);
    d.emit(_live);
    await settle(t);
    expect(find.text('Bağlı: SALON'), findsOneWidget);
    expect(await store.read(), contains('"btHost":"AA"'));
    expect(pad.keepOn.last, isTrue);
    await t.tap(find.byTooltip('Bağlantıyı kes'));
    expect(d.calls.last, 'disconnect');
    d.emit(_ready);
    await settle(t);
    // Ekran kapanırsa eşleme klavyesiz kalır.
    expect(pad.keepOn.last, isTrue);
    expect(find.text('SALON'), findsOneWidget);
  });

  testWidgets('arka planda bağlı kalma seçilir; ekran o zaman kapanabilir', (
    t,
  ) async {
    final (d, pad, store) = await _open(t, _ready);
    expect(d.background, isFalse);
    await t.tap(find.text('Arka planda bağlı kal'));
    await settle(t);
    expect(d.background, isTrue);
    expect(await store.read(), contains('"btBackground":true'));
    expect(pad.keepOn.last, isTrue); // eşleme sırasında ekran açık kalır
    d.emit(_live);
    await settle(t);
    expect(pad.keepOn.last, isFalse);
  });

  testWidgets('sayfa kapanınca kayıt silinir', (t) async {
    final (d, pad, _) = await _open(t, _live);
    await t.pumpWidget(const SizedBox());
    await t.pump();
    expect(d.calls.last, 'close');
    expect(pad.keepOn.last, isFalse);
  });

  group('fare', () {
    testWidgets('dokunma tıklar, sürükleme oynatır', (t) async {
      final (d, _, _) = await _open(t, _live);
      await t.drag(
        find.byKey(const Key('btTouchpad')),
        const Offset(50, 0),
        kind: PointerDeviceKind.touch,
      );
      await _flush(t);
      expect(d.sent, isNotEmpty);
      expect(d.sent.every((r) => r.$1 == HidId.mouse && r.$2[0] == 0), isTrue);
      expect(d.sent.fold(0, (a, r) => a + r.$2[1] + (r.$2[2] << 8)), 80);
      d.sent.clear();
      await t.tap(find.byKey(const Key('btTouchpad')));
      await _flush(t);
      expect([for (final r in d.sent) r.$2.first], [1, 0]);
    });

    testWidgets('yüzeyde kalan parmak sekme değişince tık üretmez', (t) async {
      final (d, _, _) = await _open(t, _live);
      final g = await t.startGesture(
        t.getCenter(find.byKey(const Key('btTouchpad'))),
      );
      await t.tap(find.text('Klavye'));
      await _flush(t);
      d.sent.clear();
      await g.up();
      await _flush(t);
      expect(d.sent, isEmpty);
    });

    testWidgets('düğme basılı tutulur; sekme değişince bırakılır', (t) async {
      final (d, _, _) = await _open(t, _live);
      final g = await t.startGesture(t.getCenter(find.text('Sağ tık')));
      await _flush(t);
      expect(d.sent.single.$2.first, 2);
      d.sent.clear();
      await t.tap(find.text('Klavye'));
      await _flush(t);
      expect(d.sent, _reports(_idle));
      await g.up();
      await t.pumpAndSettle();
    });
  });

  group('klavye', () {
    Future<FakeBtInputDevice> keyboard(
      WidgetTester t, {
      AppPrefs prefs = const AppPrefs(),
    }) async {
      final (d, _, _) = await _open(t, _live, prefs: prefs);
      await t.tap(find.text('Klavye'));
      await settle(t);
      await _flush(t);
      d.sent.clear();
      return d;
    }

    Future<void> type(WidgetTester t, String s) async {
      await t.enterText(find.byKey(const Key('btTyping')), '\u200B$s');
      await _flush(t);
    }

    testWidgets('harf seçilen düzene göre gider, silme çalışır', (t) async {
      final d = await keyboard(t);
      await type(t, 'ı');
      expect(
        d.sent,
        _reports([(HidId.keyboard, _key(0, 0x0C)), (HidId.keyboard, _key(0))]),
      );
      d.sent.clear();
      await t.enterText(find.byKey(const Key('btTyping')), '');
      await _flush(t);
      expect(d.sent.first.$2, _key(0, 0x2A));
      final f = t.widget<TextField>(find.byKey(const Key('btTyping')));
      expect(f.enableSuggestions, isFalse);
      expect(f.autocorrect, isFalse);
      expect(f.enableIMEPersonalizedLearning, isFalse);
      expect(f.controller!.text, '\u200B');
    });

    testWidgets('düzende olmayan karakter söylenir, gönderilmez', (t) async {
      final d = await keyboard(t);
      await type(t, 'a😀');
      expect(d.sent, hasLength(2));
      expect(find.text('Bu klavye düzeninde yazılamadı: 😀'), findsOneWidget);
      await t.tap(find.text('İngilizce (ABD)'));
      await settle(t);
      await type(t, 'ş');
      expect(find.text('Bu klavye düzeninde yazılamadı: ş'), findsOneWidget);
      await type(t, 'b');
      expect(find.textContaining('yazılamadı'), findsNothing);
    });

    testWidgets('Ctrl + harf kısayol olur', (t) async {
      final d = await keyboard(t);
      await t.tap(find.text('Ctrl'));
      await t.pump();
      await type(t, 'c');
      expect(
        d.sent,
        _reports([
          (HidId.keyboard, _key(1)),
          (HidId.keyboard, _key(1, 0x06)),
          (HidId.keyboard, _key(1)),
          (HidId.keyboard, _key(0)),
        ]),
      );
    });

    for (final (char, mods, usage) in [
      ('+', 1 | HidMod.shift, 0x21),
      ('@', 1 | HidMod.altGr, 0x14),
    ]) {
      testWidgets("Ctrl + $char kendi Shift ya da AltGr'siyle gider", (
        t,
      ) async {
        final d = await keyboard(t);
        await t.tap(find.text('Ctrl'));
        await t.pump();
        await type(t, char);
        expect(d.sent.map((r) => r.$2), anyElement(equals(_key(mods, usage))));
        expect(d.sent.last.$2, _key(0));
      });
    }

    testWidgets('Ctrl yalnız ilk karaktere uygulanır', (t) async {
      final d = await keyboard(t);
      await t.tap(find.text('Ctrl'));
      await t.pump();
      await type(t, 'cv');
      final pressed = d.sent.map((r) => r.$2).where((b) => b[2] != 0);
      expect(pressed, [_key(1, 0x06), _key(0, 0x19)]);
    });

    testWidgets('Caps Lock açıkken harf doğru büyüklükte çıkar', (t) async {
      final d = await keyboard(t);
      d.emit(
        const BtInputState(
          phase: BtPhase.connected,
          host: btPc,
          capsLock: true,
        ),
      );
      await settle(t);
      await type(t, 'a');
      expect(d.sent.first.$2, _key(HidMod.shift, 0x04));
    });

    testWidgets('rapor gitmezse bağlantı kesilir', (t) async {
      final d = await keyboard(t);
      d.ok = false;
      await type(t, 'a');
      expect(d.calls.last, 'disconnect');
    });
  });

  group('kol', () {
    testWidgets('yüzey Bluetooth ile gönderir, kapanınca bırakır', (t) async {
      final (d, pad, _) = await _open(t, _live);
      await t.tap(find.text('Kol'));
      await settle(t);
      expect(find.textContaining('Steam Input'), findsOneWidget);
      await t.tap(find.text('Kolu aç'));
      await settle(t);
      await _flush(t);
      d.sent.clear();
      expect(find.byType(GamepadScreen), findsOneWidget);
      final r = t.getRect(find.byKey(const Key('padSurface')));
      final a = PadLayout.preset(PadProfile.general).places[PadControl.a]!;
      final g = await t.startGesture(
        r.topLeft + Offset(a.x * r.width, a.y * r.height),
      );
      await _flush(t);
      expect(d.sent, isNotEmpty);
      expect({for (final x in d.sent) x.$1}, {HidId.pad});
      expect(d.sent.last.$2.first & 1, 1);
      await g.up();
      await t.tap(find.byTooltip('Kol menüsü'));
      await settle(t);
      d.sent.clear();
      await t.tap(find.text('Kolu kapat'));
      await settle(t);
      await _flush(t);
      expect(find.byType(GamepadScreen), findsNothing);
      expect(d.sent, _reports(_idle));
      expect(pad.keepOn.last, isTrue);
      expect(d.calls, ['open null']);
    });

    for (final profile in [PadProfile.race, PadProfile.flight]) {
      testWidgets('${profile.name}: kapanırken gelen eğim basılı kalmaz', (
        t,
      ) async {
        final (d, pad, _) = await _open(
          t,
          _live,
          prefs: AppPrefs(padLayoutId: profile.name),
        );
        await t.tap(find.text('Kol'));
        await settle(t);
        await t.tap(find.text('Kolu aç'));
        await settle(t);
        void tilt() => pad.motionCtl.add(const GravitySample(-9, 1, 1));
        tilt();
        await _flush(t);
        final idle = [...hidIdle[HidId.pad]!];
        expect(d.sent.last.$2, isNot(idle));
        await t.tap(find.byTooltip('Kol menüsü'));
        await settle(t);
        await t.tap(find.text('Kolu kapat'));
        for (var i = 0; i < 60; i++) {
          tilt();
          await t.pump(const Duration(milliseconds: 20));
        }
        expect(find.byType(GamepadScreen), findsNothing);
        expect(d.sent.lastWhere((r) => r.$1 == HidId.pad).$2, idle);
      });
    }

    testWidgets('durma nedeni ve düğmesi duruma uyar', (t) async {
      final (d, _, _) = await _open(t, _live);
      await t.tap(find.text('Kol'));
      await settle(t);
      await t.tap(find.text('Kolu aç'));
      await settle(t);
      for (final (phase, text, call) in [
        (BtPhase.off, 'Bluetooth kapalı', 'enable'),
        (BtPhase.failed, 'Bluetooth klavye açılamadı', 'retry'),
        (BtPhase.permission, 'Bluetooth izni gerekli', 'permission'),
      ]) {
        d.emit(BtInputState(phase: phase));
        await settle(t);
        expect(find.text(text), findsOneWidget);
        await t.tap(find.text('Yeniden bağlan'));
        expect(d.calls.last, call);
      }
      d.emit(const BtInputState(phase: BtPhase.ready));
      await settle(t);
      expect(find.text('Yeniden bağlan'), findsNothing);
      expect(find.text('Kolu kapat'), findsOneWidget);
    });

    testWidgets('kopunca nedeni yazar, aynı bilgisayara bağlanır', (t) async {
      final (d, _, _) = await _open(t, _live);
      await t.tap(find.text('Kol'));
      await settle(t);
      await t.tap(find.text('Kolu aç'));
      await settle(t);
      d.emit(
        const BtInputState(
          phase: BtPhase.ready,
          host: btPc,
          notice: BtNotice.lost,
        ),
      );
      await settle(t);
      expect(find.text('Bluetooth bağlantısı koptu.'), findsOneWidget);
      await t.tap(find.text('Yeniden bağlan'));
      expect(d.calls.last, 'connect AA');
      d.emit(_live);
      await settle(t);
      expect(find.text('Bluetooth bağlantısı koptu.'), findsNothing);
    });
  });
}
