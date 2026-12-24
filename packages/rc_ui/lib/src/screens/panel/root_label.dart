import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';

/// Kökün adı. Ajan adları Türkçe yollar; başka dilde türüne göre çevrilir, sürücünün kendi
/// adı ("Oyunlar (D:)") değişmez.
String rootLabel(RcLocalizations l10n, FsRoot r) {
  if (l10n.localeName == 'tr') return r.label;
  switch (r.kind) {
    case FsRootKind.desktop:
      return l10n.rootDesktop;
    case FsRootKind.documents:
      return l10n.rootDocuments;
    case FsRootKind.downloads:
      return l10n.rootDownloads;
    case FsRootKind.pictures:
      return r.label == 'DCIM' ? r.label : l10n.rootPictures;
    case FsRootKind.drive || FsRootKind.other:
      for (final (tr, name) in [
        ('Dahili depolama', l10n.rootInternal),
        ('SD kart', l10n.rootSdCard),
        ('Yerel Disk', l10n.rootLocalDisk),
        ('Çıkarılabilir Disk', l10n.rootRemovable),
      ]) {
        if (r.label == tr || r.label.startsWith('$tr ')) {
          return name + r.label.substring(tr.length);
        }
      }
      return r.label;
  }
}
