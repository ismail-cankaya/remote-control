import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:rc_ui/rc_ui.dart';

/// `windows/runner/flutter_window.cpp` ile konuşan [DesktopShell].
class WindowsDesktopShell implements DesktopShell {
  WindowsDesktopShell() {
    _channel.setMethodCallHandler(_onCall);
  }

  static const _channel = MethodChannel('rc/desktop_shell');
  final _keys = StreamController<({int code, bool down})>.broadcast();
  final _deactivated = StreamController<void>.broadcast();

  Future<void> _onCall(MethodCall call) async {
    switch ((call.method, call.arguments)) {
      case ('key', {'code': final int code, 'down': final bool down}):
        _keys.add((code: code, down: down));
      case ('deactivated', _):
        _deactivated.add(null);
    }
  }

  @override
  Stream<({int code, bool down})> get keys => _keys.stream;
  @override
  Stream<void> get deactivated => _deactivated.stream;

  @override
  Future<bool> startCapture(Iterable<int> codes) async {
    try {
      return await _channel.invokeMethod<bool>('startCapture', {
            'codes': codes.toList(),
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> stopCapture() => _channel.invokeMethod<void>('stopCapture');

  @override
  Future<void> setFullscreen(bool on) =>
      _channel.invokeMethod<void>('setFullscreen', {'on': on});

  @override
  Future<bool> canExportLogs() async {
    try {
      return await _channel.invokeMethod<bool>('canExportLogs') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<LogExportResult> exportLogs(String path) async {
    try {
      final r = await _channel.invokeMethod<String>('exportLogs', {
        'path': path,
      });
      return LogExportResult.values.asNameMap()[r] ?? LogExportResult.failed;
    } on PlatformException {
      return LogExportResult.failed;
    } on MissingPluginException {
      return LogExportResult.unavailable;
    }
  }

  @override
  Future<void> showInFolder(String path) async {
    try {
      await Process.start('explorer.exe', ['/select,', path]);
    } on ProcessException {
      // Gezgin açılamadı: dosyanın yolu bildirimde yazıyor.
    }
  }
}
