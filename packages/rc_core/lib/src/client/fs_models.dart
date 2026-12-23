import 'errors.dart';
import 'pc_models.dart' show asObject, parseTime;

T _req<T>(Map<String, Object?> m, String key) {
  final v = m[key];
  if (v is T) return v;
  throw RcProtocolMismatchException('$key alanı ${T.toString()} değil');
}

int? _optInt(Map<String, Object?> m, String key) {
  final v = m[key];
  if (v == null || v is int) return v as int?;
  throw RcProtocolMismatchException('$key alanı int değil');
}

/// Kök türü (protocol/README.md §5.8). Tanınmayan tür [other].
enum FsRootKind {
  drive,
  desktop,
  documents,
  downloads,

  /// Android DCIM.
  pictures,
  other;

  static FsRootKind parse(Object? v) => switch (v) {
    'drive' => drive,
    'desktop' => desktop,
    'documents' => documents,
    'downloads' => downloads,
    'pictures' => pictures,
    _ => other,
  };
}

/// Sürücü veya kısayol. Boyutlar yalnız sürücülerde vardır.
class FsRoot {
  const FsRoot({
    required this.path,
    required this.label,
    required this.kind,
    this.totalBytes,
    this.freeBytes,
  });

  factory FsRoot.fromJson(Object? json) {
    final m = asObject(json, 'kök');
    return FsRoot(
      path: _req<String>(m, 'path'),
      label: _req<String>(m, 'label'),
      kind: FsRootKind.parse(m['kind']),
      totalBytes: _optInt(m, 'totalBytes'),
      freeBytes: _optInt(m, 'freeBytes'),
    );
  }

  final String path;
  final String label;
  final FsRootKind kind;
  final int? totalBytes;
  final int? freeBytes;
}

class FsRoots {
  const FsRoots(this.separator, this.roots);

  factory FsRoots.fromJson(Object? json) {
    final m = asObject(json, 'fs.roots');
    final list = m['roots'];
    if (list is! List) {
      throw const RcProtocolMismatchException('roots liste değil');
    }
    return FsRoots(_req<String>(m, 'separator'), [
      for (final r in list) FsRoot.fromJson(r),
    ]);
  }

  final String separator;
  final List<FsRoot> roots;
}

enum FsEntryType {
  file,
  dir,
  link;

  static FsEntryType parse(Object? v, String key) => switch (v) {
    'file' => file,
    'dir' => dir,
    'link' => link,
    _ => throw RcProtocolMismatchException('$key bilinmeyen tür: $v'),
  };
}

/// Klasör girdisi. Bağlantılar ([link]) izlenmeden bildirilir; hedef türü
/// [linkTarget] içindedir (kırık bağlantıda null).
class FsEntry {
  const FsEntry({
    required this.name,
    required this.type,
    required this.size,
    required this.modified,
    required this.hidden,
    required this.readOnly,
    this.linkTarget,
    this.path,
  });

  factory FsEntry.fromJson(Object? json) {
    final m = asObject(json, 'girdi');
    final lt = m['linkTarget'];
    return FsEntry(
      name: _req<String>(m, 'name'),
      type: FsEntryType.parse(m['type'], 'type'),
      linkTarget: lt == null ? null : FsEntryType.parse(lt, 'linkTarget'),
      size: _req<int>(m, 'size'),
      modified: parseTime(m['modified'], 'modified'),
      hidden: _req<bool>(m, 'hidden'),
      readOnly: _req<bool>(m, 'readOnly'),
      path: m['path'] is String ? m['path']! as String : null,
    );
  }

  final String name;
  final FsEntryType type;
  final FsEntryType? linkTarget;
  final int size;
  final DateTime modified;
  final bool hidden;
  final bool readOnly;

  /// Yalnız `fs.stat` ve `fs.search` yanıtında: ajanın çözdüğü tam yol.
  final String? path;

  bool get isLink => type == FsEntryType.link;

  /// Klasör veya klasöre giden bağlantı (içine girilebilir).
  bool get isDir =>
      type == FsEntryType.dir ||
      (type == FsEntryType.link && linkTarget == FsEntryType.dir);
}

class FsListing {
  const FsListing(this.path, this.entries, {required this.truncated});

  factory FsListing.fromJson(Object? json) {
    final m = asObject(json, 'fs.list');
    final list = m['entries'];
    if (list is! List) {
      throw const RcProtocolMismatchException('entries liste değil');
    }
    return FsListing(_req<String>(m, 'path'), [
      for (final e in list) FsEntry.fromJson(e),
    ], truncated: _req<bool>(m, 'truncated'));
  }

  final String path;
  final List<FsEntry> entries;

  /// Klasörde 10 000'den fazla girdi var; liste kesildi.
  final bool truncated;
}

/// `fs.search` sonucu; her girdinin [FsEntry.path]'i doludur.
class FsSearchResult {
  const FsSearchResult(this.entries, {required this.truncated});

  factory FsSearchResult.fromJson(Object? json) {
    final m = asObject(json, 'fs.search');
    final list = m['entries'];
    if (list is! List) {
      throw const RcProtocolMismatchException('entries liste değil');
    }
    final entries = [for (final e in list) FsEntry.fromJson(e)];
    if (entries.any((e) => e.path == null)) {
      throw const RcProtocolMismatchException('path alanı yok');
    }
    return FsSearchResult(entries, truncated: _req<bool>(m, 'truncated'));
  }

  final List<FsEntry> entries;

  /// Sonuç ya da süre sınırı doldu; başka eşleşme olabilir.
  final bool truncated;
}

/// `fs.delete` sonucunun bir yolu. [code] başarısızlıkta `RcErrorCode`.
class DeleteResult {
  const DeleteResult(this.path, {required this.ok, this.code});

  factory DeleteResult.fromJson(Object? json) {
    final m = asObject(json, 'silme sonucu');
    final code = m['code'];
    if (code != null && code is! String) {
      throw const RcProtocolMismatchException('code alanı String değil');
    }
    return DeleteResult(
      _req<String>(m, 'path'),
      ok: _req<bool>(m, 'ok'),
      code: code as String?,
    );
  }

  final String path;
  final bool ok;
  final String? code;
}
