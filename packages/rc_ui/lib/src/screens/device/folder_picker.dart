import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/files_providers.dart';
import '../../widgets/motion.dart';
import '../error_text.dart';
import '../panel/root_label.dart';

/// Karşı cihazda klasör seçtirir; vazgeçilirse null.
Future<String?> pickRemoteFolder(BuildContext context, String deviceId) =>
    showRcDialog<String>(
      context: context,
      builder: (_) => _FolderPicker(deviceId: deviceId),
    );

class _FolderPicker extends ConsumerStatefulWidget {
  const _FolderPicker({required this.deviceId});
  final String deviceId;

  @override
  ConsumerState<_FolderPicker> createState() => _FolderPickerState();
}

class _FolderPickerState extends ConsumerState<_FolderPicker> {
  /// Açılan klasörler; boşsa sürücüler ve kısayollar.
  final _stack = <(String path, String label)>[];

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final at = _stack.lastOrNull;
    final AsyncValue<List<(String, String)>> items = at == null
        ? ref
              .watch(fsRootsProvider(widget.deviceId))
              .whenData(
                (r) => [for (final x in r.roots) (x.path, rootLabel(l10n, x))],
              )
        : ref
              .watch(
                fsListingProvider((
                  deviceId: widget.deviceId,
                  path: at.$1,
                  showHidden: false,
                )),
              )
              .whenData(
                (l) => [
                  for (final e in l.entries)
                    if (e.isDir)
                      (
                        l.path.endsWith(r'\')
                            ? '${l.path}${e.name}'
                            : '${l.path}\\${e.name}',
                        e.name,
                      ),
                ]..sort((a, b) => a.$2.compareTo(b.$2)),
              );
    return AlertDialog(
      title: Text(l10n.folderPickTitle),
      content: SizedBox(
        width: 420,
        height: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (at != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.arrow_upward),
                title: Text(
                  at.$1,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => setState(_stack.removeLast),
              ),
            Expanded(
              child: switch (items) {
                AsyncValue(value: []) => Center(child: Text(l10n.folderEmpty)),
                AsyncValue(:final value?) => ListView(
                  children: [
                    for (final (path, label) in value)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.folder_outlined),
                        title: Text(label),
                        onTap: () => setState(() => _stack.add((path, label))),
                      ),
                  ],
                ),
                AsyncError(:final error) => Center(
                  child: Text(describeError(l10n, error)),
                ),
                _ => const Center(child: CircularProgressIndicator()),
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.giveUp),
        ),
        FilledButton(
          onPressed: at == null ? null : () => Navigator.pop(context, at.$1),
          child: Text(l10n.folderPickThis),
        ),
      ],
    );
  }
}
