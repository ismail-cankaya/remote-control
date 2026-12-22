import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

const ms = Duration(milliseconds: 1);

List<Map<String, Object?>> js(List<InputEvent> es) => [
  for (final e in es) e.toJson(),
];

Map<String, Object?> mv(double x, double y) => {'t': 'move', 'x': x, 'y': y};
Map<String, Object?> btn(String b, bool down) => {
  't': 'button',
  'b': b,
  'down': down,
};

void main() {
  // Görüntü alanı 200×100, video 200×100 (letterbox yok).
  TouchToPcMapper direct() =>
      TouchToPcMapper(mode: TouchMode.direct)
        ..setViewport(const Size(200, 100), const Size(200, 100));

  test('direct tap clicks at position', () {
    final m = direct();
    expect(m.down(1, const Offset(100, 50), Duration.zero), isEmpty);
    expect(js(m.up(1, ms * 80)), [
      mv(0.5, 0.5),
      btn('left', true),
      btn('left', false),
    ]);
  });

  test('direct long press right clicks', () {
    final m = direct();
    m.down(1, const Offset(50, 25), Duration.zero);
    expect(m.tick(ms * 300), isEmpty);
    expect(js(m.tick(ms * 520)), [
      mv(0.25, 0.25),
      btn('right', true),
      btn('right', false),
    ]);
    expect(m.tick(ms * 900), isEmpty, reason: 'bir kez');
    expect(m.up(1, ms * 1000), isEmpty, reason: 'sol tıklama olmaz');
  });

  test('direct drag holds left button after threshold', () {
    final m = direct();
    m.down(1, const Offset(20, 20), Duration.zero);
    expect(m.move(1, const Offset(25, 20), ms * 10), isEmpty, reason: '< 8 px');
    expect(js(m.move(1, const Offset(40, 20), ms * 20)), [
      mv(0.1, 0.2),
      btn('left', true),
      mv(0.2, 0.2),
    ]);
    expect(js(m.move(1, const Offset(60, 40), ms * 30)), [mv(0.3, 0.4)]);
    expect(m.tick(ms * 900), isEmpty, reason: 'sürüklemede uzun basma yok');
    expect(js(m.up(1, ms * 1000)), [btn('left', false)]);
  });

  test('cancel releases a held drag and resets', () {
    final m = direct();
    expect(m.idle, isTrue);
    m.down(1, const Offset(20, 20), Duration.zero);
    m.move(1, const Offset(40, 20), ms * 20); // sürükleme: sol basılı
    expect(m.idle, isFalse);
    expect(js(m.cancel()), [btn('left', false)]);
    expect(m.idle, isTrue);
    expect(
      m.up(1, ms * 100),
      isEmpty,
      reason: 'iptalden sonra parmak kalkışı yok sayılır',
    );
    expect(m.cancel(), isEmpty, reason: 'basılı düğme yokken boş');
  });

  test('idle only when every finger lifted', () {
    final m = direct();
    m.down(1, const Offset(20, 20), Duration.zero);
    m.down(2, const Offset(80, 20), ms * 10);
    m.up(1, ms * 50);
    expect(m.idle, isFalse);
    m.up(2, ms * 60);
    expect(m.idle, isTrue);
  });

  test('two finger scroll emits wheel 120 per 24px', () {
    for (final mode in TouchMode.values) {
      final m = TouchToPcMapper(mode: mode)
        ..setViewport(const Size(200, 100), const Size(200, 100));
      m.down(1, const Offset(50, 20), Duration.zero);
      m.down(2, const Offset(80, 20), ms * 10);
      final out = <InputEvent>[
        ...m.move(1, const Offset(50, 40), ms * 20),
        ...m.move(2, const Offset(80, 40), ms * 20), // ortalama +20 px
        ...m.move(1, const Offset(50, 68), ms * 30),
        ...m.move(2, const Offset(80, 68), ms * 30), // ortalama +48 px
      ];
      expect(js(out), [
        {'t': 'wheel', 'dx': 0, 'dy': 120},
        {'t': 'wheel', 'dx': 0, 'dy': 120},
      ], reason: mode.name);
      expect(m.up(1, ms * 40), isEmpty);
      expect(m.up(2, ms * 50), isEmpty, reason: 'kaydırma tıklama değil');
    }
  });

  test('touchpad moves cursor relatively and clamps', () {
    final m = TouchToPcMapper(mode: TouchMode.touchpad)
      ..setViewport(const Size(200, 100), const Size(200, 100));
    m.down(1, const Offset(100, 50), Duration.zero);
    // 20 px sağa × 1,5 / 200 = +0,15
    expect(js(m.move(1, const Offset(120, 50), ms * 10)), [mv(0.65, 0.5)]);
    // 400 px sağa: 1'e sıkışır; 40 px aşağı × 1,5 / 100 = +0,6 → 1
    expect(js(m.move(1, const Offset(520, 90), ms * 20)), [mv(1.0, 1.0)]);
    expect(m.up(1, ms * 30), isEmpty, reason: 'hareket tıklama değil');
    // Tek dokunuş: imleç konumunda sol tıklama.
    m.down(1, const Offset(10, 10), ms * 1000);
    expect(js(m.up(1, ms * 1080)), [btn('left', true), btn('left', false)]);
  });

  test('touchpad two finger tap right clicks', () {
    final m = TouchToPcMapper(mode: TouchMode.touchpad)
      ..setViewport(const Size(200, 100), const Size(200, 100));
    m.down(1, const Offset(50, 50), Duration.zero);
    m.down(2, const Offset(80, 50), ms * 20);
    expect(m.up(1, ms * 100), isEmpty);
    expect(js(m.up(2, ms * 110)), [btn('right', true), btn('right', false)]);
  });

  test('touchpad double tap and drag holds left button', () {
    final m = TouchToPcMapper(mode: TouchMode.touchpad)
      ..setViewport(const Size(200, 100), const Size(200, 100));
    m.down(1, const Offset(100, 50), Duration.zero);
    m.up(1, ms * 60); // tıklama
    m.down(1, const Offset(100, 50), ms * 150);
    expect(js(m.move(1, const Offset(120, 50), ms * 170)), [
      btn('left', true),
      mv(0.65, 0.5),
    ]);
    expect(js(m.up(1, ms * 300)), [btn('left', false)]);
  });

  test('letterbox touch outside video ignored', () {
    // 300×100 alan, 200×100 video → 50 px yan boşluk; video [50,250].
    final m = TouchToPcMapper(mode: TouchMode.direct)
      ..setViewport(const Size(300, 100), const Size(200, 100));
    m.down(1, const Offset(20, 50), Duration.zero);
    expect(m.move(1, const Offset(120, 50), ms * 10), isEmpty);
    expect(m.tick(ms * 700), isEmpty);
    expect(m.up(1, ms * 800), isEmpty);
    m.down(1, const Offset(150, 50), ms * 1000);
    expect(js(m.up(1, ms * 1050)).first, mv(0.5, 0.5));
  });

  test('mapperFor: Android hedefi', () {
    expect(
      mapperFor(ControllerKind.touch, ScreenTarget.windows),
      isA<TouchToPcMapper>(),
    );
    expect(
      mapperFor(ControllerKind.pointer, ScreenTarget.windows),
      isA<PointerToPcMapper>(),
    );
    expect(
      mapperFor(ControllerKind.touch, ScreenTarget.android),
      isA<TouchToAndroidMapper>(),
    );
    expect(
      mapperFor(ControllerKind.pointer, ScreenTarget.android),
      isA<PointerToPcMapper>(),
    );
  });

  test('touch→android: sol düğme basılı kalır, ikinci parmak yok sayılır', () {
    final m = TouchToAndroidMapper()
      ..setViewport(const Size(100, 200), const Size(100, 200));
    expect(js(m.down(1, const Offset(50, 100))), [
      mv(0.5, 0.5),
      {'t': 'button', 'b': 'left', 'down': true},
    ]);
    expect(m.down(2, const Offset(10, 10)), isEmpty);
    expect(js(m.move(1, const Offset(50, 300))), [mv(0.5, 1.0)]);
    expect(m.move(2, const Offset(20, 20)), isEmpty);
    expect(m.up(2), isEmpty);
    expect(js(m.up(1)), [
      {'t': 'button', 'b': 'left', 'down': false},
    ]);
    expect(m.down(3, const Offset(500, 500)), isEmpty, reason: 'video dışı');
  });

  test('pointer mapper: move, buttons, wheel notches', () {
    final m = PointerToPcMapper()
      ..setViewport(const Size(300, 100), const Size(200, 100));
    expect(js(m.move(const Offset(150, 25))), [mv(0.5, 0.25)]);
    expect(m.move(const Offset(10, 25)), isEmpty, reason: 'video dışı');
    expect(js(m.button(PcButton.middle, true)), [btn('middle', true)]);
    // Flutter: dy +100 = bir çentik aşağı → protokolde -120.
    expect(js(m.scroll(const Offset(0, 100))), [
      {'t': 'wheel', 'dx': 0, 'dy': -120},
    ]);
    expect(js(m.scroll(const Offset(50, -50))), [
      {'t': 'wheel', 'dx': 60, 'dy': 60},
    ]);
  });

  test('physical keys map to w3c codes', () {
    expect(w3cCode(PhysicalKeyboardKey.keyA), 'KeyA');
    expect(w3cCode(PhysicalKeyboardKey.controlLeft), 'ControlLeft');
    expect(w3cCode(PhysicalKeyboardKey.arrowUp), 'ArrowUp');
    expect(w3cCode(PhysicalKeyboardKey.f12), 'F12');
    expect(w3cCode(PhysicalKeyboardKey.numpad0), 'Numpad0');
    expect(w3cCode(PhysicalKeyboardKey.intlBackslash), 'IntlBackslash');
    expect(w3cCode(PhysicalKeyboardKey.fn), isNull);
    // Go tablosuyla (internal/screen/input/keys.go) aynı küme: 26 harf + 10 rakam +
    // 10 numpad rakamı + F1–F24 + 46 özel tuş.
    expect(kW3cCodes, hasLength(26 + 10 + 10 + 24 + 46));
  });

  test('yan düğme olayı Windows vektörüyle aynı', () {
    final v = jsonDecode(
      File('../../protocol/vectors/input/windows/button_back.json')
          .readAsStringSync(),
    ) as Map;
    expect(
      jsonDecode(jsonEncode(const InputButton(PcButton.back, true).toJson())),
      v['message'],
    );
  });

  test('input events encode like protocol vectors', () {
    final dir = Directory('../../protocol/vectors/input');
    final vectors = {
      for (final f in dir.listSync().whereType<File>())
        f.uri.pathSegments.last:
            (jsonDecode(f.readAsStringSync()) as Map)['message'],
    };
    final s = (vectors['text.json']! as Map)['s']! as String;
    final cases = <String, InputEvent>{
      'move.json': const InputMove(0.5, 0.25),
      'button.json': const InputButton(PcButton.left, true),
      'wheel.json': const InputWheel(0, 120),
      'key.json': const InputKey('ControlLeft', false),
      'text.json': InputText(s),
      'release_all.json': const InputReleaseAll(),
    };
    expect(vectors.keys.toSet(), cases.keys.toSet());
    for (final MapEntry(:key, :value) in cases.entries) {
      expect(jsonDecode(jsonEncode(value.toJson())), vectors[key], reason: key);
    }
  });
}
