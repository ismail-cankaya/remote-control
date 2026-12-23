import 'package:rc_core/rc_core.dart';

import 'view_cache.dart' show safeLocalName;

/// İndirilecek klasördeki tek dosya.
class FolderFile {
  const FolderFile(this.remotePath, this.subfolders, this.entry);
  final String remotePath;

  /// İndirilen klasöre göre alt klasörler; [safeLocalName]'den geçmiştir.
  final List<String> subfolders;
  final FsEntry entry;
}

/// Klasör indirmenin durumu (ADR-0057). [files] null ise içerik henüz okunmadı.
class FolderJob {
  const FolderJob({
    required this.showHidden,
    this.files,
    this.next = 0,
    this.doneBytes = 0,
    this.skipped = 0,
    this.target,
  });

  final bool showHidden;
  final List<FolderFile>? files;

  /// Sıradaki dosya; öncekiler indi ya da atlandı.
  final int next;

  /// [next]'ten önceki dosyaların toplam boyutu.
  final int doneBytes;

  /// Okunamadığı için ya da bağ olduğu için alınmayanlar.
  final int skipped;

  /// Oluşturulan yerel klasör ([DownloadSink.createFolder]).
  final String? target;

  FolderJob copyWith({
    List<FolderFile>? files,
    int? next,
    int? doneBytes,
    int? skipped,
    String? target,
  }) => FolderJob(
    showHidden: showHidden,
    files: files ?? this.files,
    next: next ?? this.next,
    doneBytes: doneBytes ?? this.doneBytes,
    skipped: skipped ?? this.skipped,
    target: target ?? this.target,
  );
}

/// Ajan [folder] klasörünün listesini kesti (tek mesaja sığmadı): eksik inmesin diye hiçbir şey
/// indirilmedi.
class FolderListCut implements Exception {
  const FolderListCut(this.folder);
  final String folder;
}

/// Klasörde [max] dosyadan fazlası var; hiçbir şey indirilmedi.
class FolderTooBig implements Exception {
  const FolderTooBig(this.max);
  final int max;
}

const maxFolderFiles = 10000;

/// Boş klasörlerden oluşan ağaçta da gezme biter.
const _maxFolders = 20000;

/// [root]'un altındaki dosyaları listeler. Bağların içine girilmez; okunamayan alt klasör
/// atlanan sayılır, kesik liste [FolderListCut] verir. Kökün kendisi okunamazsa hata verir. [cancelled] true dönünce
/// null döner. [maxFiles] aşılırsa [FolderTooBig].
Future<({List<FolderFile> files, int skipped})?> listFolder({
  required Future<FsListing> Function(String path) list,
  required String Function(String dir, String name) join,
  required String root,
  required bool Function() cancelled,
  int maxFiles = maxFolderFiles,
}) async {
  final files = <FolderFile>[];
  var skipped = 0;
  final queue = <(String, List<String>)>[(root, const [])];
  for (var i = 0; i < queue.length; i++) {
    if (cancelled()) return null;
    if (i >= _maxFolders) throw FolderTooBig(maxFiles);
    final (path, sub) = queue[i];
    final FsListing l;
    try {
      l = await list(path);
    } on RcRemoteException catch (e) {
      if (i == 0 || !isSkippable(e)) rethrow;
      skipped++;
      continue;
    }
    if (l.truncated) throw FolderListCut(l.path);
    for (final e in l.entries) {
      final full = join(l.path, e.name);
      if (e.isLink) {
        skipped++;
      } else if (e.isDir) {
        queue.add((full, [...sub, safeLocalName(e.name)]));
      } else {
        if (files.length == maxFiles) throw FolderTooBig(maxFiles);
        files.add(FolderFile(full, sub, e));
      }
    }
  }
  return (files: files, skipped: skipped);
}

/// Tek dosyayı ilgilendiren hata: atlanır, klasörün kalanı sürer.
bool isSkippable(RcRemoteException e) =>
    e.reason == null &&
    (e.code == RcErrorCode.permissionDenied ||
        e.code == RcErrorCode.notFound ||
        e.code == RcErrorCode.invalidParams ||
        // 1.15.3 ajanı kilitli dosyada `internal` döner.
        e.code == RcErrorCode.internal);
