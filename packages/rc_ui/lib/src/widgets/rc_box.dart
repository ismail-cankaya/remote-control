import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../theme/rc_colors.dart';

/// Yuvarlak köşeli kutu (tasarım §6). [onTap] verilirse bütün kutu düğmedir. [disabledReason]
/// verilirse kutu pasiftir, neden yazılır ve dokunma çalışmaz.
class RcBox extends StatelessWidget {
  const RcBox({
    super.key,
    this.icon,
    this.title,
    this.subtitle,
    this.child,
    this.onTap,
    this.disabledReason,
    this.trailing,
    this.padding = const EdgeInsets.all(16),
  });

  final IconData? icon;
  final String? title;

  /// Başlığın altındaki kısa bilgi; [disabledReason] varsa onun yerine neden yazılır.
  final String? subtitle;
  final Widget? child;
  final VoidCallback? onTap;
  final String? disabledReason;

  /// Başlık satırının sağı (ör. "Tümü").
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final text = Theme.of(context).textTheme;
    final off = disabledReason != null;
    final sub = disabledReason ?? subtitle;
    final box = Material(
      color: c.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kBoxRadius),
        side: BorderSide(color: c.line),
      ),
      child: InkWell(
        onTap: off ? null : onTap,
        child: Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon case final i?) ...[
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Icon(i, size: 22, color: off ? c.muted : c.onSelected),
                ),
                const SizedBox(height: 12),
              ],
              if (title case final t?)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        t,
                        style: text.titleMedium?.copyWith(
                          color: off ? c.muted : c.ink,
                        ),
                      ),
                    ),
                    ?trailing,
                  ],
                ),
              if (sub != null)
                Text(sub, style: text.bodySmall?.copyWith(color: c.muted)),
              ?child,
            ],
          ),
        ),
      ),
    );
    if (onTap == null && !off) return box;
    return MergeSemantics(
      child: Semantics(button: true, enabled: !off, child: box),
    );
  }
}
