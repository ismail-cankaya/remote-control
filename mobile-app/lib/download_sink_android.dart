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
  Future<String> finish(File partial, String fileName) =>
      _save(partial, fileName);

  /// `Download/RemoteControl/<ad>`; ad doluysa `ad (1)`.
  @override
  Future<String> createFolder(String name) async =>
      await channel.invokeMethod<String>('newFolder', {
        'name': _visible(name),
      }) ??
      (throw PlatformException(code: 'save_failed', message: 'Kaydedilemedi'));

  @override
  Future<void> finishInFolder(
    File partial,
    String folder,
    List<String> subfolders,
    String fileName,
  ) => _save(
    partial,
    _visible(fileName),
    dir: [folder, ...subfolders.map(_visible)].join('/'),
  );

  /// MediaStore noktayla başlayan (gizli) adı kabul etmeyip değiştirir; ad baştan aynı biçimde
  /// verilir ki klasör iki ayrı adla oluşmasın.
  static String _visible(String name) => name.startsWith('.') ? '_$name' : name;

  Future<String> _save(File partial, String fileName, {String? dir}) async {
    final saved = await channel.invokeMethod<String>('saveToDownloads', {
      'path': partial.path,
      'name': fileName,
      'dir': ?dir,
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
