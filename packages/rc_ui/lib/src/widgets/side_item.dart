import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../theme/rc_colors.dart';

/// Kilitli işlevin satırındaki simge.
class LockMark extends StatelessWidget {
  const LockMark(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Icon(
    Icons.lock_outline,
    size: 16,
    color: RcColors.of(context).muted,
    semanticLabel: label,
  );
}

/// Yan menü satırı: seçili olan zeminiyle ve ekran okuyucuya "seçili" olarak belli olur.
class SideItem extends StatelessWidget {
  const SideItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.trailing,
    this.indent = 0,
    this.disabledReason,
    this.raised = false,
    this.minHeight = 40,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? trailing;
  final double indent;

  /// true: seçili değilken de zeminli (telefon menüsündeki kutucuklar).
  final bool raised;
  final double minHeight;

  /// Verilirse satır pasiftir ve neden altında yazılır.
  final String? disabledReason;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final text = Theme.of(context).textTheme;
    final off = disabledReason != null;
    final color = off
        ? c.muted
        : selected
        ? c.onSelected
        : c.ink;
    return Padding(
      padding: EdgeInsets.only(left: indent, bottom: 2),
      child: MergeSemantics(
        child: Semantics(
          button: true,
          selected: selected,
          enabled: !off,
          child: Material(
            color: selected
                ? c.selected
                : raised
                ? c.raised
                : c.surface.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(kButtonRadius),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: off ? null : onTap,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: minHeight),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Icon(icon, size: 19, color: color),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: text.labelLarge?.copyWith(color: color),
                            ),
                            if (disabledReason case final r?)
                              Text(
                                r,
                                style: text.bodySmall?.copyWith(color: c.muted),
                              ),
                          ],
                        ),
                      ),
                      if (trailing case final w?) ...[
                        const SizedBox(width: 8),
                        w,
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
