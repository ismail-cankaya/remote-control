import 'dart:ui';

import '../screen/input/input_event.dart';

/// Dokunmatik yüzeyin ürettiği fare olayları.
abstract class BtMouse {
  void move(int dx, int dy);
  void wheel(int wheel, int pan);
  void button(PcButton b, bool down);
}

/// Parmak hareketini göreli fareye çevirir: dokunma sol tık, iki parmakla dokunma sağ tık, iki
/// parmakla sürükleme kaydırma, dokunup hemen yeniden basarak sürükleme taşıma.
class BtTouchpad {
  BtTouchpad(this._out);

  static const threshold = 8.0; // px
  static const tapMax = Duration(milliseconds: 300);
  static const doubleTapGap = Duration(milliseconds: 300);
  static const speed = 1.6;
  static const wheelStep = 24.0; // px

  final BtMouse _out;
  final _pts = <int, Offset>{};
  final _start = <int, Offset>{};
  Duration _downAt = Duration.zero;
  Duration? _tapAt;
  int _fingers = 0;
  bool _moved = false, _dragging = false, _candidate = false;
  Offset _rest = Offset.zero, _scroll = Offset.zero;

  void down(int id, Offset p, Duration t) {
    if (_pts.isEmpty) {
      _downAt = t;
      _fingers = 0;
      _moved = false;
      _rest = _scroll = Offset.zero;
      final last = _tapAt;
      _candidate = last != null && t - last <= doubleTapGap;
      _tapAt = null;
    } else {
      _drop();
      _candidate = false;
    }
    _pts[id] = _start[id] = p;
    if (_pts.length > _fingers) _fingers = _pts.length;
  }

  void move(int id, Offset p) {
    final prev = _pts[id];
    if (prev == null) return;
    var d = p - prev;
    _pts[id] = p;
    if (!_moved) {
      if ((p - _start[id]!).distance <= threshold) return;
      _moved = true;
      d = p - _start[id]!;
      if (_candidate && _fingers == 1) {
        _dragging = true;
        _out.button(PcButton.left, true);
      }
    }
    if (_fingers == 1) {
      _rest += d * speed;
      final (x, y) = (_rest.dx.truncate(), _rest.dy.truncate());
      if (x == 0 && y == 0) return;
      _rest -= Offset(x.toDouble(), y.toDouble());
      _out.move(x, y);
    } else if (_pts.length > 1) {
      // Parmakların ortalaması; içerik parmakla birlikte kayar.
      _scroll += d / _pts.length.toDouble();
      final (x, y) = (_scroll.dx ~/ wheelStep, _scroll.dy ~/ wheelStep);
      if (x == 0 && y == 0) return;
      _scroll -= Offset(x * wheelStep, y * wheelStep);
      _out.wheel(y, -x);
    }
  }

  void up(int id, Duration t) {
    if (_pts.remove(id) == null) return;
    _start.remove(id);
    if (_pts.isNotEmpty) return;
    if (_dragging) return _drop();
    if (_moved || t - _downAt > tapMax || _fingers > 2) return;
    final b = _fingers == 2 ? PcButton.right : PcButton.left;
    _out
      ..button(b, true)
      ..button(b, false);
    if (b == PcButton.left) _tapAt = t;
  }

  void _drop() {
    if (!_dragging) return;
    _dragging = false;
    _out.button(PcButton.left, false);
  }

  /// Süren hareketi bırakır.
  void cancel() {
    _drop();
    _pts.clear();
    _start.clear();
    _tapAt = null;
  }
}
