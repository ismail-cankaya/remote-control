import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../state/agent_gateway.dart';
import '../widgets/motion.dart';
import 'error_text.dart';

/// SAS kodunu gösterir; kullanıcı "Kodlar aynı" derse PC onayını bekler ve eşleşen ajanı döner.
/// İptalde (veya hata sonrası kapatmada) oturum iptal edilir ve null döner.
Future<PairedAgent?> showSasDialog(BuildContext context, SasSession session) =>
    showRcDialog<PairedAgent>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SasDialog(session),
    );

/// "042684" → "042 684" (okuması kolay).
String formatSas(String sas) =>
    sas.length == 6 ? '${sas.substring(0, 3)} ${sas.substring(3)}' : sas;

class _SasDialog extends StatefulWidget {
  const _SasDialog(this.session);
  final SasSession session;
  @override
  State<_SasDialog> createState() => _SasDialogState();
}

class _SasDialogState extends State<_SasDialog> {
  var _waiting = false;
  String? _error;

  Future<void> _confirm() async {
    setState(() {
      _waiting = true;
      _error = null;
    });
    try {
      final a = await widget.session.confirm();
      if (mounted) Navigator.of(context).pop(a);
    } catch (e) {
      if (mounted) {
        setState(() {
          _waiting = false;
          _error = describePairingError(RcLocalizations.of(context), e);
        });
      }
    }
  }

  Future<void> _cancel() async {
    await widget.session.cancel();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final theme = Theme.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.sasTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatSas(widget.session.sas),
            style: theme.textTheme.displaySmall?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 16),
          Text(l10n.sasBody),
          if (_waiting) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            Text(l10n.waitingForPc),
          ],
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: _cancel, child: Text(l10n.cancel)),
        if (_error == null)
          FilledButton(
            onPressed: _waiting ? null : _confirm,
            child: Text(l10n.sasMatch),
          ),
      ],
    );
  }
}
