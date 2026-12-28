import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:rc_ui/rc_ui.dart';

/// `windows/runner/flutter_window.cpp` ile konuşan [DesktopShell].
class WindowsDesktopShell
    implements DesktopShell, GuardInstaller, GuardRemover {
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

  /// Kurulu düzende uygulamanın bir üst klasöründeki hizmet programı (runner'daki
  /// `ServicePathFor` ile aynı kural; PATH'e bakılmaz).
  static String? service() {
    final app = File(Platform.resolvedExecutable).parent;
    if (app.path.split(Platform.pathSeparator).last.toLowerCase() != 'app') {
      return null;
    }
    final exe = File(
      '${app.parent.path}${Platform.pathSeparator}rc-service.exe',
    );
    return exe.existsSync() ? exe.path : null;
  }

  @override
  Future<PadSetupStatus?> padDriverStatus() async {
    final exe = service();
    if (exe == null) return null;
    try {
      final r = await Process.run(exe, [
        'gamepad-driver-status',
      ], stdoutEncoding: utf8);
      if (r.exitCode != 0) return null;
      return switch (jsonDecode(r.stdout as String)) {
        final Map<Object?, Object?> m => PadSetupStatus.fromJson(m),
        _ => null,
      };
    } on ProcessException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Çıkış kodları: windows-agent/cmd/rc-service/gamepad_driver.go; -1 onay verilmedi.
  static PadSetupResult padSetupResult(int? code) => switch (code) {
    0 => PadSetupResult.done,
    10 => PadSetupResult.restart,
    11 => PadSetupResult.offline,
    12 => PadSetupResult.untrusted,
    13 => PadSetupResult.installer,
    14 => PadSetupResult.busy,
    -1 => PadSetupResult.cancelled,
    _ => PadSetupResult.failed,
  };

  @override
  Future<PadSetupResult> installPadDriver() async {
    try {
      return padSetupResult(
        await _channel.invokeMethod<int>('installGamepadDriver'),
      );
    } on PlatformException {
      return PadSetupResult.failed;
    } on MissingPluginException {
      return PadSetupResult.failed;
    }
  }

  /// Güvenlik ağı motorunun kurulumu (`rc-service network-guard-status`, ADR-0088).
  @override
  Future<GuardSetup?> state() async {
    final exe = service();
    if (exe == null) return null;
    try {
      final r = await Process.run(exe, [
        'network-guard-status',
      ], stdoutEncoding: utf8);
      return r.exitCode == 0 ? guardSetup(r.stdout as String) : null;
    } on ProcessException {
      return null;
    }
  }

  static GuardSetup? guardSetup(String json) {
    try {
      return switch (jsonDecode(json)) {
        {'wanted': final String wanted, 'installed': final String installed} &&
            final Map<Object?, Object?> m =>
          GuardSetup(
            wanted: wanted,
            installed: installed.isEmpty ? null : installed,
            running: m['running'] == true,
            percent: switch ((m['running'], m['step'], m['percent'])) {
              (true, 'download', final int p) => p,
              _ => null,
            },
            windows: true,
          ),
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  /// Çıkış kodları: windows-agent/cmd/rc-service/network_guard.go; -1 onay verilmedi.
  static GuardSetupResult guardSetupResult(int? code) => switch (code) {
    0 => GuardSetupResult.done,
    11 => GuardSetupResult.offline,
    12 => GuardSetupResult.untrusted,
    14 => GuardSetupResult.busy,
    15 => GuardSetupResult.missing,
    -1 => GuardSetupResult.cancelled,
    _ => GuardSetupResult.failed,
  };

  @override
  Future<GuardSetupResult> install() async {
    try {
      return guardSetupResult(
        await _channel.invokeMethod<int>('installNetworkGuard'),
      );
    } on PlatformException {
      return GuardSetupResult.failed;
    } on MissingPluginException {
      return GuardSetupResult.failed;
    }
  }

  @override
  Future<bool> uninstall() async {
    try {
      return await _channel.invokeMethod<int>('uninstallNetworkGuard') == 0;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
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

/// Dijital denge motorunun kurulumu (`rc-service digital-balance-status`, ADR-0099).
class WindowsBalanceInstaller implements BalanceInstaller {
  const WindowsBalanceInstaller();

  @override
  Future<BalanceSetup?> state() async {
    final exe = WindowsDesktopShell.service();
    if (exe == null) return null;
    try {
      final r = await Process.run(exe, [
        'digital-balance-status',
      ], stdoutEncoding: utf8);
      return r.exitCode == 0 ? balanceSetup(r.stdout as String) : null;
    } on ProcessException {
      return null;
    }
  }

  /// Çıktı güvenlik ağınınkiyle aynı biçimdedir.
  static BalanceSetup? balanceSetup(String json) =>
      switch (WindowsDesktopShell.guardSetup(json)) {
        final s? => BalanceSetup(
          wanted: s.wanted,
          installed: s.installed,
          running: s.running,
          percent: s.percent,
        ),
        null => null,
      };

  /// Çıkış kodları: windows-agent/cmd/rc-service/plugins.go; -1 onay verilmedi.
  static BalanceSetupResult setupResult(int? code) => switch (code) {
    0 => BalanceSetupResult.done,
    11 => BalanceSetupResult.offline,
    12 => BalanceSetupResult.untrusted,
    14 => BalanceSetupResult.busy,
    15 => BalanceSetupResult.missing,
    -1 => BalanceSetupResult.cancelled,
    _ => BalanceSetupResult.failed,
  };

  static Future<int?> _run(String method) async {
    try {
      return await WindowsDesktopShell._channel.invokeMethod<int>(method);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<BalanceSetupResult> install() async =>
      setupResult(await _run('installDigitalBalance'));

  @override
  Future<bool> uninstall() async => await _run('uninstallDigitalBalance') == 0;
}
