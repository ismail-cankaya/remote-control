import 'dart:ui';

import 'input_event.dart';
import 'mapper.dart';

/// Dokunmatik kip.
enum TouchMode {
  /// Parmak neredeyse imleç oradadır.
  direct,

  /// Ekran dokunmatik yüzeydir; imleç göreli taşınır.
  touchpad,
}

/// Dokunmatik kumandanın (telefon) olaylarını PC fare olaylarına çevirir. Zaman, olayın
/// geldiği andır (`PointerEvent.timeStamp`); uzun basma için arayüz [tick] çağırır.
class TouchToPcMapper extends InputMapper {
  TouchToPcMapper({required this.mode});

  final TouchMode mode;

  static const dragThreshold = 8.0; // px
  static const longPress = Duration(milliseconds: 500);
  static const tapMax = Duration(milliseconds: 300);
  static const doubleTapGap = Duration(milliseconds: 300);
  static const wheelStep = 24.0; // px → 120
  static const touchpadSpeed = 1.5;

  final _pts = <int, Offset>{};
  final _start = <int, Offset>{};
  Duration _downAt = Duration.zero;
  bool _ignored = false;
  bool _dragging = false;
  bool _longFired = false;
  bool _multi = false; // gesture'da iki parmak oldu
  bool _scrolled = false;
  bool _movedPad = false;
  Offset? _scrollAvg;
  double _wx = 0, _wy = 0;
  // touchpad
  double _cx = 0.5, _cy = 0.5;
  Duration? _lastTapUp;
  bool _dragCandidate = false;

  /// Touchpad kipinde imleç konumu.
  (double, double) get cursor => (_cx, _cy);

  /// Ekranda parmak yok.
  bool get idle => _pts.isEmpty;

  /// Süren hareketi bırakır (kip değişimi, yayının durması): sürükleme basılı tuttuğu sol
  /// düğmeyi bırakır; kalan parmakların sonraki olayları yok sayılır.
  List<InputEvent> cancel() {
    final out = <InputEvent>[
      if (_dragging) const InputButton(PcButton.left, false),
    ];
    _pts.clear();
    _start.clear();
    _lastTapUp = null;
    _reset();
    return out;
  }

  bool _moved(int id) => (_pts[id]! - _start[id]!).distance > dragThreshold;

  void _reset() {
    _ignored = _dragging = _longFired = _multi = _scrolled = _movedPad = false;
    _dragCandidate = false;
    _scrollAvg = null;
    _wx = _wy = 0;
  }

  Offset _avg() {
    var s = Offset.zero;
    for (final p in _pts.values) {
      s += p;
    }
    return s / _pts.length.toDouble();
  }

  List<InputEvent> down(int id, Offset pos, Duration t) {
    final out = <InputEvent>[];
    if (_pts.isEmpty) {
      _reset();
      _downAt = t;
      if (mode == TouchMode.direct && normalize(pos) == null) {
        _ignored = true;
      }
      if (mode == TouchMode.touchpad &&
          _lastTapUp != null &&
          t - _lastTapUp! <= doubleTapGap) {
        _dragCandidate = true;
      }
    } else if (!_ignored) {
      // İkinci parmak: kaydırma/iki parmak dokunuşu; basılı sol düğme bırakılır.
      if (_dragging) {
        out.add(const InputButton(PcButton.left, false));
        _dragging = false;
      }
      _multi = true;
      _dragCandidate = false;
    }
    _pts[id] = pos;
    _start[id] = pos;
    if (_pts.length >= 2) _scrollAvg = _avg();
    return out;
  }

  List<InputEvent> move(int id, Offset pos, Duration t) {
    if (!_pts.containsKey(id) || _ignored) return const [];
    final prev = _pts[id]!;
    _pts[id] = pos;
    if (_multi) return _scroll();
    return mode == TouchMode.direct
        ? _directMove(id, pos)
        : _padMove(id, pos - prev);
  }

  List<InputEvent> _scroll() {
    if (_pts.length < 2) return const [];
    final a = _avg();
    final d = a - (_scrollAvg ?? a);
    _scrollAvg = a;
    _wx += d.dx;
    _wy += d.dy;
    final out = <InputEvent>[];
    while (_wy.abs() >= wheelStep || _wx.abs() >= wheelStep) {
      var dx = 0, dy = 0;
      if (_wy.abs() >= wheelStep) {
        dy = _wy > 0 ? 120 : -120;
        _wy -= _wy > 0 ? wheelStep : -wheelStep;
      }
      if (_wx.abs() >= wheelStep) {
        dx = _wx > 0 ? -120 : 120; // içerik parmakla birlikte kayar
        _wx -= _wx > 0 ? wheelStep : -wheelStep;
      }
      out.add(InputWheel(dx, dy));
      _scrolled = true;
    }
    return out;
  }

  List<InputEvent> _directMove(int id, Offset pos) {
    if (_longFired) return const [];
    if (!_dragging) {
      if (!_moved(id)) return const [];
      _dragging = true;
      final s = normalize(_start[id]!)!;
      final n = _clampNorm(pos);
      return [
        InputMove(s.$1, s.$2),
        const InputButton(PcButton.left, true),
        InputMove(n.$1, n.$2),
      ];
    }
    final n = _clampNorm(pos);
    return [InputMove(n.$1, n.$2)];
  }

  (double, double) _clampNorm(Offset p) {
    final r = videoRect;
    return (
      ((p.dx - r.left) / r.width).clamp(0.0, 1.0),
      ((p.dy - r.top) / r.height).clamp(0.0, 1.0),
    );
  }

  List<InputEvent> _padMove(int id, Offset delta) {
    final out = <InputEvent>[];
    if (!_movedPad) {
      if (!_moved(id)) return const [];
      _movedPad = true;
      delta = _pts[id]! - _start[id]!; // eşiğe kadar biriken hareket
      if (_dragCandidate) {
        _dragging = true;
        out.add(const InputButton(PcButton.left, true));
      }
    }
    final a = area;
    if (a.isEmpty) return out;
    _cx = (_cx + delta.dx * touchpadSpeed / a.width).clamp(0.0, 1.0);
    _cy = (_cy + delta.dy * touchpadSpeed / a.height).clamp(0.0, 1.0);
    out.add(InputMove(_round(_cx), _round(_cy)));
    return out;
  }

  static double _round(double v) => (v * 1e6).roundToDouble() / 1e6;

  /// Uzun basma (doğrudan kip): parmak ≥ 500 ms kımıldamadan durursa sağ tıklama.
  List<InputEvent> tick(Duration t) {
    if (mode != TouchMode.direct ||
        _ignored ||
        _pts.length != 1 ||
        _multi ||
        _dragging ||
        _longFired ||
        t - _downAt < longPress) {
      return const [];
    }
    _longFired = true;
    final s = normalize(_start.values.first)!;
    return [
      InputMove(s.$1, s.$2),
      const InputButton(PcButton.right, true),
      const InputButton(PcButton.right, false),
    ];
  }

  List<InputEvent> up(int id, Duration t) {
    if (!_pts.containsKey(id)) return const [];
    final startPos = _start[id]!;
    final moved = _moved(id);
    _pts.remove(id);
    _start.remove(id);
    final last = _pts.isEmpty;
    if (_ignored) return const [];
    final out = <InputEvent>[];
    if (_multi) {
      // Son parmak kalkınca: kaydırılmadıysa ve kısa sürdüyse iki parmak dokunuşu.
      if (last &&
          mode == TouchMode.touchpad &&
          !_scrolled &&
          t - _downAt <= tapMax + longPress) {
        out
          ..add(const InputButton(PcButton.right, true))
          ..add(const InputButton(PcButton.right, false));
      }
      if (last) _lastTapUp = null;
      return out;
    }
    if (!last) return out;
    if (_dragging) {
      _dragging = false;
      _lastTapUp = null;
      return [const InputButton(PcButton.left, false)];
    }
    if (mode == TouchMode.direct) {
      if (_longFired || moved) return const [];
      if (t - _downAt >= longPress) {
        return tick(t); // zamanlayıcı kaçtıysa
      }
      final n = normalize(startPos)!;
      return [
        InputMove(n.$1, n.$2),
        const InputButton(PcButton.left, true),
        const InputButton(PcButton.left, false),
      ];
    }
    // touchpad
    if (_movedPad || t - _downAt > tapMax) {
      _lastTapUp = null;
      return const [];
    }
    _lastTapUp = t;
    return const [
      InputButton(PcButton.left, true),
      InputButton(PcButton.left, false),
    ];
  }
}
