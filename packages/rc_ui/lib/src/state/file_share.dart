import 'dart:async';

import 'package:flutter/services.dart';
import 'package:rc_core/rc_core.dart';

import 'photo_backup.dart' show BackupStatus, backupTargetJson;

/// Paylaşılan dosyaları bilgisayara gönderen taraf (Android `ShareService`, ADR-0052).
abstract interface class FileShare {
  /// Pencere kapansa da süren gönderimi başlatır; [folder] bilgisayardaki klasördür.
  Future<void> send(PairedAgent to, String folder);

  /// Son gönderilen bilgisayarın kimliği.
  Future<String?> last();

  /// Son [send]'in ilerlemesi.
  Stream<BackupStatus> get progress;
}

/// Kanal paylaşma penceresinindir (`SendTextActivity`).
class ChannelFileShare implements FileShare {
  ChannelFileShare(this._channel) {
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'progress') return;
      final s = BackupStatus.fromEvent(call.arguments);
      if (s != null) _progress.add(s);
    });
  }
  final MethodChannel _channel;
  final _progress = StreamController<BackupStatus>.broadcast();

  @override
  Future<void> send(PairedAgent to, String folder) =>
      _channel.invokeMethod<void>('send', {
        ...backupTargetJson(to, folder),
        'name': to.displayName,
      });

  @override
  Future<String?> last() => _channel.invokeMethod<String>('last');

  @override
  Stream<BackupStatus> get progress => _progress.stream;
}
