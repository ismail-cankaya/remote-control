import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

PairedAgent _pc() => agent('pc', name: 'SALON').copyWith(platform: 'windows');

void main() {
  group('gönderici', () {
    test('hareketler birleşir, sıra korunur, aynı anda tek istek', () async {
      final sent = <List<Map<String, Object?>>>[];
      var gate = Completer<void>();
      final s = NetInputSender((e) {
        sent.add(e);
        return gate.future;
      }, onResult: (_) {});
      s.move(1, 1);
      await pumpEventQueue();
      s
        ..move(2, 0)
        ..move(3, -1)
        ..button(PcButton.left, true)
        ..button(PcButton.left, true)
        ..button(PcButton.left, false)
        ..wheel(1, -2);
      await pumpEventQueue();
      expect(sent, hasLength(1));
      gate.complete();
      gate = Completer()..complete();
      await pumpEventQueue();
      expect(sent[1], [
        {'t': 'moveBy', 'dx': 5, 'dy': -1},
        {'t': 'button', 'b': 'left', 'down': true},
        {'t': 'button', 'b': 'left', 'down': false},
        {'t': 'wheel', 'dx': -240, 'dy': 120},
      ]);
      expect(sent, hasLength(2));
      s.close();
    });

    test('metin 64 karakterlik parçalar; satır sonu Enter', () async {
      final sent = <Map<String, Object?>>[];
      final s = NetInputSender((e) async => sent.addAll(e), onResult: (_) {});
      expect(s.type(BtKeyLayout.turkishQ, '${'ğ' * 65}\nb😀'), isEmpty);
      await pumpEventQueue();
      expect(
        [for (final e in sent) e['s'] ?? e['code']],
        ['ğ' * 64, 'ğ', 'Enter', 'Enter', 'b😀'],
      );
      s.close();
    });

    testWidgets('basılı tuş haber verir; kapanınca bırakılır', (t) async {
      final sent = <List<Map<String, Object?>>>[];
      final s = NetInputSender((e) async => sent.add(e), onResult: (_) {});
      s.key('ControlLeft', true);
      await t.pump(const Duration(milliseconds: 1100));
      await t.pump(const Duration(seconds: 1));
      expect(sent.skip(1), [isEmpty, isEmpty]);
      s.close();
      await t.pump();
      expect(sent.last, [
        {'t': 'releaseAll'},
      ]);
      final n = sent.length;
      s.move(1, 1);
      await t.pump(const Duration(seconds: 3));
      expect(sent, hasLength(n));
    });

    test('hata bildirilir, bekleyenler atılır, sonra yine çalışır', () async {
      Object? error = 'yok';
      var fail = true;
      final sent = <Map<String, Object?>>[];
      final s = NetInputSender((e) async {
        if (fail) throw const RcTimeoutException('input.send');
        sent.addAll(e);
      }, onResult: (e) => error = e);
      s.move(1, 1);
      await pumpEventQueue();
      expect(error, isA<RcTimeoutException>());
      fail = false;
      s.move(2, 2);
      await pumpEventQueue();
      expect(error, isNull);
      expect(sent, [
        {'t': 'moveBy', 'dx': 2, 'dy': 2},
      ]);
      s.close();
    });
  });

  group('bölüm', () {
    Future<FakeAgentSession> open(WidgetTester t, {BtInputDevice? bt}) async {
      tall(t);
      final s = FakeAgentSession(capabilities: caps(extra: {Cap.inputSend}));
      await t.pumpWidget(
        app(
          DeviceHarness(_pc(), section: DeviceSection.input),
          store: FakeStore([_pc()]),
          gateway: FakeGateway(sessions: [s]),
          btInput: bt,
        ),
      );
      await settle(t);
      return s;
    }

    testWidgets('dokunma sol tık, sürükleme hareket; yazı doğrudan gider', (
      t,
    ) async {
      final s = await open(t);
      expect(find.text('Kol'), findsNothing);
      await t.drag(
        find.byKey(const Key('btTouchpad')),
        const Offset(50, 0),
        kind: PointerDeviceKind.touch,
      );
      await t.pump();
      expect(s.inputs.map((e) => e['t']).toSet(), {'moveBy'});
      s.inputs.clear();
      await t.tap(find.byKey(const Key('btTouchpad')));
      await t.pump();
      expect([for (final e in s.inputs) e['down']], [true, false]);

      await t.tap(find.text('Klavye'));
      await settle(t);
      // Metin düzenden bağımsız gider: düzen sorulmaz.
      expect(find.text('Bilgisayarın klavye düzeni'), findsNothing);
      s.inputs.clear();
      await t.enterText(find.byKey(const Key('btTyping')), '\u200Bşimdi');
      await t.pump();
      expect(s.inputs, [
        {'t': 'text', 's': 'şimdi'},
      ]);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    });

    testWidgets('Windows kabul etmezse nedeni yazar, düzelince kalkar', (
      t,
    ) async {
      final s = await open(t, bt: FakeBtInputDevice());
      s.inputError = const RcRemoteException(RcErrorCode.unavailable, 'x', {
        'reason': 'input_blocked',
      });
      await t.tap(find.text('Sol tık'));
      await settle(t);
      expect(find.textContaining('Windows girişi kabul etmedi'), findsOne);
      await t.tap(find.text('Çalışmıyor mu?'));
      await settle(t);
      expect(find.text('Bluetooth ile kullan'), findsOne);
      await t.tap(find.text('Tamam'));
      await settle(t);
      s.inputError = null;
      await t.tap(find.text('Sol tık'));
      await settle(t);
      expect(find.textContaining('Windows girişi kabul etmedi'), findsNothing);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    });
  });

  group('tek liste', () {
    // Bluetooth hazırlanırken gösterge döner, sayfa durulmaz.
    Future<void> slide(WidgetTester t) async {
      await t.pump();
      await t.pump(const Duration(seconds: 1));
    }

    Future<void> list(
      WidgetTester t, {
      required bool up,
      FakeBtInputDevice? bt,
    }) async {
      tall(t);
      await t.pumpWidget(
        app(
          const DevicesScreen(),
          store: FakeStore([_pc()]),
          gateway: FakeGateway()..up = up,
          btInput: bt,
        ),
      );
      await settle(t);
    }

    Future<void> end(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    }

    testWidgets('ulaşılan bilgisayarda Wi-Fi, ulaşılamayanda durum', (t) async {
      await list(t, up: true);
      expect(find.text('Wi-Fi'), findsOne);
      expect(find.text('Ekran'), findsOne);
      await end(t);
      await list(t, up: false);
      expect(find.text('Ulaşılamıyor'), findsOne);
      await end(t);
    });

    testWidgets("Bluetooth'la eşli bilgisayar tek satırdır; kısayolları "
        "Bluetooth'tan bağlanır", (t) async {
      final bt = FakeBtInputDevice()
        ..paired = const [
          BtHost('AA', 'salon', computer: true),
          BtHost('CC', 'OFIS', computer: true),
        ];
      await list(t, up: false, bt: bt);
      expect(find.text("Wi-Fi'de yok, Bluetooth'la eşli"), findsOne);
      expect(find.text('salon'), findsNothing);
      expect(find.text('OFIS'), findsOne); // yalnız Bluetooth'la eşli
      expect(find.text('Bluetooth ile kumanda'), findsNothing);

      await t.tap(find.text('Fare ve klavye'));
      await slide(t);
      const pc = BtHost('AA', 'salon', computer: true);
      bt.emit(const BtInputState(phase: BtPhase.ready, hosts: [pc]));
      await t.pump();
      await t.pump();
      expect(bt.calls.last, 'connect AA');
      // Kullanıcı kestikten sonra kendiliğinden yeniden bağlanmaz.
      bt.emit(const BtInputState(phase: BtPhase.connecting, host: pc));
      await t.pump();
      bt.calls.clear();
      bt.emit(const BtInputState(phase: BtPhase.ready, hosts: [pc]));
      await t.pump();
      await t.pump();
      expect(bt.calls, isEmpty);
      await end(t);
    });

    testWidgets('ulaşılamayan bilgisayarın sayfasında Bluetooth yolu', (
      t,
    ) async {
      tall(t);
      await t.pumpWidget(
        app(
          DeviceHarness(_pc()),
          store: FakeStore([_pc()]),
          gateway: FakeGateway(
            openError: const RcUnreachableException('x', 1, 'y'),
          )..up = false,
          btInput: FakeBtInputDevice(),
        ),
      );
      await settle(t);
      expect(find.text('Bluetooth ile kullanın'), findsOne);
      await t.tap(find.text('Oyun kolu'));
      await slide(t);
      expect(find.byType(BluetoothInputPage), findsOne);
      await end(t);
    });

    test('eşli adı birden çoksa seçilmez', () {
      const a = BtHost('1', 'PC', computer: true);
      const b = BtHost('2', 'pc', computer: true);
      expect(btComputerNamed('pc', [a]), a);
      expect(btComputerNamed('pc', [a, b]), isNull);
      expect(btComputerNamed('pc', [const BtHost('3', 'pc')]), isNull);
    });
  });
}
