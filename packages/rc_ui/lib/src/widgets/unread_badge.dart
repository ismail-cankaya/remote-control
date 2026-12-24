import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';

/// Okunmamış mesaj sayısı; 0 ise yer kaplamaz.
class UnreadBadge extends StatelessWidget {
  const UnreadBadge(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) => count == 0
      ? const SizedBox.shrink()
      : Semantics(
          label: RcLocalizations.of(context).messagesUnread(count),
          excludeSemantics: true,
          child: Badge(label: Text(count > 99 ? '99+' : '$count')),
        );
}
