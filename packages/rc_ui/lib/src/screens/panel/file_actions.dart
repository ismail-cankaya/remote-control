import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/agent_session.dart';
import '../../widgets/motion.dart';
import 'panel_common.dart';

final _forbidden = RegExp(r'[\\/:*?"<>|\x00-\x1f]');

/// Windows dosya adı denetimi (protocol/README.md §5.8 yol kuralları);
/// geçerliyse null.
String? validateFileName(RcLocalizations l10n, String name) {
  if (name.trim().isEmpty) return l10n.filesNameEmpty;
  if (_forbidden.hasMatch(name) || name == '.' || name == '..') {
    return l10n.filesNameInvalid;
  }
  if (name.endsWith('.') || name.endsWith(' ')) return l10n.filesNameTrailing;
  return null;
}

/// Ad sorar ([initial] varsa seçili gelir); geçersiz adda pencere kapanmaz.
Future<String?> askFileName(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String initial = '',
}) {
  return showRcDialog<String>(
    context: context,
    builder: (_) =>
        _NameDialog(title: title, confirmLabel: confirmLabel, initial: initial),
  );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.confirmLabel,
    required this.initial,
  });
  final String title;
  final String confirmLabel;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _c = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void initState() {
    super.initState();
    // Uzantıdan önceki kısım seçili gelir ("rapor.pdf" → "rapor").
    final dot = widget.initial.lastIndexOf('.');
    _c.selection = TextSelection(
      baseOffset: 0,
      extentOffset: dot > 0 ? dot : widget.initial.length,
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = RcLocalizations.of(context);
    final err = validateFileName(l10n, _c.text);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    Navigator.pop(context, _c.text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _c,
        autofocus: true,
        decoration: InputDecoration(
          labelText: l10n.filesName,
          errorText: _error,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}

String deleteFailureReason(RcLocalizations l10n, String? code) =>
    switch (code) {
      RcErrorCode.permissionDenied => l10n.filesCodePermission,
      RcErrorCode.notFound => l10n.filesCodeNotFound,
      RcErrorCode.unavailable => l10n.filesCodeUnavailable,
      _ => l10n.filesCodeOther,
    };

/// Onay → Geri Dönüşüm Kutusu; PC'de oturum yoksa ikinci onayla kalıcı
/// silme. Ajanda geri dönüşüm hiç yoksa ([recycle] false, ör. Android) iki onay
/// ardından geri dönüşüm denenmeden doğrudan kalıcı silme (ADR-0026). Başarısız öğeler listelenir. Bir şey silindiyse true.
Future<bool> deleteEntries(
  BuildContext context,
  AgentSession session,
  List<String> paths,
  String Function(String path) nameOf, {
  bool recycle = true,
}) async {
  final l10n = RcLocalizations.of(context);
  final what = paths.length == 1
      ? l10n.filesConfirmDeleteOne(nameOf(paths.single))
      : l10n.filesConfirmDeleteMany(paths.length);
  final ok = await confirmDialog(
    context,
    title: what,
    body: recycle ? l10n.filesDeleteToBin : l10n.filesNoBinBody,
    confirmLabel: l10n.filesDelete,
  );
  if (!ok || !context.mounted) return false;
  if (!recycle) {
    // ADR-0026: geri dönüşüm yok → ikinci onay, istek doğrudan kalıcı.
    final sure = await confirmDialog(
      context,
      title: l10n.filesPermanentTitle,
      body: l10n.filesPermanentNoBinBody,
      confirmLabel: l10n.filesPermanentAction,
    );
    if (!sure || !context.mounted) return false;
  }

  List<DeleteResult>? results;
  var permanent = false;
  final done = await runAction(context, () async {
    try {
      results = await session.fsDelete(paths, permanent: !recycle);
    } on RcNoSessionException {
      permanent = true;
    }
  });
  if (!done || !context.mounted) return false;
  if (permanent) {
    final sure = await confirmDialog(
      context,
      title: l10n.filesPermanentTitle,
      body: l10n.filesPermanentBody,
      confirmLabel: l10n.filesPermanentAction,
    );
    if (!sure || !context.mounted) return false;
    final again = await runAction(context, () async {
      results = await session.fsDelete(paths, permanent: true);
    });
    if (!again || !context.mounted) return false;
  }

  final failed = [
    for (final r in results!)
      if (!r.ok) r,
  ];
  if (failed.isEmpty) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(l10n.filesDeleted)));
  } else {
    await showRcDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.filesDeleteFailedTitle),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final r in failed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    '${nameOf(r.path)} — ${deleteFailureReason(l10n, r.code)}',
                  ),
                ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.filesOk),
          ),
        ],
      ),
    );
  }
  return failed.length < paths.length;
}
