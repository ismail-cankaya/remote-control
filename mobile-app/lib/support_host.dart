import 'dart:async';

import 'package:flutter/services.dart';
import 'package:rc_ui/rc_ui.dart';

/// `rc/call` kanalı üzerinden mikrofon ve kamera izni ile sürekli bildirim (Kotlin `CallChannel`).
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
  Future<SupportPermit> permit({
    required bool mic,
    required bool camera,
  }) async => switch (await _channel.invokeMethod<String>('permit', {
    'mic': mic,
    'camera': camera,
  })) {
    'granted' => SupportPermit.granted,
    'camera' => SupportPermit.cameraDenied,
    'cameraBusy' => SupportPermit.cameraBusy,
    _ => SupportPermit.micDenied,
  };

  @override
  Future<void> start({
    required String name,
    required bool mic,
    required bool camera,
    required bool video,
  }) => _channel.invokeMethod<void>('start', {
    'name': name,
    'mic': mic,
    'camera': camera,
    'video': video,
  });

  @override
  Future<void> stop() => _channel.invokeMethod<void>('stop');
}
