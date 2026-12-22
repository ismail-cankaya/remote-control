import 'dart:typed_data';

import 'package:rc_core/rc_core.dart';

/// Rapor kimlikleri (ADR-0041 §3).
abstract final class HidId {
  static const keyboard = 1, mouse = 2, pad = 3;
  static const all = [keyboard, mouse, pad];
}

/// Klavye, fare ve kol tek tanımdadır: bilgisayar tanımı saklayabildiği için sekmeye göre
/// değişmez. Değişirse bilgisayarda yeniden eşleme gerekebilir.
final Uint8List hidDescriptor = Uint8List.fromList(const [
  // Klavye: değiştiriciler, boş bayt, 6 tuş; çıkış: ışıklar.
  0x05, 0x01, 0x09, 0x06, 0xA1, 0x01, 0x85, HidId.keyboard,
  0x05, 0x07, 0x19, 0xE0, 0x29, 0xE7, 0x15, 0x00, 0x25, 0x01, //
  0x75, 0x01, 0x95, 0x08, 0x81, 0x02,
  0x75, 0x08, 0x95, 0x01, 0x81, 0x01,
  0x05, 0x08, 0x19, 0x01, 0x29, 0x05, 0x75, 0x01, 0x95, 0x05, 0x91, 0x02,
  0x75, 0x03, 0x95, 0x01, 0x91, 0x01,
  0x05, 0x07, 0x19, 0x00, 0x29, 0x73, 0x15, 0x00, 0x25, 0x73, //
  0x75, 0x08, 0x95, 0x06, 0x81, 0x00,
  0xC0,
  // Fare: 3 düğme, 16 bit x ve y, tekerlek, yatay tekerlek.
  0x05, 0x01, 0x09, 0x02, 0xA1, 0x01, 0x85, HidId.mouse,
  0x09, 0x01, 0xA1, 0x00,
  0x05, 0x09, 0x19, 0x01, 0x29, 0x03, 0x15, 0x00, 0x25, 0x01, //
  0x75, 0x01, 0x95, 0x03, 0x81, 0x02,
  0x75, 0x05, 0x95, 0x01, 0x81, 0x01,
  0x05, 0x01, 0x09, 0x30, 0x09, 0x31, 0x16, 0x01, 0x80, 0x26, 0xFF, 0x7F, //
  0x75, 0x10, 0x95, 0x02, 0x81, 0x06,
  0x09, 0x38, 0x15, 0x81, 0x25, 0x7F, 0x75, 0x08, 0x95, 0x01, 0x81, 0x06,
  0x05, 0x0C, 0x0A, 0x38, 0x02, 0x95, 0x01, 0x81, 0x06,
  0xC0, 0xC0,
  // Kol: 16 düğme, yön tuşu (8 = boşta), iki çubuk (X Y, Z Rz), iki tetik (Rx Ry).
  0x05, 0x01, 0x09, 0x05, 0xA1, 0x01, 0x85, HidId.pad,
  0x05, 0x09, 0x19, 0x01, 0x29, 0x10, 0x15, 0x00, 0x25, 0x01, //
  0x75, 0x01, 0x95, 0x10, 0x81, 0x02,
  0x05, 0x01, 0x09, 0x39, 0x15, 0x00, 0x25, 0x07, //
  0x35, 0x00, 0x46, 0x3B, 0x01, 0x65, 0x14, //
  0x75, 0x04, 0x95, 0x01, 0x81, 0x42,
  0x65, 0x00, 0x45, 0x00, 0x75, 0x04, 0x95, 0x01, 0x81, 0x01,
  0x09, 0x30, 0x09, 0x31, 0x09, 0x32, 0x09, 0x35, //
  0x16, 0x01, 0x80, 0x26, 0xFF, 0x7F, 0x75, 0x10, 0x95, 0x04, 0x81, 0x02,
  0x09, 0x33, 0x09, 0x34, //
  0x15, 0x00, 0x26, 0xFF, 0x00, 0x75, 0x08, 0x95, 0x02, 0x81, 0x02,
  0xC0,
]);

/// Değiştirici bitleri.
abstract final class HidMod {
  static const ctrl = 0x01, shift = 0x02, alt = 0x04, win = 0x08;
  static const altGr = 0x40;
}

Uint8List keyboardReport(int mods, Iterable<int> keys) {
  final b = Uint8List(8)..[0] = mods;
  var i = 2;
  for (final k in keys.take(6)) {
    b[i++] = k;
  }
  return b;
}

/// Fare hareketi; [wheel] yukarı, [pan] sağa artıdır (çentik).
class MouseReport {
  const MouseReport({
    this.buttons = 0,
    this.dx = 0,
    this.dy = 0,
    this.wheel = 0,
    this.pan = 0,
  });

  static const _xy = 32767, _w = 127;

  final int buttons, dx, dy, wheel, pan;

  bool get still => dx == 0 && dy == 0 && wheel == 0 && pan == 0;

  MouseReport operator +(MouseReport o) => MouseReport(
    buttons: o.buttons,
    dx: dx + o.dx,
    dy: dy + o.dy,
    wheel: wheel + o.wheel,
    pan: pan + o.pan,
  );

  /// Tek rapora sığmayan hareket bölünür.
  List<Uint8List> encode() {
    final out = <Uint8List>[];
    var (x, y, w, p) = (dx, dy, wheel, pan);
    do {
      final (cx, cy) = (x.clamp(-_xy, _xy), y.clamp(-_xy, _xy));
      final (cw, cp) = (w.clamp(-_w, _w), p.clamp(-_w, _w));
      out.add(
        (ByteData(7)
              ..setUint8(0, buttons)
              ..setInt16(1, cx, Endian.little)
              ..setInt16(3, cy, Endian.little)
              ..setInt8(5, cw)
              ..setInt8(6, cp))
            .buffer
            .asUint8List(),
      );
      x -= cx;
      y -= cy;
      w -= cw;
      p -= cp;
    } while (x != 0 || y != 0 || w != 0 || p != 0);
    return out;
  }
}

/// HID düğme sırası: Xbox kolunun DirectInput'taki sırasıyla aynı (A B X Y LB RB Back Start
/// L3 R3), sonra ana düğme.
const _padButtons = [
  PadButton.a,
  PadButton.b,
  PadButton.x,
  PadButton.y,
  PadButton.lb,
  PadButton.rb,
  PadButton.back,
  PadButton.start,
  PadButton.l3,
  PadButton.r3,
  PadButton.guide,
];

Uint8List padHidReport(PadReport r) {
  bool on(PadButton b) => r.buttons & b.bit != 0;
  var buttons = 0;
  for (final (i, b) in _padButtons.indexed) {
    if (on(b)) buttons |= 1 << i;
  }
  final x = (on(PadButton.right) ? 1 : 0) - (on(PadButton.left) ? 1 : 0);
  final y = (on(PadButton.down) ? 1 : 0) - (on(PadButton.up) ? 1 : 0);
  // Kuzeyden saat yönünde 0–7; 8 boşta.
  final hat = const [
    [7, 0, 1],
    [6, 8, 2],
    [5, 4, 3],
  ][y + 1][x + 1];
  int axis(int v) => v.clamp(-32767, 32767);
  return (ByteData(13)
        ..setUint16(0, buttons, Endian.little)
        ..setUint8(2, hat)
        // HID'de aşağı artıdır.
        ..setInt16(3, axis(r.lx), Endian.little)
        ..setInt16(5, -axis(r.ly), Endian.little)
        ..setInt16(7, axis(r.rx), Endian.little)
        ..setInt16(9, -axis(r.ry), Endian.little)
        ..setUint8(11, r.lt)
        ..setUint8(12, r.rt))
      .buffer
      .asUint8List();
}

/// Bütün tuş ve düğmeler bırakılmış.
final Map<int, Uint8List> hidIdle = {
  HidId.keyboard: keyboardReport(0, const []),
  HidId.mouse: const MouseReport().encode().single,
  HidId.pad: padHidReport(PadReport.neutral),
};
