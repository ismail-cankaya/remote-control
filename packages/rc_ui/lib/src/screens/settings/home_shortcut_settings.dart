import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/home_shortcuts.dart';
import '../../state/providers.dart';
import '../../widgets/settings_group.dart';

/// Ana ekran kısayolları bu bilgisayarı mı yönetsin; yalnız telefonda ve Windows bilgisayarda.
class HomeShortcutSettings extends ConsumerWidget {
  const HomeShortcutSettings(this.agent, {super.key});
  final PairedAgent agent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shortcuts = ref.watch(homeShortcutsProvider);
    if (shortcuts == null || agent.platform == 'android') {
      return const SizedBox.shrink();
    }
    final l10n = RcLocalizations.of(context);
    final target = ref.watch(homeShortcutTargetProvider);
    return SettingsGroup(
      title: l10n.homeShortcutsTitle,
      children: [
        SwitchRow(
          title: l10n.homeShortcutsUse,
          subtitle: l10n.homeShortcutsSubtitle,
          value: target.value == agent.deviceId,
          onChanged: !target.hasValue
              ? null
              : (on) => saveSetting(context, () async {
                  final me = await ref.read(clientIdentityProvider)();
                  await shortcuts.choose(on ? agent : null, me);
                  if (context.mounted) {
                    ref.invalidate(homeShortcutTargetProvider);
                  }
                }),
        ),
      ],
    );
  }
}
