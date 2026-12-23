import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../nav/nav_state.dart';
import '../../screen/screen_top_bar.dart';
import '../../state/app_prefs.dart';
import '../../state/files_providers.dart';
import '../../state/providers.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/device_icon.dart';
import '../../widgets/settings_group.dart';
import '../client_name_dialog.dart';
import '../panel/panel_common.dart';
import 'address_dialog.dart';
import 'home_shortcut_settings.dart';
import 'look_settings.dart';
import 'pc_alert_settings.dart';

/// Ayarlar → Cihazlar. Dar yerleşimde önce cihaz seçilir; geniş yerleşimde cihazlar üstte
/// düğme olarak durur ve biri hep açıktır.
class DevicesSettings extends ConsumerWidget {
  const DevicesSettings({super.key, required this.wide});
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final agents = ref.watch(pairedAgentsProvider).value ?? const [];
    final id = ref.watch(navProvider.select((n) => n.settingsDeviceId));
    final now = agents.where((a) => a.deviceId == id).firstOrNull;
    void open(String id) => ref
        .read(navProvider.notifier)
        .openSettings(SettingsSection.devices, deviceId: id);
    if (agents.isEmpty) {
      return Text(
        l10n.devicesEmpty,
        style: TextStyle(color: RcColors.of(context).muted),
      );
    }
    if (!wide) {
      if (now != null) return DeviceSettings(now);
      return SettingsGroup(
        children: [
          for (final a in agents)
            NavRow(
              icon: deviceIcon(a.platform),
              title: a.displayName,
              subtitle: a.host,
              onTap: () => open(a.deviceId),
            ),
        ],
      );
    }
    final shown = now ?? agents.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final a in agents)
              ChoiceChip(
                avatar: Icon(deviceIcon(a.platform), size: 18),
                label: Text(a.displayName),
                showCheckmark: false,
                selected: a.deviceId == shown.deviceId,
                onSelected: (_) => open(a.deviceId),
              ),
          ],
        ),
        const SizedBox(height: 20),
        DeviceSettings(shown, key: ValueKey(shown.deviceId)),
      ],
    );
  }
}

/// Tek cihazın adresleri, görünen adı, kalitesi, gizli dosya ayarı ve kaldırılması.
class DeviceSettings extends ConsumerWidget {
  const DeviceSettings(this.agent, {super.key});
  final PairedAgent agent;

  static bool _isVpn(String host) {
    // Tailscale'in kullandığı 100.64.0.0/10 aralığı.
    final p = host.split('.').map(int.tryParse).toList();
    return p.length == 4 && p[0] == 100 && (p[1] ?? 0) >= 64 && p[1]! < 128;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final id = agent.deviceId;
    final agents = ref.read(pairedAgentsProvider.notifier);
    final quality = ref.watch(
      appPrefsProvider.select((p) => p.deviceQuality[id]),
    );
    final hidden = ref.watch(showHiddenProvider(id)).value ?? false;
    const limit = PairedAgent.maxAltAddresses + 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          title: l10n.settingsConnection,
          children: [
            for (final (i, a) in agent.addresses.indexed)
              ValueRow(
                title: i == 0 ? l10n.addressTitle : l10n.addressOther,
                subtitle: i == 0
                    ? l10n.addressLastGood
                    : _isVpn(a.host)
                    ? l10n.addressVpn
                    : null,
                value: '${a.host}:${a.port}',
                trailing: i == 0
                    ? null
                    : IconButton(
                        tooltip: l10n.addressRemove('${a.host}:${a.port}'),
                        icon: const Icon(Icons.close),
                        onPressed: () => saveSetting(
                          context,
                          () => agents.removeAddress(id, a),
                        ),
                      ),
              ),
            ActionRow(
              title: l10n.addressNew,
              subtitle: l10n.addressNewSubtitle,
              label: l10n.addressAdd,
              disabledReason: agent.addresses.length >= limit
                  ? l10n.addressLimit(limit)
                  : null,
              onPressed: () async {
                final a = await showAddressDialog(context);
                if (a == null || !context.mounted) return;
                await saveSetting(context, () => agents.addAddress(id, a));
              },
            ),
          ],
        ),
        SettingsGroup(
          title: l10n.forThisDevice,
          children: [
            NavRow(
              title: l10n.displayNameTitle,
              value: agent.displayName,
              onTap: () async {
                final name = await showNameDialog(
                  context,
                  title: l10n.displayNameTitle,
                  hint: l10n.displayNameHint,
                  initial: agent.displayName,
                  allowEmpty: true,
                );
                if (name == null ||
                    name.trim() == agent.displayName ||
                    !context.mounted) {
                  return;
                }
                await saveSetting(context, () => agents.rename(id, name));
              },
            ),
            NavRow(
              title: l10n.deviceQualityTitle,
              value: quality == null
                  ? l10n.deviceQualityDefault
                  : qualityLabel(l10n, quality),
              onTap: () => _pickQuality(context, ref, quality),
            ),
            SwitchRow(
              title: l10n.hiddenFilesTitle,
              subtitle: l10n.hiddenFilesSubtitle,
              value: hidden,
              onChanged: (v) => saveSetting(
                context,
                () => ref.read(showHiddenProvider(id).notifier).set(v),
              ),
            ),
          ],
        ),
        PcAlertSettings(agent),
        HomeShortcutSettings(agent),
        SettingsGroup(
          children: [
            ActionRow(
              title: l10n.removeDevice,
              subtitle: l10n.removeDeviceSubtitle,
              label: l10n.removeAction,
              danger: true,
              onPressed: () => confirmRemoveDevice(context, ref, agent),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _pickQuality(
    BuildContext context,
    WidgetRef ref,
    ScreenQuality? now,
  ) async {
    final l10n = RcLocalizations.of(context);
    // Kayıt: seçim (null = varsayılan); pencere kapatılırsa kayıt da null.
    final picked = await showDialog<(ScreenQuality?,)>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(l10n.deviceQualityTitle),
        children: [
          RadioGroup<ScreenQuality?>(
            groupValue: now,
            onChanged: (v) => Navigator.pop(ctx, (v,)),
            child: Column(
              children: [
                for (final q in [null, ...ScreenQuality.values])
                  RadioListTile<ScreenQuality?>(
                    value: q,
                    title: Text(
                      q == null
                          ? l10n.deviceQualityDefault
                          : qualityLabel(l10n, q),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (picked == null || !context.mounted) return;
    await savePref(
      context,
      ref,
      (p) => p.copyWith(
        deviceQuality: {...p.deviceQuality, agent.deviceId: ?picked.$1}
          ..removeWhere((k, _) => k == agent.deviceId && picked.$1 == null),
      ),
    );
  }
}

/// Onay ister ve cihazı kaldırır; gezinme durumu kendiliğinden Cihazlar'a döner.
Future<void> confirmRemoveDevice(
  BuildContext context,
  WidgetRef ref,
  PairedAgent agent,
) async {
  final l10n = RcLocalizations.of(context);
  final agents = ref.read(pairedAgentsProvider.notifier);
  final prefs = ref.read(appPrefsProvider.notifier);
  final ok = await confirmDialog(
    context,
    title: l10n.removeDevice,
    body: l10n.removeDeviceConfirm(agent.displayName),
    confirmLabel: l10n.removeAction,
  );
  if (!ok || !context.mounted) return;
  if (await saveSetting(context, () => agents.remove(agent.deviceId))) {
    prefs.changeQuietly(
      (p) => p.copyWith(
        deviceQuality: {...p.deviceQuality}..remove(agent.deviceId),
        pinnedApps: {...p.pinnedApps}..remove(agent.deviceId),
        mirrorDevices: {...p.mirrorDevices}..remove(agent.deviceId),
        callDevices: {...p.callDevices}..remove(agent.deviceId),
        callsOff: {...p.callsOff}..remove(agent.deviceId),
      ),
    );
  }
}
