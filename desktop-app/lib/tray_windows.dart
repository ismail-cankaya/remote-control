import 'dart:async';

import 'package:flutter/services.dart';
import 'package:rc_ui/rc_ui.dart';

/// `windows/runner/tray.cpp` ile konuşan [DesktopTray] (ADR-0039).
class WindowsTray implements DesktopTray {
  WindowsTray() {
    _channel.setMethodCallHandler(_onCall);
  }

  static const _channel = MethodChannel('rc/tray');
  final _clicks = StreamController<String>.broadcast();
  final _hidden = StreamController<void>.broadcast();
  final _asks = StreamController<void>.broadcast();
  final _children = StreamController<void>.broadcast();
  final _gives = StreamController<String>.broadcast();
  final _status = StreamController<void>.broadcast();
  final _chats = StreamController<void>.broadcast();
  final _calls = StreamController<void>.broadcast();

  Future<void> _onCall(MethodCall call) async {
    switch ((call.method, call.arguments)) {
      case ('clicked', final String tag):
        _clicks.add(tag);
      case ('chat', _):
        _chats.add(null);
      case ('call', _):
        _calls.add(null);
      case ('hidden', _):
        _hidden.add(null);
      case ('ask', _):
        _asks.add(null);
      case ('child', _):
        _children.add(null);
      case ('give', final String id):
        _gives.add(id);
      case ('status', _):
        _status.add(null);
    }
  }

  @override
  Stream<String> get clicks => _clicks.stream;
  @override
  Stream<void> get hidden => _hidden.stream;

  @override
  Stream<void> get chatRequests => _chats.stream;

  @override
  Future<String?> takeChat() => _channel.invokeMethod<String>('takeChat');

  @override
  Stream<void> get callRequests => _calls.stream;

  @override
  Future<String?> takeCall() => _channel.invokeMethod<String>('takeCall');

  @override
  Future<void> setActive(bool on) =>
      _channel.invokeMethod<void>('setActive', {'on': on});

  @override
  Future<void> setStatus(
    String? text, {
    bool canAsk = false,
    bool? child,
    List<TrayPerson> people = const [],
  }) => _channel.invokeMethod<void>('setStatus', {
    'text': text ?? '',
    'ask': canAsk,
    'child': child,
    'people': [
      for (final p in people) ...[p.id, p.name],
    ],
  });

  /// Menünün dili (`tr`, `en`).
  Future<void> setLanguage(String language) =>
      _channel.invokeMethod<void>('setLanguage', {'language': language});

  @override
  Stream<void> get childRequests => _children.stream;

  @override
  Stream<String> get giveRequests => _gives.stream;

  @override
  Stream<void> get statusRequests => _status.stream;

  @override
  Stream<void> get askRequests => _asks.stream;

  @override
  Future<void> notify({
    required String title,
    required String body,
    required String tag,
  }) => _channel.invokeMethod<void>('notify', {
    'title': title,
    'body': body,
    'tag': tag,
  });

  @override
  Future<void> clear(String tag) =>
      _channel.invokeMethod<void>('clear', {'tag': tag});

  @override
  Future<bool> autoStart() async =>
      await _channel.invokeMethod<bool>('autoStart') ?? false;

  @override
  Future<void> setAutoStart(bool on) =>
      _channel.invokeMethod<void>('setAutoStart', {'on': on});
}
