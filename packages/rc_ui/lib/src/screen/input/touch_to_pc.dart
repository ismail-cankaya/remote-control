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
  TouchToPcMapper({
    required this.mode,
    Offset cursor = const Offset(.5, .5),
    this.onPinch,
  }) : _cx = cursor.dx,
       _cy = cursor.dy;

  final TouchMode mode;

  /// İki parmak arası açılınca ya da kapanınca: büyütme katı, parmakların ortasının önceki ve
  /// yeni yeri. null: iki parmak yalnız kaydırır.
  final void Function(double factor, Offset from, Offset to)? onPinch;

  static const dragThreshold = 8.0; // px
  static const longPress = Duration(milliseconds: 500);
  static const tapMax = Duration(milliseconds: 300);
  static const doubleTapGap = Duration(milliseconds: 300);
  static const wheelStep = 24.0; // px → 120

  /// İki parmak: aralığı bu kadar değişirse yakınlaştırma, ortası bu kadar kayarsa kaydırma.
  /// Hangisi önce olursa parmaklar kalkana dek o sürer.
  static const pinchThreshold = 16.0;
  static const scrollThreshold = 12.0;
  static const touchpadSpeed = 1.5;

  final _pts = <int, Offset>{};
  final _start = <int, Offset>{};
  // Dokunulan nokta dokunulduğu anda çevrilir: görüntü bu sırada kayarsa tık şaşmaz.
  (double, double) _startN = (0, 0);
  Duration _downAt = Duration.zero;
  bool _ignored = false;
  bool _dragging = false;
  bool _longFired = false;
  bool _multi = false; // gesture'da iki parmak oldu
  bool _scrolled = false;
  bool _movedPad = false;
  Offset? _scrollAvg;
  _Two _two = _Two.undecided;
  double _spread = 0; // iki parmağın arası
  Offset _mid = Offset.zero;
  Duration?
  _frameAt; // aynı karede bildirilen parmaklar birlikte değerlendirilir
  final _frame = <int>{};
  double _wx = 0, _wy = 0;
  // touchpad
  double _cx, _cy;
  Duration? _lastTapUp;
  bool _dragCandidate = false;

  /// Bu cihazın imleci en son götürdüğü yer (0–1).
  Offset get cursor => Offset(_cx, _cy);

  /// İmleci bilgisayarın başındaki oynattı: touchpad oradan sürdürür.
  set cursor(Offset p) {
    _cx = p.dx.clamp(0.0, 1.0);
    _cy = p.dy.clamp(0.0, 1.0);
  }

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
    _two = _Two.undecided;
    _frameAt = null;
    _frame.clear();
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
      if (mode == TouchMode.direct) {
        if (normalize(pos) case final n?) {
          _startN = n;
        } else {
          _ignored = true;
        }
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
    if (_pts.length >= 2) {
      _scrollAvg = _mid = _avg();
      _spread = _distance();
      _frame.clear();
      _frameAt = null;
      // Üçüncü parmak: aralık ölçülemez, yakınlaştırma biter.
      if (_pts.length > 2 && _two == _Two.pinch) _two = _Two.done;
    }
    return out;
  }

  double _distance() {
    final p = _pts.values.take(2).toList();
    return (p[0] - p[1]).distance;
  }

  List<InputEvent> move(int id, Offset pos, Duration t) {
    if (!_pts.containsKey(id) || _ignored) return const [];
    final prev = _pts[id]!;
    if (_multi && onPinch != null && _pts.length == 2) {
      return _twoFingers(id, pos, t);
    }
    _pts[id] = pos;
    if (_multi) return _two == _Two.done ? const [] : _scroll();
    return mode == TouchMode.direct
        ? _directMove(id, pos)
        : _padMove(id, pos - prev);
  }

  /// Parmakların olayları tek tek gelir. Hızlı kaydırmada ilki işlenince öteki hâlâ eski
  /// yerindedir ve ara açılmış görünür, bu yüzden karar kare tamamlanınca verilir.
  List<InputEvent> _twoFingers(int id, Offset pos, Duration t) {
    final out = <InputEvent>[];
    if (_frameAt != t || _frame.contains(id)) {
      if (_frame.isNotEmpty) out.addAll(_twoFrame());
      _frame.clear();
      _frameAt = t;
    }
    _frame.add(id);
    _pts[id] = pos;
    if (_frame.length == 2) {
      out.addAll(_twoFrame());
      _frame.clear();
    }
    return out;
  }

  List<InputEvent> _twoFrame() {
    final d = _distance(), m = _avg();
    if (_two == _Two.undecided) {
      final spread = (d - _spread).abs(), moved = (m - _mid).distance;
      if (spread > pinchThreshold && spread > moved) {
        _two = _Two.pinch;
        _scrolled = true; // iki parmak dokunuşu sayılmaz
        _spread = d;
        _mid = m;
        return const [];
      }
      if (moved <= scrollThreshold) return const [];
      _two = _Two.scroll;
    }
    if (_two == _Two.scroll) return _scroll();
    if (_two == _Two.pinch && d > 0 && _spread > 0) {
      onPinch!(d / _spread, _mid, m);
      _spread = d;
      _mid = m;
    }
    return const [];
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
      final n = _clampNorm(pos);
      return [_at(_startN), const InputButton(PcButton.left, true), _at(n)];
    }
    return [_at(_clampNorm(pos))];
  }

  /// Doğrudan kipte imleç dokunulan yere gider.
  InputMove _at((double, double) n) {
    _cx = n.$1;
    _cy = n.$2;
    return InputMove(n.$1, n.$2);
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
    // Görüntüye göre: imleç ekranda her yönde ve her büyütmede parmağın 1,5 katı gider.
    final r = videoRect;
    if (r.isEmpty) return out;
    _cx = (_cx + delta.dx * touchpadSpeed / r.width).clamp(0.0, 1.0);
    _cy = (_cy + delta.dy * touchpadSpeed / r.height).clamp(0.0, 1.0);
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
    return [
      _at(_startN),
      const InputButton(PcButton.right, true),
      const InputButton(PcButton.right, false),
    ];
  }

  List<InputEvent> up(int id, Duration t) {
    if (!_pts.containsKey(id)) return const [];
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
      return [
        _at(_startN),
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

/// İki parmak hareketinin türü.
enum _Two { undecided, scroll, pinch, done }
