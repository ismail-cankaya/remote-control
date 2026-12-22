import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/app_prefs.dart';
import '../../state/network_info.dart';
import '../../state/providers.dart';
import '../../widgets/settings_group.dart';
import 'look_settings.dart';

/// Ayarlar → Bağlantı: yeniden bağlanma, ağda arama, mobil veri (telefon), bu cihazın adresi.
class ConnectionSettings extends ConsumerWidget {
  const ConnectionSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final p = ref.watch(appPrefsProvider);
    final phone = ref.watch(clientDescriptionProvider).platform == 'android';
    final addresses = ref.watch(localAddressesProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          title: l10n.settingsConnection,
          children: [
            SwitchRow(
              title: l10n.autoReconnectTitle,
              subtitle: l10n.autoReconnectSubtitle,
              value: p.autoReconnect,
              onChanged: (v) =>
                  savePref(context, ref, (p) => p.copyWith(autoReconnect: v)),
            ),
            SwitchRow(
              title: l10n.discoveryTitle,
              subtitle: l10n.discoverySubtitle,
              value: p.discovery,
              onChanged: (v) =>
                  savePref(context, ref, (p) => p.copyWith(discovery: v)),
            ),
            if (phone)
              SwitchRow(
                title: l10n.askMobileTitle,
                subtitle: l10n.askMobileSubtitle,
                value: p.askOnMobileData,
                onChanged: (v) => savePref(
                  context,
                  ref,
                  (p) => p.copyWith(askOnMobileData: v),
                ),
              ),
          ],
        ),
        SettingsGroup(
          title: phone ? l10n.thisPhoneSection : l10n.thisPcSection,
          children: [
            ValueRow(
              title: l10n.addressTitle,
              subtitle: l10n.addressSubtitle,
              value: switch (addresses) {
                AsyncValue(:final value?) when value.isNotEmpty => value.join(
                  '\n',
                ),
                AsyncLoading() => '…',
                _ => l10n.noNetwork,
              },
            ),
            if (ref.watch(localPortProvider).value case final port?)
              ValueRow(title: l10n.portTitle, value: '$port'),
          ],
        ),
      ],
    );
  }
}
