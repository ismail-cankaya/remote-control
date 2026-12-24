import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../screen/input/touch_to_pc.dart';
import '../../screen/screen_top_bar.dart';
import '../../state/app_prefs.dart';
import '../../state/providers.dart';
import '../../widgets/settings_group.dart';
import 'look_settings.dart';

/// Ayarlar → Ekran ve kontrol: açılış kalitesi, tam ekran, yayın bilgisi; telefonda dokunma
/// şekli, PC'de klavyeyi bırakma tuşu (sabit).
class ScreenSettings extends ConsumerWidget {
  const ScreenSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final p = ref.watch(appPrefsProvider);
    final phone = ref.watch(clientDescriptionProvider).platform == 'android';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          title: l10n.screenOpening,
          children: [
            ChoiceRow<ScreenQuality>(
              title: l10n.defaultQuality,
              options: {
                for (final q in ScreenQuality.values) q: qualityLabel(l10n, q),
              },
              value: p.quality,
              onChanged: (v) =>
                  savePref(context, ref, (p) => p.copyWith(quality: v)),
            ),
            SwitchRow(
              title: l10n.startFullscreenTitle,
              value: p.startFullscreen,
              onChanged: (v) =>
                  savePref(context, ref, (p) => p.copyWith(startFullscreen: v)),
            ),
            SwitchRow(
              title: l10n.lastFrameTitle,
              subtitle: l10n.lastFrameHint,
              value: p.screenLastFrame,
              onChanged: (v) =>
                  savePref(context, ref, (p) => p.copyWith(screenLastFrame: v)),
            ),
            SwitchRow(
              title: l10n.showStatsTitle,
              subtitle: l10n.showStatsSubtitle,
              value: p.showStats,
              onChanged: (v) =>
                  savePref(context, ref, (p) => p.copyWith(showStats: v)),
            ),
          ],
        ),
        SettingsGroup(
          title: l10n.controlSection,
          children: [
            if (phone) ...[
              ChoiceRow<TouchMode>(
                title: l10n.touchModeTitle,
                subtitle: l10n.touchModeSubtitle,
                options: {
                  TouchMode.direct: l10n.touchModeDirect,
                  TouchMode.touchpad: l10n.touchModeTouchpad,
                },
                value: p.touchMode,
                onChanged: (v) =>
                    savePref(context, ref, (p) => p.copyWith(touchMode: v)),
              ),
              SwitchRow(
                title: l10n.showKeysTitle,
                subtitle: l10n.showKeysSubtitle,
                value: p.showKeysBar,
                onChanged: (v) =>
                    savePref(context, ref, (p) => p.copyWith(showKeysBar: v)),
              ),
            ] else
              ValueRow(
                title: l10n.releaseKeyTitle,
                subtitle: l10n.releaseKeySubtitle,
                value: l10n.releaseKeyValue,
              ),
          ],
        ),
      ],
    );
  }
}
