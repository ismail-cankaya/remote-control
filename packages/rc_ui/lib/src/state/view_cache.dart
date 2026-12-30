import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'transfers.dart' show partialFileName;

/// Açılan dosyanın önbellekte kaldığı süre (kullanıcı kararı, ADR-0045).
const kViewCacheAge = Duration(days: 1);

/// Dokunulup açılan dosyaların önbelleği (ADR-0045): İndirilenler'den ayrı klasör, dosya başına
/// bir alt klasör. Son açılıştan [kViewCacheAge] sonra silinir.
class ViewCache {
  ViewCache(this.root, {DateTime Function()? now, this.sparse})
    : _now = now ?? DateTime.now;
  final Future<Directory> Function() root;

  /// Boş dosyayı seyrek yapar (Windows): inerken izlenen videonun sonu önce yazılabilir.
  final Future<void> Function(File)? sparse;
  final DateTime Function() _now;
  Timer? _timer;

  /// Yalnız kendi oluşturduğu alt klasörler: [partialFileName]'in 16 haneli özeti.
  static final _own = RegExp(r'^[0-9a-f]{16}$');

  /// Aynı cihaz, yol, boyut ve değişiklik zamanı için hep aynı yer; dosya değiştiyse yeni yer.
  Future<File> file(
    String deviceId,
    String remotePath,
    String name,
    int size,
    DateTime modified,
  ) async {
    final s = Platform.pathSeparator;
    final key = partialFileName(deviceId, remotePath, size, modified);
    final dir = Directory('${(await root()).path}$s${key.substring(0, 16)}');
    await dir.create(recursive: true);
    return File('${dir.path}$s${safeLocalName(name)}');
  }

  /// Dosya önbellekte tamsa süresini yeniden başlatır.
  Future<bool> hit(File f, int size) async {
    try {
      if (await f.length() != size) return false;
      await touch(f);
      return true;
    } on FileSystemException {
      return false;
    }
  }

  Future<void> touch(File f) async {
    try {
      await f.setLastModified(_now());
    } on FileSystemException {
      // başka uygulamada açık; indirme zamanı geçerli kalır
    }
  }

  /// Süresi dolanları siler. Açık olduğu için silinemeyen sonraki temizliğe kalır.
  Future<void> clean() async {
    try {
      final dir = await root();
      if (!await dir.exists()) return;
      await for (final e in dir.list(followLinks: false)) {
        final name = e.path.split(Platform.pathSeparator).last;
        if (e is! Directory || !_own.hasMatch(name)) continue;
        try {
          if (await _expired(e)) await e.delete(recursive: true);
        } on FileSystemException {
          // açık dosya
        }
      }
    } on FileSystemException {
      // klasör okunamadı; sonraki temizlikte yeniden denenir
    }
  }

  Future<bool> _expired(Directory d) async {
    var last = (await d.stat()).modified;
    var any = false;
    await for (final f in d.list(followLinks: false)) {
      final m = (await f.stat()).modified;
      if (!any || m.isAfter(last)) last = m;
      any = true;
    }
    return _now().difference(last) >= kViewCacheAge;
  }

  /// Şimdi ve uygulama açık kaldıkça saatte bir temizler.
  void startCleaning() {
    unawaited(clean());
    _timer ??= Timer.periodic(const Duration(hours: 1), (_) => clean());
  }
}

/// Önbellekteki dosyayı cihazın varsayılan uygulamasıyla açar (uygulamalar sağlar).
abstract class LocalFileOpener {
  ViewCache get cache;

  /// Açacak uygulama yoksa false.
  Future<bool> open(File file);
}

final localFileOpenerProvider = Provider<LocalFileOpener?>((_) => null);

/// Uzak ad bu cihazda geçerli bir dosya adı olur (`a:b?.docx` → `a_b_.docx`).
String safeLocalName(String name) {
  final s = name
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_')
      .replaceAll(RegExp(r'[. ]+$'), '');
  final device = RegExp(
    r'^(con|prn|aux|nul|com\d|lpt\d)(\.|$)',
    caseSensitive: false,
  );
  return s.isEmpty || device.hasMatch(s) ? '_$s' : s;
}
