import 'package:material_ui/material_ui.dart';

import '../../help/help_here.dart';
import '../../l10n/rc_localizations.dart';
import '../../widgets/motion.dart';
import '../error_text.dart';

/// Başlıklı panel kartı.
class PanelSection extends StatelessWidget {
  const PanelSection({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(title, style: theme.textTheme.titleMedium),
          ),
          ...children,
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

/// Eylemi çalıştırır; başarıda [success] (varsa), hatada Türkçe açıklama
/// gösterir. Eylem başarılıysa true.
Future<bool> runAction(
  BuildContext context,
  Future<void> Function() action, {
  String? success,
}) async {
  final l10n = RcLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final nav = Navigator.maybeOf(context, rootNavigator: true);
  try {
    await action();
    if (success != null) {
      messenger.showSnackBar(SnackBar(content: Text(success)));
    }
    return true;
  } catch (e) {
    messenger.showSnackBar(
      helpSnackBar(l10n, nav, describeActionError(l10n, e), helpForError(e)),
    );
    return false;
  }
}

/// Onay penceresi; onaylanırsa true.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  String? body,
  required String confirmLabel,
  String? cancelLabel,
}) async {
  final l10n = RcLocalizations.of(context);
  final ok = await showRcDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: body == null ? null : Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(cancelLabel ?? l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}
