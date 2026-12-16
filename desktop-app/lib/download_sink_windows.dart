import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:rc_ui/rc_ui.dart';

/// Windows indirme hedefi: yarım dosyalar `%LOCALAPPDATA%\RemoteControl\partial`,
/// biten dosya kullanıcının İndirilenler klasörüne (bilinen klasör; taşınmışsa
/// yeni yeri) taşınır, aynı ad varsa `ad (1).uzantı`.
class WindowsDownloadSink implements DownloadSink {
  WindowsDownloadSink({
    Directory? partialRoot,
    Future<Directory> Function()? downloads,
  }) : _partialRoot = partialRoot ?? _defaultPartialRoot(),
       _downloads = downloads ?? _defaultDownloads;

  final Directory _partialRoot;
  final Future<Directory> Function() _downloads;

  static Directory _defaultPartialRoot() {
    final base =
        Platform.environment['LOCALAPPDATA'] ??
        '${Platform.environment['USERPROFILE']}\\AppData\\Local';
    return Directory('$base\\RemoteControl\\partial');
  }

  static Future<Directory> _defaultDownloads() async {
    final d = await getDownloadsDirectory(); // SHGetKnownFolderPath(Downloads)
    if (d == null) {
      throw const FileSystemException('İndirilenler klasörü bulunamadı');
    }
    return d;
  }

  @override
  Future<File> partialFile(
    String deviceId,
    String remotePath,
    int size,
    DateTime modified,
  ) async {
    await _partialRoot.create(recursive: true);
    return File(
      '${_partialRoot.path}\\${partialFileName(deviceId, remotePath, size, modified)}',
    );
  }

  @override
  Future<String> finish(File partial, String fileName) async {
    final dir = await _downloads();
    await dir.create(recursive: true);
    final name = uniqueFileName(
      fileName,
      (n) =>
          File('${dir.path}\\$n').existsSync() ||
          Directory('${dir.path}\\$n').existsSync(),
    );
    final target = '${dir.path}\\$name';
    try {
      await partial.rename(target);
    } on FileSystemException {
      // Farklı sürücü: kopyala ve sil.
      await partial.copy(target);
      await partial.delete();
    }
    return target;
  }
}
