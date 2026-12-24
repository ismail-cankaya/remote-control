import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/app_prefs.dart';
import '../../theme.dart';
import '../../theme/rc_colors.dart';
import '../../theme/rc_palettes.dart';
import '../../widgets/settings_group.dart';

String themeModeLabel(RcLocalizations l, ThemeMode m) => switch (m) {
  ThemeMode.system => l.lookSystem,
  ThemeMode.light => l.lookLight,
  ThemeMode.dark => l.lookDark,
};

String themeLabel(RcLocalizations l, RcThemeId id) => switch (id) {
  RcThemeId.classic => l.themeClassic,
  RcThemeId.graphite => l.themeGraphite,
  RcThemeId.night => l.themeNight,
  RcThemeId.forest => l.themeForest,
  RcThemeId.amber => l.themeAmber,
};

/// Tercihi değiştirir; kaydedilemezse eski değere döner ve nedeni gösterir.
Future<bool> savePref(
  BuildContext context,
  WidgetRef ref,
  AppPrefs Function(AppPrefs) f,
) => saveSetting(context, () => ref.read(appPrefsProvider.notifier).change(f));

/// Ayarlar → Görünüm: mod, tema ve dil.
class LookSettings extends ConsumerWidget {
  const LookSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final (mode, theme, language) = ref.watch(
      appPrefsProvider.select((p) => (p.mode, p.theme, p.language)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupTitle(l10n.lookMode),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: RcChoice<ThemeMode>(
              options: {
                for (final m in ThemeMode.values) m: themeModeLabel(l10n, m),
              },
              value: mode,
              onChanged: (m) =>
                  savePref(context, ref, (p) => p.copyWith(mode: m)),
            ),
          ),
        ),
        const SizedBox(height: 20),
        GroupTitle(l10n.lookTheme),
        LayoutBuilder(
          builder: (context, box) {
            final n = (box.maxWidth / 170).floor().clamp(2, 5);
            final w = (box.maxWidth - (n - 1) * 12) / n;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final id in RcThemeId.values)
                  SizedBox(
                    width: w,
                    child: _ThemeCard(
                      id: id,
                      label: themeLabel(l10n, id),
                      selected: id == theme,
                      onTap: () =>
                          savePref(context, ref, (p) => p.copyWith(theme: id)),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        GroupTitle(l10n.lookLanguage),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: RcChoice<AppLanguage>(
              options: {for (final v in AppLanguage.values) v: v.label},
              value: language,
              onChanged: (v) =>
                  savePref(context, ref, (p) => p.copyWith(language: v)),
            ),
          ),
        ),
      ],
    );
  }
}

/// Temanın küçük önizlemesi; seçili olan çerçeve ve onay simgesiyle belli olur.
class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.id,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final RcThemeId id;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final now = RcColors.of(context);
    final p = rcPalette(id, Theme.of(context).brightness);
    Widget bar(Color color, {Color? edge}) => Expanded(
      child: Container(
        height: 18,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(5),
          border: edge == null ? null : Border.all(color: edge),
        ),
      ),
    );
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        inMutuallyExclusiveGroup: true,
        child: Material(
          color: now.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kBoxRadius),
            side: BorderSide(
              color: selected ? now.accent : now.line,
              width: selected ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: p.ground,
                      borderRadius: BorderRadius.circular(kButtonRadius),
                      border: Border.all(color: p.line),
                    ),
                    child: Column(
                      children: [
                        Container(
                          height: 28,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: p.hero,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          alignment: Alignment.centerRight,
                          child: Container(width: 18, color: p.accent),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            bar(p.surface, edge: p.line),
                            const SizedBox(width: 6),
                            bar(p.selected),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: selected ? now.onSelected : now.ink,
                              ),
                        ),
                      ),
                      if (selected)
                        Icon(Icons.check_circle, size: 18, color: now.accent),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
