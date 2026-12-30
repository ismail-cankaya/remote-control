import 'locked_dialog.dart';

import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../screens/error_text.dart';
import '../theme.dart';
import '../theme/rc_colors.dart';

/// Ayarı kaydeder; kaydedilemezse nedeni bildirimle gösterir (eski değere dönmek [save]'in
/// işidir). Kaydedildiyse true.
Future<bool> saveSetting(
  BuildContext context,
  Future<void> Function() save,
) async {
  final l10n = RcLocalizations.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await withPhoneLock(context, save);
    return true;
  } catch (e) {
    messenger?.showSnackBar(
      SnackBar(
        content: Text(l10n.settingSaveFailed(describeActionError(l10n, e))),
      ),
    );
    return false;
  }
}

/// Sayfa içi küçük bölüm başlığı.
class GroupTitle extends StatelessWidget {
  const GroupTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(color: RcColors.of(context).muted),
      ),
    ),
  );
}

/// Ayar satırlarının kutusu; satırlar ince çizgiyle ayrılır.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, this.title, required this.children});
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title case final t?) GroupTitle(t),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, w) in children.indexed) ...[
                if (i > 0) const Divider(),
                w,
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// Satır düzeni: solda ad ve açıklama, sağda [end]. Dar yerde ya da büyük yazıda [end] alta geçer.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.end,
    this.stackEnd = false,
    this.enabled = true,
  });
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? end;

  /// true: [end] her zaman alt satırda ve tam genişlikte.
  final bool stackEnd;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final text = Theme.of(context).textTheme;
    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: text.titleSmall?.copyWith(color: enabled ? c.ink : c.muted),
        ),
        if (subtitle case final s?)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(s, style: text.bodySmall?.copyWith(color: c.muted)),
          ),
      ],
    );
    final head = Row(
      children: [
        if (leading case final w?) ...[w, const SizedBox(width: 14)],
        Expanded(child: label),
        if (end case final w? when !stackEnd) ...[
          const SizedBox(width: 12),
          Flexible(flex: 0, child: w),
        ],
      ],
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: end != null && stackEnd
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [head, const SizedBox(height: 10), end!],
              )
            : head,
      ),
    );
  }
}

/// Yalnız gösterilen değer.
class ValueRow extends StatelessWidget {
  const ValueRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    this.trailing,
  });
  final String title;
  final String? subtitle;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: SettingRow(
      title: title,
      subtitle: subtitle,
      end: Row(
        mainAxisSize: MainAxisSize.min,
        children: [_ValueText(value), ?trailing],
      ),
    ),
  );
}

class _ValueText extends StatelessWidget {
  const _ValueText(this.value);
  final String value;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxWidth: MediaQuery.sizeOf(context).width * 0.42,
    ),
    child: Text(
      value,
      textAlign: TextAlign.end,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: RcColors.of(context).muted),
    ),
  );
}

/// Dokununca bir yere giden ya da pencere açan satır.
class NavRow extends StatelessWidget {
  const NavRow({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    this.value,
    required this.onTap,
    this.selected = false,
  });
  final IconData? icon;
  final String title;
  final String? subtitle;
  final String? value;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: SettingRow(
            leading: icon == null ? null : IconTileBox(icon!),
            title: title,
            subtitle: subtitle,
            enabled: onTap != null,
            end: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (value case final v?) ...[
                  _ValueText(v),
                  const SizedBox(width: 8),
                ],
                Icon(Icons.chevron_right, color: c.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Aç/kapa satırı; [onChanged] null ise pasif.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: InkWell(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: SettingRow(
        title: title,
        subtitle: subtitle,
        enabled: onChanged != null,
        end: ExcludeFocus(
          child: Switch(value: value, onChanged: onChanged),
        ),
      ),
    ),
  );
}

/// Birkaç seçenekten biri; seçenekler yan yana düğmelerdir.
class ChoiceRow<T> extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.options,
    required this.value,
    required this.onChanged,
  });
  final String title;
  final String? subtitle;
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide =
          box.maxWidth >= 560 &&
          MediaQuery.textScalerOf(context).scale(1) < 1.4;
      final buttons = RcChoice<T>(
        options: options,
        value: value,
        onChanged: onChanged,
      );
      return SettingRow(
        title: title,
        subtitle: subtitle,
        stackEnd: !wide,
        end: wide ? SizedBox(width: 330, child: buttons) : buttons,
      );
    },
  );
}

/// Yan yana seçenek düğmeleri; büyük yazıda alt alta liste.
class RcChoice<T> extends StatelessWidget {
  const RcChoice({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.textScalerOf(context).scale(1) >= 1.4) {
      return RadioGroup<T>(
        groupValue: value,
        onChanged: (v) {
          if (v is T) onChanged(v);
        },
        child: Column(
          children: [
            for (final e in options.entries)
              RadioListTile<T>(
                value: e.key,
                contentPadding: EdgeInsets.zero,
                title: Text(e.value),
              ),
          ],
        ),
      );
    }
    return SegmentedButton<T>(
      showSelectedIcon: false,
      expandedInsets: EdgeInsets.zero,
      segments: [
        for (final e in options.entries)
          ButtonSegment(
            value: e.key,
            label: Text(e.value, textAlign: TextAlign.center),
          ),
      ],
      selected: {value},
      onSelectionChanged: (s) => onChanged(s.first),
    );
  }
}

/// Sağında düğmesi olan satır. [disabledReason] verilirse düğme pasif ve neden yazılır.
class ActionRow extends StatelessWidget {
  const ActionRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.label,
    required this.onPressed,
    this.danger = false,
    this.disabledReason,
  });
  final String title;
  final String? subtitle;
  final String label;
  final VoidCallback? onPressed;
  final bool danger;
  final String? disabledReason;

  @override
  Widget build(BuildContext context) => SettingRow(
    title: title,
    subtitle: disabledReason ?? subtitle,
    enabled: disabledReason == null,
    end: SoftButton(
      label: label,
      danger: danger,
      onPressed: disabledReason == null ? onPressed : null,
    ),
  );
}

/// İkincil düğme: seçili renginde, tehlikeli eylemde hata renginde zemin.
class SoftButton extends StatelessWidget {
  const SoftButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.danger = false,
    this.semanticLabel,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool danger;

  /// Ekran okuyucu için daha açık ad (ör. "Salon PC: İptal et").
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final style = FilledButton.styleFrom(
      backgroundColor: danger ? c.dangerSurface : c.selected,
      foregroundColor: danger ? c.danger : c.onSelected,
      padding: const EdgeInsets.symmetric(horizontal: 14),
    );
    final text = Text(label, semanticsLabel: semanticLabel);
    return icon == null
        ? FilledButton(style: style, onPressed: onPressed, child: text)
        : FilledButton.icon(
            style: style,
            onPressed: onPressed,
            icon: Icon(icon, size: 18),
            label: text,
          );
  }
}

/// Satır başındaki kare zeminli simge.
class IconTileBox extends StatelessWidget {
  const IconTileBox(this.icon, {super.key, this.size = 40, this.active = true});
  final IconData icon;
  final double size;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: active ? c.selected : c.raised,
        borderRadius: BorderRadius.circular(kButtonRadius),
      ),
      child: Icon(
        icon,
        size: size * 0.5,
        color: active ? c.onSelected : c.muted,
      ),
    );
  }
}
