import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:rc_core/rc_core.dart';

import 'pad_layout.dart';

/// Hareket algılayıcısının ekran yönüne çevrilmiş örneği: x sağ, y yukarı, z ekrandan dışarı.
/// [gravity] yukarıyı gösterir (m/sn²), [gyro] açısal hızdır (rad/sn).
sealed class MotionSample {
  const MotionSample(this.x, this.y, this.z);
  final double x, y, z;
}

final class GravitySample extends MotionSample {
  const GravitySample(super.x, super.y, super.z);
}

final class GyroSample extends MotionSample {
  const GyroSample(super.x, super.y, super.z);
}

/// Dokunma ve hareketten kolun tam durumunu üretir (ADR-0040 §2). Arayüzden bağımsızdır.
class PadInput extends ChangeNotifier {
  PadInput(this._layout);

  /// Çubuğun ortasında yok sayılan bölge.
  static const stickDeadZone = 0.08;

  /// Eğmede yok sayılan açı (derece).
  static const tiltDeadZone = 2.0;

  /// Bundan yavaş dönüş el titremesidir (rad/sn): telefon dururken nişan kaymaz.
  static const gyroNoise = 0.03;

  /// Bu hızda çubuk sonuna gelir (hassasiyet 1).
  static const gyroFull = 3.0;

  /// Oyunların kendi ölü bölgesi: küçük dönüş de hissedilsin diye çubuk buradan başlar.
  static const gyroFloor = 0.2;

  /// Parça kenarının dışında da kabul edilen pay.
  static const _slop = 6.0;

  PadLayout _layout;
  PadLayout get layout => _layout;
  set layout(PadLayout l) {
    if (l == _layout) return;
    _layout = l;
    _rects = l.rects(_area);
    releaseAll();
  }

  Size _area = Size.zero;
  Map<PadControl, Rect> _rects = const {};
  Map<PadControl, Rect> get rects => _rects;

  /// Yerleşim sırasında çağrılır; basılı düğme varsa bırakıldığı sonradan bildirilir.
  void resize(Size area) {
    if (area == _area) return;
    _area = area;
    _rects = _layout.rects(area);
    if (_touches.isEmpty) return;
    _touches.clear();
    _values.clear();
    // Yerleşim sürerken haber verilemez; düğme PC'de basılı kalmasın.
    scheduleMicrotask(() {
      if (!_disposed) notifyListeners();
    });
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  final _touches = <int, PadControl>{};
  final _values = <PadControl, Offset>{};
  double _throttle = 0;

  Offset _tilt = Offset.zero;
  Offset _aim = Offset.zero;
  double _roll = 0, _pitch = 0;
  double _rollCenter = 0;
  double? _pitchCenter;
  GravitySample? _up;

  bool pressed(PadControl c) => _touches.containsValue(c);

  /// Çubuk ve yön tuşunda konum (−1…1, yukarı artı); pedalda `dy` 0–1.
  Offset value(PadControl c) => c == PadControl.throttle
      ? Offset(0, _throttle)
      : _values[c] ?? Offset.zero;

  /// Eğmenin çubuğa çevrilmiş hâli (−1…1).
  Offset get tilt => _tilt;

  // --- dokunma ---

  PadControl? _hit(Offset p) {
    PadControl? best;
    var dist = double.infinity;
    for (final MapEntry(:key, :value) in _rects.entries) {
      if (!value.inflate(_slop).contains(p)) continue;
      final d = (p - value.center).distance;
      if (PadLayout.isRound(value) && d > value.width / 2 + _slop) continue;
      if (d < dist) (best, dist) = (key, d);
    }
    return best;
  }

  void down(int pointer, Offset p) {
    final c = _hit(p);
    if (c == null) return;
    // Çubuk ve pedal tek parmağındır; ikinci parmak değeri zıplatmasın.
    if (c.kind != PadKind.button && _touches.containsValue(c)) return;
    _touches[pointer] = c;
    if (c == PadControl.center) recenter();
    _track(c, p);
    notifyListeners();
  }

  void move(int pointer, Offset p) {
    final c = _touches[pointer];
    if (c == null) return;
    if (c.kind == PadKind.button) {
      // Parmak düğmeden düğmeye kayabilir; boşluğa kayınca son düğme basılı kalır.
      final to = _hit(p);
      if (to == null ||
          to == c ||
          to.kind != PadKind.button ||
          to == PadControl.center ||
          c == PadControl.center) {
        return;
      }
      _touches[pointer] = to;
    } else {
      _track(c, p);
    }
    notifyListeners();
  }

  void up(int pointer) {
    final c = _touches.remove(pointer);
    if (c == null) return;
    _values.remove(c);
    notifyListeners();
  }

  void _track(PadControl c, Offset p) {
    final r = _rects[c];
    if (r == null) return;
    final d = (p - r.center) / (r.shortestSide / 2);
    final v = Offset(d.dx, -d.dy);
    switch (c.kind) {
      case PadKind.button:
        break;
      case PadKind.stick:
        var s = v * (_layout.stickSens / 0.75);
        final len = s.distance;
        if (len <= stickDeadZone) {
          s = Offset.zero;
        } else {
          s = s / len * min(1, (len - stickDeadZone) / (1 - stickDeadZone));
        }
        _values[c] = s;
      case PadKind.dpad:
        if (v.distance < 0.2) {
          _values[c] = Offset.zero;
        } else {
          // Sekiz yön.
          final k = (atan2(v.dy, v.dx) / (pi / 4)).round();
          _values[c] = Offset(
            cos(k * pi / 4).roundToDouble(),
            sin(k * pi / 4).roundToDouble(),
          );
        }
      case PadKind.pedal:
        // Uçlarda pay: parmak kenara gelmeden 0 ve 1'e ulaşılır.
        final t = (((r.bottom - p.dy) / r.height - 0.08) / 0.84)
            .clamp(0, 1)
            .toDouble();
        if (c == PadControl.throttle) {
          _throttle = t;
        } else {
          _values[c] = Offset(0, t);
        }
    }
  }

  // --- hareket ---

  void motion(MotionSample s) {
    switch (s) {
      case GravitySample():
        _up = s;
        if (!_layout.usesTilt) return;
        final side = sqrt(s.y * s.y + s.z * s.z);
        if (side == 0 && s.x == 0) return;
        // Saat yönüne çevirince "yukarı" ekranda sola kayar.
        _roll = atan2(-s.x, side) * 180 / pi;
        // Üst kenar ileri itilince artar.
        _pitch = atan2(s.z, s.y) * 180 / pi;
        _pitchCenter ??= _pitch;
        _applyTilt();
      case GyroSample():
        if (!_layout.usesGyro) return;
        final before = _aim;
        _aim = _aimFrom(s);
        if (_aim == before) return;
    }
    notifyListeners();
  }

  void _applyTilt() {
    double axis(double deg) {
      final m = _layout.tiltMax;
      final a = deg.abs();
      if (a <= tiltDeadZone) return 0;
      return deg.sign * min(1, (a - tiltDeadZone) / (m - tiltDeadZone));
    }

    double wrap(double d) => (d + 540) % 360 - 180;
    _tilt = Offset(
      axis(_roll - _rollCenter),
      _layout.profile == PadProfile.flight
          ? axis(wrap(_pitch - (_pitchCenter ?? _pitch))) *
                (_layout.invertY ? -1 : 1)
          : 0,
    );
  }

  Offset _aimFrom(GyroSample g) {
    // Sağa dönüş, telefon nasıl tutulursa tutulsun düşey eksen çevresindedir.
    var yaw = -g.y;
    if (_up case final u?) {
      final len = sqrt(u.x * u.x + u.y * u.y + u.z * u.z);
      if (len > 1) yaw = -(g.x * u.x + g.y * u.y + g.z * u.z) / len;
    }
    double axis(double w, double sens) {
      final a = w.abs();
      if (a <= gyroNoise) return 0;
      final v = min(1.0, (a - gyroNoise) * sens / gyroFull);
      return w.sign * (gyroFloor + (1 - gyroFloor) * v);
    }

    return Offset(
      axis(yaw, _layout.gyroSensX),
      axis(g.x, _layout.gyroSensY) * (_layout.invertY ? -1 : 1),
    );
  }

  /// Telefonun şu anki duruşu direksiyonun ve burnun düz hâli olur.
  void recenter() {
    _rollCenter = _roll;
    _pitchCenter = _up == null ? null : _pitch;
    _applyTilt();
    notifyListeners();
  }

  /// Sonraki örnekteki duruş burnun düz hâli olur (oyun başlarken).
  void resetPitch() {
    _pitchCenter = null;
    _tilt = Offset(_tilt.dx, 0);
    notifyListeners();
  }

  /// Bütün düğmeleri bırakır (ekran kapanınca, arka plana geçince, düzen değişince).
  void releaseAll() {
    _touches.clear();
    _values.clear();
    _throttle = 0;
    _tilt = _aim = Offset.zero;
    notifyListeners();
  }

  // --- sonuç ---

  static const _bits = {
    PadControl.a: PadButton.a,
    PadControl.b: PadButton.b,
    PadControl.x: PadButton.x,
    PadControl.y: PadButton.y,
    PadControl.lb: PadButton.lb,
    PadControl.rb: PadButton.rb,
    PadControl.l3: PadButton.l3,
    PadControl.r3: PadButton.r3,
    PadControl.back: PadButton.back,
    PadControl.start: PadButton.start,
    PadControl.guide: PadButton.guide,
  };

  PadReport get report {
    var buttons = 0;
    for (final c in _touches.values) {
      buttons |= _bits[c]?.bit ?? 0;
    }
    final d = value(PadControl.dpad);
    if (d.dy > 0) buttons |= PadButton.up.bit;
    if (d.dy < 0) buttons |= PadButton.down.bit;
    if (d.dx < 0) buttons |= PadButton.left.bit;
    if (d.dx > 0) buttons |= PadButton.right.bit;

    double pedal(PadControl c) => _rects.containsKey(c) ? value(c).dy : 0;
    final lt = pressed(PadControl.lt) ? 1.0 : pedal(PadControl.brake);
    final rt = pressed(PadControl.rt)
        ? 1.0
        : max(pedal(PadControl.gas), pedal(PadControl.throttle));

    final left =
        value(PadControl.ls) + (_layout.usesTilt ? _tilt : Offset.zero);
    final aiming = _layout.usesGyro && (_layout.gyroAlways || lt > 0);
    final right = value(PadControl.rs) + (aiming ? _aim : Offset.zero);
    return PadReport(
      buttons: buttons,
      lt: (lt * 255).round(),
      rt: (rt * 255).round(),
      lx: _axis(left.dx),
      ly: _axis(left.dy),
      rx: _axis(right.dx),
      ry: _axis(right.dy),
    );
  }

  static int _axis(double v) {
    final c = v.clamp(-1.0, 1.0);
    return (c < 0 ? c * 32768 : c * 32767).round();
  }
}
