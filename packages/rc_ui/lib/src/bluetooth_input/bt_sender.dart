import 'dart:async';
import 'dart:typed_data';

import 'package:rc_core/rc_core.dart';

import '../screen/input/input_event.dart';
import 'bt_touchpad.dart';
import 'hid_reports.dart';
import 'key_layouts.dart';

/// Raporları sırayla ve aralıklı gönderir. Bekleyen fare hareketleri birleşir, düğme değişimi
/// hiç atlanmaz. Metin hiçbir yere yazılmaz.
class BtSender implements BtMouse {
  BtSender(this._send, {required this.onStuck});

  /// Android yığını dolunca raporu sessizce atabilir: aralık bunu önler.
  static const gap = Duration(milliseconds: 10);
  static const _tries = 3;

  final Future<bool> Function(int id, Uint8List report) _send;

  /// Rapor gitmiyor: tuş basılı kalmasın diye bağlantı kesilmelidir.
  final void Function() onStuck;

  final _queue = <_Item>[];
  bool _pumping = false;
  bool _open = false;

  int _mods = 0;
  final _keys = <int>[];
  int _buttons = 0;
  PadReport _pad = PadReport.neutral;

  bool capsLock = false;

  /// Bağlantı kuruldu ya da bitti; eski bağlantının raporları yenisine gitmez.
  set open(bool v) {
    if (v == _open) return;
    _open = v;
    _reset();
  }

  void _reset() {
    _queue.clear();
    _mods = _buttons = 0;
    _keys.clear();
    _pad = PadReport.neutral;
  }

  /// Bekleyenleri atar ve her şeyi bırakır.
  void releaseAll() {
    _reset();
    for (final id in HidId.all) {
      _add(_Item(id, hidIdle[id]!));
    }
  }

  // --- klavye ---

  void _keyboard([int mods = 0, int? key]) => _add(
    _Item(HidId.keyboard, keyboardReport(_mods | mods, [..._keys, ?key])),
  );

  /// Özel tuş ya da değiştirici (W3C kodu).
  void key(String code, bool down) {
    if (kHidModifiers[code] case final bit?) {
      _mods = down ? _mods | bit : _mods & ~bit;
    } else if (kHidUsages[code] case final usage?) {
      _keys.remove(usage);
      if (down && _keys.length < 6) _keys.add(usage);
    } else {
      return;
    }
    _keyboard();
  }

  void stroke(KeyStroke s) {
    var mods = s.mods;
    if (s.letter && capsLock) mods ^= HidMod.shift;
    _keyboard(mods, s.usage);
    _keyboard();
  }

  /// Metni yazar; düzende olmayan karakterleri atlar ve döndürür.
  Set<String> type(BtKeyLayout layout, String text) {
    final missing = <String>{};
    for (final r in text.replaceAll('\r\n', '\n').runes) {
      final c = String.fromCharCode(r);
      final strokes = strokesFor(layout, c);
      if (strokes == null) {
        missing.add(c);
      } else {
        strokes.forEach(stroke);
      }
    }
    return missing;
  }

  // --- fare ---

  @override
  void move(int dx, int dy) =>
      _mouse(MouseReport(buttons: _buttons, dx: dx, dy: dy));

  @override
  void wheel(int wheel, int pan) =>
      _mouse(MouseReport(buttons: _buttons, wheel: wheel, pan: pan));

  @override
  void button(PcButton b, bool down) {
    final bit = switch (b) {
      PcButton.left => 1,
      PcButton.right => 2,
      PcButton.middle => 4,
      _ => 0,
    };
    final next = down ? _buttons | bit : _buttons & ~bit;
    if (next == _buttons) return;
    _buttons = next;
    _mouse(MouseReport(buttons: next));
  }

  void _mouse(MouseReport m) {
    if (_queue.lastOrNull?.mouse case final last?
        when last.buttons == m.buttons && !_queue.last.sending) {
      _queue.last.mouse = last + m;
      return;
    }
    _add(_Item.mouse(m));
  }

  // --- kol ---

  void pad(PadReport r) {
    if (r == _pad) return;
    final same = r.buttons == _pad.buttons;
    _pad = r;
    final last = _queue.lastOrNull;
    if (same && last != null && last.id == HidId.pad && !last.sending) {
      last.data = padHidReport(r);
    } else {
      _add(_Item(HidId.pad, padHidReport(r)));
    }
  }

  // --- sıra ---

  void _add(_Item i) {
    if (!_open) return;
    _queue.add(i);
    if (!_pumping) unawaited(_pump());
  }

  Future<void> _pump() async {
    _pumping = true;
    try {
      while (_queue.isNotEmpty) {
        final item = _queue.first..sending = true;
        for (final data in item.mouse?.encode() ?? [item.data!]) {
          var ok = false;
          for (var i = 0; i < _tries && !ok; i++) {
            if (!_queue.contains(item)) break;
            ok = await _send(item.id, data);
            await Future<void>.delayed(gap);
          }
          if (!_queue.contains(item)) break;
          if (!ok) {
            _reset();
            onStuck();
            break;
          }
        }
        _queue.remove(item);
      }
    } finally {
      _pumping = false;
    }
  }
}

class _Item {
  _Item(this.id, Uint8List this.data);
  _Item.mouse(MouseReport this.mouse) : id = HidId.mouse;
  final int id;
  Uint8List? data;
  MouseReport? mouse;
  bool sending = false;
}
