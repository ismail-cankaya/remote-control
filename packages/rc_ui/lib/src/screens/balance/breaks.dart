import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../widgets/settings_group.dart';

/// Mola ayarının özeti; kapalıysa null.
String? balanceBreaksText(RcLocalizations l10n, BalanceBreaks b) => b.isOff
    ? null
    : [
        if (b.every > 0)
          b.force
              ? l10n.breaksForced(b.every, b.length)
              : l10n.breaksReminder(b.every, b.length),
        if (b.eyes) l10n.breaksEyesOn,
      ].join(' · ');

/// Mola ve göz dinlendirme (5.6.13, ADR-0082); vazgeçilirse null.
Future<BalanceBreaks?> showBreaksDialog(
  BuildContext context,
  String name,
  BalanceBreaks value,
) => showDialog<BalanceBreaks>(
  context: context,
  builder: (_) => _BreaksDialog(name: name, value: value),
);

class _BreaksDialog extends StatefulWidget {
  const _BreaksDialog({required this.name, required this.value});
  final String name;
  final BalanceBreaks value;

  @override
  State<_BreaksDialog> createState() => _BreaksDialogState();
}

class _BreaksDialogState extends State<_BreaksDialog> {
  late bool _eyes = widget.value.eyes;
  late bool _force = widget.value.force;
  late int _every = widget.value.every;
  late int _length = widget.value.every == 0 ? 5 : widget.value.length;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final label = Theme.of(context).textTheme.labelLarge;
    Map<int, String> minutes(List<int> list, int now) => {
      for (final m in {...list, now}.toList()..sort())
        m: m == 0 ? l10n.breaksNone : l10n.breaksMinutes(m),
    };
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.breaksDialog(widget.name)),
      content: SizedBox(
        width: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.breaksEyes),
              subtitle: Text(l10n.breaksEyesHint),
              value: _eyes,
              onChanged: (v) => setState(() => _eyes = v),
            ),
            const SizedBox(height: 16),
            Text(l10n.breaksEvery, style: label),
            const SizedBox(height: 8),
            RcChoice<int>(
              options: minutes(const [0, 30, 45, 60, 90], _every),
              value: _every,
              onChanged: (v) => setState(() => _every = v),
            ),
            if (_every > 0) ...[
              const SizedBox(height: 16),
              Text(l10n.breaksLength, style: label),
              const SizedBox(height: 8),
              RcChoice<int>(
                options: minutes(const [5, 10, 15], _length),
                value: _length,
                onChanged: (v) => setState(() => _length = v),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.breaksForce),
                subtitle: Text(l10n.breaksForceHint),
                value: _force,
                onChanged: (v) => setState(() => _force = v),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(
            BalanceBreaks(
              eyes: _eyes,
              every: _every,
              length: _every == 0 ? 0 : _length,
              force: _every > 0 && _force,
            ),
          ),
          child: Text(l10n.balanceSave),
        ),
      ],
    );
  }
}
