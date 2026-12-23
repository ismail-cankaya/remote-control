import 'package:flutter/services.dart';
import 'package:rc_ui/rc_ui.dart';

/// `windows/runner/virtual_camera.cpp` ile konuşan [VirtualCamera].
class WindowsVirtualCamera implements VirtualCamera {
  static const _channel = MethodChannel('rc/virtual_camera');

  /// Kamerada gösterilen iz: başka telefonun kapanışı onu kapatmasın.
  String? _shown;

  @override
  Future<VirtualCameraSupport> support() async {
    final m = await _channel.invokeMapMethod<String, Object?>('status');
    return VirtualCameraSupport(
      supported: m?['supported'] == true,
      installed: m?['installed'] == true,
    );
  }

  @override
  Future<void> start(String trackId) async {
    _shown = trackId;
    try {
      await _channel.invokeMethod<void>('start', {'trackId': trackId});
    } on PlatformException catch (e) {
      if (_shown == trackId) _shown = null;
      throw VirtualCameraException(
        e.message ?? e.code,
        denied: e.code == 'denied',
      );
    }
  }

  @override
  Future<void> stop(String trackId) async {
    if (_shown != trackId) return;
    _shown = null;
    await _channel.invokeMethod<void>('stop');
  }
}
