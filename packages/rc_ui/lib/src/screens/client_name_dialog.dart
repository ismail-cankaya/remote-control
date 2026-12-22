import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../state/providers.dart';

/// "Bu kumandanın adı": kumandanın PC'de görünen adını değiştirir.
Future<void> showClientNameDialog(BuildContext context) async {
  final container = ProviderScope.containerOf(context);
  final current = await container.read(clientNameProvider.future);
  if (!context.mounted) return;
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _ClientNameDialog(initial: current),
  );
  if (name != null) await container.read(clientNameProvider.notifier).set(name);
}

class _ClientNameDialog extends StatefulWidget {
  const _ClientNameDialog({required this.initial});
  final String initial;

  @override
  State<_ClientNameDialog> createState() => _ClientNameDialogState();
}

class _ClientNameDialogState extends State<_ClientNameDialog> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final valid = _c.text.trim().isNotEmpty;
    return AlertDialog(
      title: Text(l10n.clientNameTitle),
      content: TextField(
        controller: _c,
        autofocus: true,
        maxLength: kMaxClientNameLength,
        decoration: InputDecoration(helperText: l10n.clientNameHint),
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
