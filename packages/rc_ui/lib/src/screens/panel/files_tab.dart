import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../nav/nav_state.dart';
import '../../state/app_prefs.dart';
import '../../state/files_providers.dart';
import '../../state/panel_providers.dart';
import '../../state/transfers.dart';
import '../error_text.dart';
import '../file_search_page.dart';
import '../file_viewer.dart';
import 'file_actions.dart';
import 'format.dart';
import 'mobile_data.dart';
import 'panel_common.dart';
import 'processes_tab.dart' show foldForSearch;
import 'transfers_sheet.dart';
import 'root_label.dart';

/// Klasörler önce; sonra [sort] ölçütü (boyut ve tarih büyükten küçüğe),
/// eşitlikte ad (Türkçe büyük/küçük harf duyarsız).
List<FsEntry> sortEntries(List<FsEntry> all, FileSort sort) {
  int byName(FsEntry a, FsEntry b) =>
      foldForSearch(a.name).compareTo(foldForSearch(b.name));
  final out = [...all];
  out.sort((a, b) {
    if (a.isDir != b.isDir) return a.isDir ? -1 : 1;
    final c = switch (sort) {
      FileSort.name => 0,
      FileSort.size => a.isDir ? 0 : b.size.compareTo(a.size),
      FileSort.date => b.modified.compareTo(a.modified),
    };
    return c != 0 ? c : byName(a, b);
  });
  return out;
}

/// Yol çubuğu parçaları: `C:\Users\ali` → `C:`, `Users`, `ali` (her biri
/// tam yoluyla). `/` ayırıcılı yollar da desteklenir.
List<({String label, String path})> pathCrumbs(String path) {
  final win = RegExp(r'^[A-Za-z]:\\').hasMatch(path);
  final sep = win ? r'\' : '/';
  final head = win ? path.substring(0, 3) : '/';
  final out = [(label: win ? path.substring(0, 2) : '/', path: head)];
  var cur = head;
  for (final part in path.substring(head.length).split(sep)) {
    if (part.isEmpty) continue;
    cur = cur.endsWith(sep) ? '$cur$part' : '$cur$sep$part';
    out.add((label: part, path: cur));
  }
  return out;
}

/// Dosyalar sekmesi: kökler → klasörler, yol çubuğu, sıralama, gizli
/// dosyalar, yeni klasör, ad değiştirme, (çoklu) silme, indirme/yükleme
/// (aktarım listesi).
class FilesTab extends ConsumerStatefulWidget {
  const FilesTab({super.key, required this.agent, required this.caps});
  final PairedAgent agent;
  final Capabilities? caps;

  @override
  ConsumerState<FilesTab> createState() => _FilesTabState();
}

class _FilesTabState extends ConsumerState<FilesTab> {
  String? _path; // null: kökler
  late var _sort = ref.read(appPrefsProvider).fileSort;
  final _selected = <String>{}; // tam yollar

  late final NavNotifier _nav = ref.read(navProvider.notifier);

  @override
  void initState() {
    super.initState();
    _nav.addBackHandler(_back);
    _path = ref.read(filesOpenAtProvider).take(widget.agent.deviceId);
  }

  @override
  void dispose() {
    _nav.removeBackHandler(_back);
    super.dispose();
  }

  /// Geri tuşu: önce seçim kalkar, sonra üst klasöre çıkılır; köklerde bölümden çıkılır.
  bool _back() {
    if (_selected.isNotEmpty) {
      setState(_selected.clear);
    } else if (_path != null) {
      _up();
    } else {
      return false;
    }
    return true;
  }

  bool get _canWrite =>
      widget.caps?.of(Cap.fsWrite) == CapabilityState.available;

  String _join(String dir, String name) => ref
      .read(agentSessionProvider(widget.agent.deviceId))
      .requireValue
      .fsJoin(dir, name);

  void _go(String? path) => setState(() {
    _path = path;
    _selected.clear();
  });

  void _up() {
    final p = _path;
    if (p == null) return;
    final c = pathCrumbs(p);
    _go(c.length > 1 ? c[c.length - 2].path : null);
  }

  void _refresh(bool hidden) => ref.invalidate(
    fsListingProvider((
      deviceId: widget.agent.deviceId,
      path: _path!,
      showHidden: hidden,
    )),
  );

  Future<void> _mkdir(bool hidden) async {
    final l10n = RcLocalizations.of(context);
    final name = await askFileName(
      context,
      title: l10n.filesNewFolder,
      confirmLabel: l10n.filesCreate,
    );
    if (name == null || !mounted) return;
    final s = ref
        .read(agentSessionProvider(widget.agent.deviceId))
        .requireValue;
    await runAction(
      context,
      () => s.fsMkdir(s.fsJoin(_path!, name)),
      success: l10n.filesFolderCreated,
    );
    _refresh(hidden);
  }

  Future<void> _rename(FsEntry e, bool hidden) async {
    final l10n = RcLocalizations.of(context);
    final name = await askFileName(
      context,
      title: l10n.filesRename,
      confirmLabel: l10n.filesSave,
      initial: e.name,
    );
    if (name == null || name == e.name || !mounted) return;
    final s = ref
        .read(agentSessionProvider(widget.agent.deviceId))
        .requireValue;
    await runAction(
      context,
      () => s.fsRename(s.fsJoin(_path!, e.name), name),
      success: l10n.filesRenamed,
    );
    _refresh(hidden);
  }

  Future<void> _download(String path, FsEntry e) async {
    final mobile = await askMobileData(context, ref);
    if (mobile == null || !mounted) return;
    final n = ref.read(transfersProvider.notifier);
    if (e.isDir) {
      n.downloadFolder(
        widget.agent,
        path,
        e.name,
        showHidden:
            ref.read(showHiddenProvider(widget.agent.deviceId)).value ?? false,
        mobileOk: mobile,
      );
    } else {
      n.download(widget.agent, path, e, mobileOk: mobile);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(RcLocalizations.of(context).transferAdded(e.name)),
      ),
    );
  }

  /// Dosyayı önbelleğe indirip açar (ADR-0045).
  Future<void> _open(String path, FsEntry e) async {
    if (await askMobileData(context, ref) == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FileViewer(
          agent: widget.agent,
          path: path,
          entry: e,
          onDownload: () => _download(path, e),
        ),
      ),
    );
  }

  /// Açık klasörde, köklerdeyken bütün bilgisayarda arar (ADR-0057).
  Future<void> _search(bool hidden) async {
    final folder = await Navigator.of(context).push(
      MaterialPageRoute<String>(
        builder: (_) => FileSearchPage(
          agent: widget.agent,
          path: _path,
          showHidden: hidden,
          onOpen: _open,
          onDownload: _download,
        ),
      ),
    );
    if (folder != null && mounted) _go(folder);
  }

  Future<void> _upload() async {
    final l10n = RcLocalizations.of(context);
    final dir = _path!;
    final files = await ref.read(uploadSourceProvider).pick();
    if (files.isEmpty || !mounted) return;
    final mobile = await askMobileData(
      context,
      ref,
    ); // seçimin tamamı için bir kez
    if (mobile == null || !mounted) return;
    final n = ref.read(transfersProvider.notifier);
    for (final f in files) {
      n.upload(widget.agent, f, _join(dir, f.name), mobileOk: mobile);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          files.length == 1
              ? l10n.transferAdded(files.single.name)
              : l10n.transferAddedMany(files.length),
        ),
      ),
    );
  }

  Future<void> _delete(List<String> paths, bool hidden) async {
    final s = ref
        .read(agentSessionProvider(widget.agent.deviceId))
        .requireValue;
    final names = <String, String>{
      for (final p in paths) p: pathCrumbs(p).last.label,
    };
    await deleteEntries(
      context,
      s,
      paths,
      (p) => names[p] ?? p,
      // Android'de geri dönüşüm yok (unsupported); PC'de oturum yoksa (no_session) ikinci onay.
      recycle: widget.caps?.of(Cap.fsRecycle) != CapabilityState.unsupported,
    );
    if (!mounted) return;
    setState(_selected.clear);
    _refresh(hidden);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final hiddenAsync = ref.watch(showHiddenProvider(widget.agent.deviceId));
    final hidden = hiddenAsync.value ?? false;
    return Column(
      children: [
        if (_selected.isNotEmpty)
          _selectionBar(l10n, hidden)
        else
          _toolbar(l10n, hidden),
        const Divider(height: 1),
        Expanded(
          child: _path == null
              ? _roots(l10n)
              : hiddenAsync.hasValue
              ? _listing(l10n, hidden)
              : const Center(child: CircularProgressIndicator()),
        ),
      ],
    );
  }

  Widget _toolbar(RcLocalizations l10n, bool hidden) {
    final crumbs = _path == null
        ? const <({String label, String path})>[]
        : pathCrumbs(_path!);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: l10n.filesUp,
            icon: const Icon(Icons.arrow_upward),
            onPressed: _path == null ? null : _up,
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true, // derin yollarda son klasör görünür kalır
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => _go(null),
                    child: Text(l10n.filesRoots),
                  ),
                  for (final c in crumbs) ...[
                    const Icon(Icons.chevron_right, size: 18),
                    TextButton(
                      onPressed: c.path == _path ? null : () => _go(c.path),
                      child: Text(c.label),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (widget.caps?.of(Cap.fsSearch) == CapabilityState.available)
            IconButton(
              tooltip: l10n.filesSearch,
              icon: const Icon(Icons.search),
              onPressed: () => _search(hidden),
            ),
          _transfersButton(l10n),
          if (_path != null && _canWrite)
            IconButton(
              tooltip: l10n.filesUpload,
              icon: const Icon(Icons.upload_file_outlined),
              onPressed: _upload,
            ),
          if (_path != null && _canWrite)
            IconButton(
              tooltip: l10n.filesNewFolder,
              icon: const Icon(Icons.create_new_folder_outlined),
              onPressed: () => _mkdir(hidden),
            ),
          if (_path != null)
            PopupMenuButton<FileSort>(
              tooltip: l10n.filesSort,
              icon: const Icon(Icons.sort),
              initialValue: _sort,
              onSelected: (s) => setState(() => _sort = s),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: FileSort.name,
                  child: Text(l10n.filesSortName),
                ),
                PopupMenuItem(
                  value: FileSort.size,
                  child: Text(l10n.filesSortSize),
                ),
                PopupMenuItem(
                  value: FileSort.date,
                  child: Text(l10n.filesSortDate),
                ),
              ],
            ),
          // Gizli dosyalar: Ayarlar → Cihazlar (aynı ayar iki yerde durmaz).
          IconButton(
            tooltip: l10n.refresh,
            icon: const Icon(Icons.refresh),
            onPressed: () {
              if (_path == null) {
                ref.invalidate(fsRootsProvider(widget.agent.deviceId));
              } else {
                _refresh(hidden);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _transfersButton(RcLocalizations l10n) {
    final active = ref
        .watch(transfersProvider)
        .where(
          (t) =>
              t.deviceId == widget.agent.deviceId &&
              (t.status == TransferStatus.queued ||
                  t.status == TransferStatus.running),
        )
        .length;
    return IconButton(
      tooltip: l10n.transfersTitle,
      icon: Badge(
        isLabelVisible: active > 0,
        label: Text('$active'),
        child: const Icon(Icons.swap_vert),
      ),
      onPressed: () => showTransfersSheet(context, widget.agent.deviceId),
    );
  }

  Widget _selectionBar(RcLocalizations l10n, bool hidden) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
    child: Row(
      children: [
        IconButton(
          tooltip: l10n.filesClearSelection,
          icon: const Icon(Icons.close),
          onPressed: () => setState(_selected.clear),
        ),
        Expanded(child: Text(l10n.filesSelected(_selected.length))),
        IconButton(
          tooltip: l10n.filesDeleteSelected,
          icon: const Icon(Icons.delete_outline),
          onPressed: () => _delete(_selected.toList(), hidden),
        ),
      ],
    ),
  );

  Widget _roots(RcLocalizations l10n) {
    final async = ref.watch(fsRootsProvider(widget.agent.deviceId));
    return switch (async) {
      AsyncValue(:final value?) => ListView(
        children: [
          for (final r in value.roots)
            ListTile(
              leading: Icon(switch (r.kind) {
                FsRootKind.drive => Icons.storage,
                FsRootKind.desktop => Icons.desktop_windows_outlined,
                FsRootKind.documents => Icons.description_outlined,
                FsRootKind.downloads => Icons.download_outlined,
                FsRootKind.pictures => Icons.photo_library_outlined,
                FsRootKind.other => Icons.folder_outlined,
              }),
              title: Text(rootLabel(l10n, r)),
              subtitle: Text(
                r.totalBytes != null && r.freeBytes != null
                    ? l10n.filesDriveSpace(
                        formatBytes(r.freeBytes!),
                        formatBytes(r.totalBytes!),
                      )
                    : r.path,
              ),
              onTap: () => _go(r.path),
            ),
        ],
      ),
      AsyncError(:final error) => _message(_listError(l10n, error)),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }

  String _listError(RcLocalizations l10n, Object e) => switch (e) {
    RcRemoteException(code: RcErrorCode.permissionDenied) =>
      l10n.filesErrPermission,
    RcRemoteException(code: RcErrorCode.notFound) => l10n.filesErrNotFound,
    _ => describeError(l10n, e),
  };

  Widget _message(String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );

  Widget _listing(RcLocalizations l10n, bool hidden) {
    final async = ref.watch(
      fsListingProvider((
        deviceId: widget.agent.deviceId,
        path: _path!,
        showHidden: hidden,
      )),
    );
    return switch (async) {
      AsyncValue(:final value?) => _entries(l10n, value, hidden),
      AsyncError(:final error) => _message(_listError(l10n, error)),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }

  Widget _entries(RcLocalizations l10n, FsListing listing, bool hidden) {
    final items = sortEntries(listing.entries, _sort);
    final dates = DateFormat('dd.MM.yyyy HH:mm');

    return Column(
      children: [
        if (listing.truncated)
          MaterialBanner(
            content: Text(l10n.filesTruncated),
            actions: const [SizedBox.shrink()],
          ),
        Expanded(
          child: items.isEmpty
              ? _message(l10n.filesEmpty)
              : ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final e = items[i];
                    final path = _join(listing.path, e.name);
                    final selected = _selected.contains(path);
                    final when = dates.format(e.modified.toLocal());
                    return ListTile(
                      dense: true,
                      selected: selected,
                      leading: Icon(
                        selected
                            ? Icons.check_circle
                            : e.isDir
                            ? (e.isLink
                                  ? Icons.folder_special_outlined
                                  : Icons.folder_outlined)
                            : (e.isLink
                                  ? Icons.link
                                  : Icons.insert_drive_file_outlined),
                      ),
                      title: Text(e.name),
                      subtitle: Text(
                        e.isDir ? when : '${formatBytes(e.size)} · $when',
                      ),
                      onTap: () {
                        if (_selected.isNotEmpty) {
                          setState(
                            () => selected
                                ? _selected.remove(path)
                                : _selected.add(path),
                          );
                        } else if (e.isDir) {
                          _go(path);
                        } else {
                          _open(path, e);
                        }
                      },
                      onLongPress: _canWrite
                          ? () => setState(
                              () => selected
                                  ? _selected.remove(path)
                                  : _selected.add(path),
                            )
                          : null,
                      trailing: _selected.isEmpty
                          ? PopupMenuButton<String>(
                              icon: const Icon(Icons.more_vert),
                              onSelected: (v) => switch (v) {
                                'download' => _download(path, e),
                                'rename' => _rename(e, hidden),
                                'delete' => _delete([path], hidden),
                                _ => null,
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                  value: 'download',
                                  child: Text(
                                    e.isDir
                                        ? l10n.filesDownloadFolder
                                        : l10n.filesDownload,
                                  ),
                                ),
                                if (_canWrite) ...[
                                  PopupMenuItem(
                                    value: 'rename',
                                    child: Text(l10n.filesRename),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text(l10n.filesDelete),
                                  ),
                                ],
                              ],
                            )
                          : null,
                    );
                  },
                ),
        ),
      ],
    );
  }
}
