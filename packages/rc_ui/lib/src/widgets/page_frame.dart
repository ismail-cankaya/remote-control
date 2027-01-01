import 'package:material_ui/material_ui.dart';

import '../help/help_here.dart';
import '../theme.dart';
import '../theme/rc_colors.dart';

/// Kabuğun sayfalara verdiği bilgi: başlığın soluna konacak düğme (telefonda menü,
/// PC'de yan menü kapalıyken onu açan düğme).
class ShellScope extends InheritedWidget {
  const ShellScope({super.key, this.leading, required super.child});
  final Widget? leading;

  static ShellScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellScope>();

  @override
  bool updateShouldNotify(ShellScope old) => old.leading != leading;
}

/// Sayfa kenar boşluğu.
double pagePadding(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= 900 ? 28 : 16;

/// Başlıklı sayfa: solda düğme, başlık ve altındaki durum, sağda eylemler; altında [child].
class PageFrame extends StatelessWidget {
  const PageFrame({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.help,
    this.actions = const [],
    required this.child,
  });
  final String title;
  final Widget? subtitle;

  /// Sayfanın kendi düğmesi (geri); kabuğunkinden sonra gelir.
  final Widget? leading;

  /// Verilirse başlığın yanında soru işareti durur ve bu anlatımı açar.
  final String? help;
  final List<Widget> actions;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = pagePadding(context);
    final shell = ShellScope.of(context)?.leading;
    // Dar ekranda menü düğmesinin yanında büyük başlığa yer kalmaz.
    final big =
        leading == null &&
        (shell == null || MediaQuery.sizeOf(context).width >= 600);
    final text = Theme.of(context).textTheme;
    final style = big ? text.headlineMedium : text.titleLarge;
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(p, 12, p, 12),
            child: Row(
              // Düğmeler başlığın satır sayısından bağımsız aynı yerde kalır.
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final w in [shell, leading])
                  if (w != null) ...[w, const SizedBox(width: 12)],
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: kTouchTarget),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Semantics(
                          header: true,
                          child: switch (help) {
                            final h? => HelpTitle(
                              title,
                              topic: h,
                              maxLines: 2,
                              style: style,
                              subtitle: subtitle,
                            ),
                            null => Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: style,
                            ),
                          },
                        ),
                        if (help == null) ?subtitle,
                      ],
                    ),
                  ),
                ),
                for (final a in actions) ...[const SizedBox(width: 8), a],
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// Başlıktaki kare düğme (menü, geri, seçenekler).
class SquareButton extends StatelessWidget {
  const SquareButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.primary = false,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
      style: IconButton.styleFrom(
        fixedSize: const Size.square(kTouchTarget),
        minimumSize: const Size.square(kTouchTarget),
        backgroundColor: primary ? c.accent : c.raised,
        foregroundColor: primary ? c.onAccent : c.ink,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kButtonRadius),
        ),
      ),
    );
  }
}
