import 'dart:async';

import 'package:flutter/services.dart';
import 'package:rc_ui/rc_ui.dart';

/// `rc/call` kanalı üzerinden mikrofon izni ve sürekli bildirim (Kotlin `CallChannel`).
class ChannelSupportHost implements SupportHost {
  ChannelSupportHost() {
    _channel.setMethodCallHandler((c) async {
      if (c.method == 'end') _ends.add(null);
    });
  }

  static const _channel = MethodChannel('rc/call');
  final _ends = StreamController<void>.broadcast();

  @override
  Stream<void> get endRequests => _ends.stream;

  @override
  Future<bool> microphone() async =>
      await _channel.invokeMethod<bool>('microphone') ?? false;

  @override
  Future<void> start({required String name, required bool mic}) =>
      _channel.invokeMethod<void>('start', {'name': name, 'mic': mic});

  @override
  Future<void> stop() => _channel.invokeMethod<void>('stop');
}
