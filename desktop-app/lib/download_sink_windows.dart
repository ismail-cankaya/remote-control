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
    this.customDir,
  }) : _partialRoot = partialRoot ?? _defaultPartialRoot(),
       _downloads = downloads ?? _defaultDownloads;

  final Directory _partialRoot;
  final Future<Directory> Function() _downloads;

  /// Kullanıcının seçtiği indirme klasörü; null ise İndirilenler.
  final String? Function()? customDir;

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
    final custom = customDir?.call();
    if (custom != null) {
      try {
        // Klasör yeniden oluşturulmaz: çıkarılmış diskin harfi başka diske geçmiş olabilir.
        if (await Directory(custom).exists()) {
          return await _moveInto(Directory(custom), partial, fileName);
        }
      } on FileSystemException {
        // yazılamıyor: İndirilenler'e gider, satır gerçek yeri gösterir
      }
    }
    final dir = await _downloads();
    await dir.create(recursive: true);
    return _moveInto(dir, partial, fileName);
  }

  @override
  Future<String> createFolder(String name) async {
    final custom = customDir?.call();
    if (custom != null) {
      try {
        if (await Directory(custom).exists()) {
          return await _newFolder(Directory(custom), name);
        }
      } on FileSystemException {
        // yazılamıyor: İndirilenler'e gider
      }
    }
    final dir = await _downloads();
    await dir.create(recursive: true);
    return _newFolder(dir, name);
  }

  Future<String> _newFolder(Directory dir, String name) async {
    final base = _base(dir);
    final free = uniqueFileName(
      safeLocalName(name),
      (n) => _taken('$base$n'),
      folder: true,
    );
    await Directory('$base$free').create();
    return '$base$free';
  }

  @override
  Future<void> finishInFolder(
    File partial,
    String folder,
    List<String> subfolders,
    String fileName,
  ) async {
    // Silinen ya da çıkarılmış diskte kalan klasör yeniden oluşturulmaz.
    if (!await Directory(folder).exists()) {
      throw FileSystemException('İndirme klasörü bulunamadı', folder);
    }
    final dir = Directory([folder, ...subfolders].join('\\'));
    await dir.create(recursive: true);
    await _moveInto(dir, partial, fileName);
  }

  // Seçilen klasörün yolu `\` ile bitebilir (sürücü kökünde hep biter).
  static String _base(Directory dir) =>
      dir.path.endsWith('\\') ? dir.path : '${dir.path}\\';

  static bool _taken(String path) =>
      File(path).existsSync() || Directory(path).existsSync();

  Future<String> _moveInto(Directory dir, File partial, String fileName) async {
    final base = _base(dir);
    // Çağıran da temizler; karşıdan gelen ad hiçbir yoldan klasörün dışına çıkamasın.
    final name = uniqueFileName(
      safeLocalName(fileName),
      (n) => _taken('$base$n'),
    );
    final target = '$base$name';
    try {
      await partial.rename(target);
    } on FileSystemException {
      // Farklı sürücü: kopyala ve sil.
      try {
        await partial.copy(target);
      } on FileSystemException {
        final half = File(target);
        if (half.existsSync()) half.deleteSync();
        rethrow;
      }
      try {
        await partial.delete();
      } on FileSystemException {
        // dosya yerinde; önbellekteki kopya kalabilir
      }
    }
    return target;
  }
}
