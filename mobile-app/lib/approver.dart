import 'package:flutter/services.dart';
import 'package:rc_ui/rc_ui.dart';

/// `ApproveChannel.kt` ile konuşan [QuickApprover] (ADR-0076).
class ChannelQuickApprover implements QuickApprover {
  const ChannelQuickApprover();
  static const _channel = MethodChannel('rc/approve');

  Future<T?> _call<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException {
      throw const QuickApproverException();
    }
  }

  @override
  Future<bool> available() async => await _call<bool>('available') ?? false;
  @override
  Future<bool> has(String deviceId) async =>
      await _call<bool>('has', {'deviceId': deviceId}) ?? false;
  @override
  Future<String> create(String deviceId) async =>
      (await _call<String>('create', {'deviceId': deviceId}))!;
  @override
  Future<void> delete(String deviceId) =>
      _call<void>('delete', {'deviceId': deviceId});
  @override
  Future<String?> sign(
    String deviceId,
    String text, {
    required String title,
    required String cancel,
  }) => _call<String>('sign', {
    'deviceId': deviceId,
    'text': text,
    'title': title,
    'cancel': cancel,
  });
}
