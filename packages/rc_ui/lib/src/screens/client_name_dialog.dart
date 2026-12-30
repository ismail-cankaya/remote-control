import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../state/providers.dart';
import '../widgets/motion.dart';

/// "Bu kumandanın adı": kumandanın bağlandığı cihazlarda görünen adını değiştirir.
Future<void> showClientNameDialog(BuildContext context) async {
  final container = ProviderScope.containerOf(context);
  final current = await container.read(clientNameProvider.future);
  if (!context.mounted) return;
  final l10n = RcLocalizations.of(context);
  final name = await showNameDialog(
    context,
    title: l10n.clientNameTitle,
    hint: l10n.clientNameHint,
    initial: current,
  );
  if (name != null) await container.read(clientNameProvider.notifier).set(name);
}

/// Ad sorar; vazgeçilirse null. [allowEmpty] değilse boş ad kaydedilmez.
Future<String?> showNameDialog(
  BuildContext context, {
  required String title,
  required String hint,
  required String initial,
  bool allowEmpty = false,
}) => showRcDialog<String>(
  context: context,
  builder: (_) => _NameDialog(
    title: title,
    hint: hint,
    initial: initial,
    allowEmpty: allowEmpty,
  ),
);

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.hint,
    required this.initial,
    required this.allowEmpty,
  });
  final String title;
  final String hint;
  final String initial;
  final bool allowEmpty;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final valid = widget.allowEmpty || _c.text.trim().isNotEmpty;
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _c,
        autofocus: true,
        maxLength: kMaxClientNameLength,
        decoration: InputDecoration(helperText: widget.hint, helperMaxLines: 3),
        onChanged: (_) => setState(() {}),
        onSubmitted: valid ? (v) => Navigator.pop(context, v) : null,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: valid ? () => Navigator.pop(context, _c.text) : null,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
