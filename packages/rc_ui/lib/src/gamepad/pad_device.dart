import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import 'pad_input.dart';

/// Kolun telefon tarafı: hareket algılayıcısı, titreşim, ekranın açık kalması.
abstract class PadDevice {
  Future<bool> hasMotion({required bool gyro});

  /// Dinlendiği sürece algılayıcı çalışır.
  Stream<MotionSample> motion({required bool gyro});

  Future<void> vibrate(PadRumble r);
  Future<void> keepScreenOn(bool on);
}

/// Android `GamepadChannel` (`rc/gamepad`, `rc/gamepad/motion`).
class ChannelPadDevice implements PadDevice {
  const ChannelPadDevice([
    this._methods = const MethodChannel('rc/gamepad'),
    this._events = const EventChannel('rc/gamepad/motion'),
  ]);
  final MethodChannel _methods;
  final EventChannel _events;

  Future<T?> _call<T>(String m, Object? args) async {
    try {
      return await _methods.invokeMethod<T>(m, args);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<bool> hasMotion({required bool gyro}) async =>
      await _call<bool>('hasMotion', {'gyro': gyro}) ?? false;

  @override
  Stream<MotionSample> motion({required bool gyro}) => _events
      .receiveBroadcastStream({'gyro': gyro})
      .map(parseMotion)
      .where((s) => s != null)
      .cast<MotionSample>();

  @override
  Future<void> vibrate(PadRumble r) =>
      _call<void>('vibrate', {'large': r.large, 'small': r.small});

  @override
  Future<void> keepScreenOn(bool on) => _call<void>('keepScreenOn', {'on': on});
}

/// `[tür, x, y, z, dönüş]`: tür 0 yerçekimi, 1 jiroskop; x, y cihazın doğal yönünde; dönüş
/// Android `Display.getRotation` (0–3). Ekran yönüne çevirir.
MotionSample? parseMotion(Object? e) {
  if (e is! List || e.length != 5 || e.any((v) => v is! num)) return null;
  final [type, dx, dy, dz, rot] = [for (final v in e) (v as num).toDouble()];
  final (x, y) = switch (rot.toInt()) {
    1 => (-dy, dx),
    2 => (-dx, -dy),
    3 => (dy, -dx),
    _ => (dx, dy),
  };
  return type == 0 ? GravitySample(x, y, dz) : GyroSample(x, y, dz);
}

final padDeviceProvider = Provider<PadDevice>((_) => const ChannelPadDevice());

/// Titreşimi telefona uygular; ajan süren titreşimi yineler, haber kesilince durur.
class PadVibrator {
  PadVibrator(this._device);

  static const silence = Duration(milliseconds: 500);

  /// Android'e verilen titreşim bundan uzundur; değişmese de bu aralıkla yenilenir.
  static const refresh = Duration(milliseconds: 400);

  final PadDevice _device;
  PadRumble _cur = PadRumble.off;
  Timer? _silence;
  Timer? _fresh;
  bool enabled = true;

  void onRumble(PadRumble r) {
    if (!enabled) r = PadRumble.off;
    _silence?.cancel();
    if (r != PadRumble.off) _silence = Timer(silence, stop);
    if (r == _cur && (r == PadRumble.off || (_fresh?.isActive ?? false))) {
      return;
    }
    _cur = r;
    _fresh?.cancel();
    if (r != PadRumble.off) _fresh = Timer(refresh, () {});
    unawaited(_device.vibrate(r));
  }

  void stop() {
    _silence?.cancel();
    _fresh?.cancel();
    if (_cur == PadRumble.off) return;
    _cur = PadRumble.off;
    unawaited(_device.vibrate(PadRumble.off));
  }
}
