import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rc_ui/rc_ui.dart';

/// Android indirme hedefi: yarım dosyalar uygulama önbelleğinde
/// (`<cache>/partial`); biten dosya Kotlin kanalıyla `MediaStore.Downloads`
/// içine `Download/RemoteControl/` altına akışla kopyalanır (aynı ad varsa
/// `ad (1).uzantı`), sonra yarım dosya silinir.
class AndroidDownloadSink implements DownloadSink {
  AndroidDownloadSink({Future<Directory> Function()? cacheDir})
    : _cacheDir = cacheDir ?? getApplicationCacheDirectory;

  static const channel = MethodChannel('io.rcontrol.mobile/downloads');

  final Future<Directory> Function() _cacheDir;

  @override
  Future<File> partialFile(
    String deviceId,
    String remotePath,
    int size,
    DateTime modified,
  ) async {
    final dir = Directory(
      '${(await _cacheDir()).path}${Platform.pathSeparator}partial',
    );
    await dir.create(recursive: true);
    return File(
      '${dir.path}${Platform.pathSeparator}'
      '${partialFileName(deviceId, remotePath, size, modified)}',
    );
  }

  /// Kaydedilen yeri (`Download/RemoteControl/<ad>`) döner. Kopyalama
  /// başarısızsa yarım dosya kalır; "Yeniden dene" yeniden indirmez.
  @override
  Future<String> finish(File partial, String fileName) async {
    final saved = await channel.invokeMethod<String>('saveToDownloads', {
      'path': partial.path,
      'name': fileName,
    });
    if (saved == null) {
      throw PlatformException(code: 'save_failed', message: 'Kaydedilemedi');
    }
    try {
      await partial.delete();
    } on FileSystemException {
      // önbellek; sistem temizler
    }
    return saved;
  }
}
