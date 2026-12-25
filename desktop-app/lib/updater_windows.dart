import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:rc_ui/rc_ui.dart';

import 'desktop_shell_windows.dart';

/// Uygulamanın kendi güncellemesi (ADR-0094): sormayı `rc-service check-update`, kurmayı yönetici
/// onayıyla `rc-service install-update` yapar.
class WindowsUpdater implements AppUpdater {
  const WindowsUpdater();

  static const _channel = MethodChannel('rc/desktop_shell');

  static Future<UpdateInfo?> _run(
    String command, {
    bool checked = false,
  }) async {
    final exe = WindowsDesktopShell.service();
    if (exe == null) return null;
    try {
      final r = await Process.run(exe, [command], stdoutEncoding: utf8);
      return r.exitCode == 0
          ? updateInfo(r.stdout as String, checked: checked)
          : null;
    } on ProcessException {
      return null;
    }
  }

  @override
  Future<UpdateInfo?> check() => _run('check-update', checked: true);
  @override
  Future<UpdateInfo?> state() => _run('update-status');

  /// `rc-service` çıktısı (windows-agent/internal/driversetup/update.go, UpdateStatus).
  static UpdateInfo? updateInfo(String json, {bool checked = false}) {
    try {
      return switch (jsonDecode(json)) {
        {'current': final String current} && final Map<String, Object?> m =>
          UpdateInfo(
            current: current,
            latest: m['latest'] as String?,
            notes: {
              if (m['notes'] case final Map<String, Object?> n)
                for (final e in n.entries)
                  if (e.value case final String v) e.key: v,
            },
            reason: checked ? _reason(m['reason']) : null,
            running: m['running'] == true,
            percent: switch ((m['running'], m['step'], m['percent'])) {
              (true, 'download', final int p) => p,
              _ => null,
            },
            failedTarget: m['step'] == 'failed' ? m['target'] as String? : null,
          ),
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  static UpdateResult? _reason(Object? r) => switch (r) {
    null || '' => null,
    'missing' || 'download' => UpdateResult.missing,
    'offline' => UpdateResult.offline,
    'signature' || 'hash' => UpdateResult.untrusted,
    'unsupported' => UpdateResult.unsupported,
    _ => UpdateResult.failed,
  };

  /// Çıkış kodları: windows-agent/cmd/rc-service/update.go; -1 onay verilmedi.
  static UpdateResult updateResult(int? code) => switch (code) {
    0 => UpdateResult.started,
    11 => UpdateResult.offline,
    12 => UpdateResult.untrusted,
    14 => UpdateResult.busy,
    15 => UpdateResult.missing,
    16 => UpdateResult.unsupported,
    -1 => UpdateResult.cancelled,
    _ => UpdateResult.failed,
  };

  @override
  Future<UpdateResult> install() async {
    try {
      return updateResult(await _channel.invokeMethod<int>('installUpdate'));
    } on PlatformException {
      return UpdateResult.failed;
    } on MissingPluginException {
      return UpdateResult.failed;
    }
  }
}
