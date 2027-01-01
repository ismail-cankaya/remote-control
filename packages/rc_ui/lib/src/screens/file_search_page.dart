import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../help/help_page.dart';
import '../state/panel_providers.dart';
import 'error_text.dart';
import 'panel/files_tab.dart' show pathCrumbs;
import 'panel/format.dart';

/// Dosyaları adıyla arama (ADR-0057). [path] null ise bütün bilgisayarda. Sonuçtaki klasöre
/// dokununca ya da "Klasörünü aç" seçilince o klasörün yoluyla kapanır.
class FileSearchPage extends ConsumerStatefulWidget {
  const FileSearchPage({
    super.key,
    required this.agent,
    required this.path,
    required this.showHidden,
    required this.onOpen,
    required this.onDownload,
  });
  final PairedAgent agent;
  final String? path;
  final bool showHidden;
  final void Function(String path, FsEntry entry) onOpen;
  final void Function(String path, FsEntry entry) onDownload;

  @override
  ConsumerState<FileSearchPage> createState() => _FileSearchPageState();
}

class _FileSearchPageState extends ConsumerState<FileSearchPage> {
  final _query = TextEditingController();

  /// Son aramanın sırası: geç gelen eski yanıt yok sayılır.
  var _run = 0;
  var _searching = false;
  FsSearchResult? _result;
  String? _error;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _query.text.trim();
    if (q.replaceAll(RegExp(r'[*\s]'), '').isEmpty) return;
    final run = ++_run;
    setState(() {
      _searching = true;
      _result = null;
      _error = null;
    });
    FsSearchResult? result;
    String? error;
    try {
      final s = await ref.read(
        agentSessionProvider(widget.agent.deviceId).future,
      );
      result = await s.fsSearch(
        q,
        path: widget.path,
        showHidden: widget.showHidden,
      );
    } on Exception catch (e) {
      if (mounted) error = describeActionError(RcLocalizations.of(context), e);
    }
    if (!mounted || run != _run) return;
    setState(() {
      _searching = false;
      _result = result;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final path = widget.path;
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _query,
          autofocus: true,
          maxLength: 200,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(),
          decoration: InputDecoration(
            hintText: l10n.filesSearchIn(
              path == null ? l10n.filesRoots : pathCrumbs(path).last.label,
            ),
            border: InputBorder.none,
            counterText: '',
          ),
        ),
        actions: [
          IconButton(
            tooltip: l10n.filesSearch,
            icon: const Icon(Icons.search),
            onPressed: _search,
          ),
          IconButton(
            tooltip: l10n.helpHere,
            icon: const Icon(Icons.help_outline),
            onPressed: () => openHelp(context, topic: 'search-files'),
          ),
        ],
      ),
      body: SafeArea(child: _body(l10n)),
    );
  }

  Widget _message(String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );

  Widget _body(RcLocalizations l10n) {
    if (_searching) {
      return Column(
        children: [
          const LinearProgressIndicator(),
          Expanded(child: _message(l10n.filesSearching)),
        ],
      );
    }
    if (_error case final e?) return _message(e);
    final r = _result;
    if (r == null) return _message(l10n.filesSearchHint);
    if (r.entries.isEmpty) {
      return _message(
        r.truncated ? l10n.filesSearchNoneSoFar : l10n.filesSearchNone,
      );
    }
    final dates = DateFormat('dd.MM.yyyy HH:mm');
    return Column(
      children: [
        if (r.truncated)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(l10n.filesSearchMore),
          ),
        Expanded(
          child: ListView.builder(
            itemCount: r.entries.length,
            itemBuilder: (_, i) => _row(l10n, r.entries[i], dates),
          ),
        ),
      ],
    );
  }

  Widget _row(RcLocalizations l10n, FsEntry e, DateFormat dates) {
    final path = e.path!;
    final crumbs = pathCrumbs(path);
    final parent = crumbs.length > 1 ? crumbs[crumbs.length - 2].path : path;
    final when = dates.format(e.modified.toLocal());
    return ListTile(
      dense: true,
      leading: Icon(
        e.isDir ? Icons.folder_outlined : Icons.insert_drive_file_outlined,
      ),
      title: Text(e.name),
      subtitle: Text(
        '$parent\n${e.isDir ? when : '${formatBytes(e.size)} · $when'}',
      ),
      isThreeLine: true,
      onTap: () =>
          e.isDir ? Navigator.of(context).pop(path) : widget.onOpen(path, e),
      trailing: PopupMenuButton<String>(
        icon: const Icon(Icons.more_vert),
        onSelected: (v) => v == 'download'
            ? widget.onDownload(path, e)
            : Navigator.of(context).pop(parent),
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'download',
            child: Text(
              e.isDir ? l10n.filesDownloadFolder : l10n.filesDownload,
            ),
          ),
          PopupMenuItem(value: 'folder', child: Text(l10n.filesOpenFolder)),
        ],
      ),
    );
  }
}
