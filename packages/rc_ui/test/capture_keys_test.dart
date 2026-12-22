import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

const _rCtrl = 0x11D, _lCtrl = 0x1D, _lAlt = 0x38, _lShift = 0x2A;
const _c = 0x2E, _k = 0x25;

void main() {
  late List<String> log;
  late CaptureKeys keys;

  setUp(() {
    log = [];
    keys = CaptureKeys(
      send: (e) {
        final k = e as InputKey;
        log.add('${k.code}${k.down ? '↓' : '↑'}');
      },
      onRelease: () => log.add('BIRAK'),
    );
  });

  void tap(int code) => keys
    ..key(code, true)
    ..key(code, false);

  test('scancode tablosu ortak vektörle aynı', () {
    final want = (jsonDecode(
      File('../../protocol/vectors/scan_codes.json').readAsStringSync(),
    ) as Map).cast<String, int>();
    expect({for (final e in kScanCodes.entries) e.value: e.key}, want);
    expect(kScanCodes.values.toSet(), kW3cCodes.values.toSet());
  });

  test('normal tuş olduğu gibi gider', () {
    tap(_c);
    expect(log, ['KeyC↓', 'KeyC↑']);
  });

  test('tek başına sağ Ctrl bırakır, karşıya gitmez', () {
    keys
      ..key(_rCtrl, true)
      ..key(_rCtrl, true) // basılı tutma tekrarı
      ..key(_rCtrl, false);
    expect(log, ['BIRAK']);
  });

  test('sağ Ctrl + tuş kısayol olarak gider', () {
    keys.key(_rCtrl, true);
    tap(_c);
    keys.key(_rCtrl, false);
    expect(log, ['ControlRight↓', 'KeyC↓', 'KeyC↑', 'ControlRight↑']);
  });

  test('sağ Ctrl basılıyken fare: Ctrl+tık, bırakma yok', () {
    keys
      ..key(_rCtrl, true)
      ..beforePointer()
      ..beforePointer()
      ..key(_rCtrl, false);
    expect(log, ['ControlRight↓', 'ControlRight↑']);
  });

  test('önce basılmış tuşun bırakılması sağ Ctrl\'yi kısayol yapmaz', () {
    keys
      ..key(_c, true)
      ..key(_rCtrl, true)
      ..key(_c, false)
      ..key(_rCtrl, false);
    expect(log, ['KeyC↓', 'KeyC↑', 'BIRAK']);
  });

  test('Ctrl+Alt+Shift+K bırakır, K gitmez', () {
    keys
      ..key(_lCtrl, true)
      ..key(_lAlt, true)
      ..key(_lShift, true)
      ..key(_k, true);
    expect(log, ['ControlLeft↓', 'AltLeft↓', 'ShiftLeft↓', 'BIRAK']);
  });

  test('eksik değiştiriciyle K normal tuştur', () {
    keys
      ..key(_lCtrl, true)
      ..key(_lAlt, true)
      ..key(_lShift, true)
      ..key(_lShift, false)
      ..key(_k, true);
    expect(log.last, 'KeyK↓');
  });

  test('tanınmayan kod yok sayılır; reset bekleyen sağ Ctrl\'yi unutur', () {
    keys
      ..key(0x1FF, true)
      ..key(_rCtrl, true)
      ..reset()
      ..key(_rCtrl, false);
    expect(log, isEmpty);
  });
}
