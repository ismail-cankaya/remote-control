import 'dart:async';
import 'dart:typed_data';

import 'package:rc_core/rc_core.dart';

/// Kol durumunu kayıplı kanala yazar: değişince hemen ve iki kez daha, değişmese de 100 ms'de
/// bir (protocol/README.md §11).
class PadSender {
  PadSender(this._send) {
    _timer = Timer.periodic(tick, (_) => _onTick());
  }

  static const tick = Duration(milliseconds: 16);
  static const _repeats = 2;
  static const _idleTicks = 6; // 96 ms

  final void Function(Uint8List) _send;
  late final Timer _timer;
  PadReport _last = PadReport.neutral;
  int _seq = 0;
  int _left = 0;
  int _idle = 0;

  void update(PadReport r) {
    if (r == _last) return;
    _last = r;
    _left = _repeats;
    _write();
  }

  void _onTick() {
    if (_left > 0) {
      _left--;
    } else if (++_idle < _idleTicks) {
      return;
    }
    _write();
  }

  void _write() {
    _idle = 0;
    _send(_last.encode(++_seq));
  }

  /// Son sözü bırakılmış düğmelerdir.
  void close() {
    _timer.cancel();
    _last = PadReport.neutral;
    _write();
  }
}
