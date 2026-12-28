import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../bluetooth_input/bt_device.dart';
import '../l10n/rc_localizations.dart';
import '../nav/device_sections.dart';
import '../nav/nav_state.dart';
import '../state/app_prefs.dart';
import '../state/bluetooth_link.dart';
import '../state/providers.dart';
import '../state/reachable.dart';
import '../theme/rc_colors.dart';
import '../voice/voice_sheet.dart';
import '../widgets/device_icon.dart';
import '../widgets/page_frame.dart';
import '../widgets/settings_group.dart';
import '../widgets/status_dot.dart';
import '../widgets/update_card.dart';
import 'add_device_screen.dart';
import 'balance_page.dart';
import 'bluetooth_input_page.dart';
import 'device/input_tabs.dart';
import 'device/remote_input_page.dart';
import 'guard_hub.dart';

/// Eşleşmiş cihazlar (tür, ağ durumu, kısayollar) ve ağda bulunan, henüz eşleşmemiş ajanlar.
class DevicesScreen extends ConsumerWidget {
  const DevicesScreen({super.key, this.qrScanner});

  /// Verilirse cihaz ekleme ekranında QR düğmesi görünür (mobil).
  final QrScanner? qrScanner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final paired = ref.watch(pairedAgentsProvider).value ?? const [];
    final discovered = ref.watch(discoveredAgentsProvider);
    final last = ref.watch(appPrefsProvider.select((p) => p.lastDeviceId));
    // Telefonda kısayollar yalnız son kullanılan (yoksa ilk) cihazda açık.
    final lead =
        paired.where((a) => a.deviceId == last).firstOrNull ??
        paired.firstOrNull;
    final btOnly = [
      for (final h in ref.watch(btComputersProvider).value ?? const <BtHost>[])
        if (!paired.any((a) => btComputerNamed(a.name, [h]) != null)) h,
    ];
    final p = pagePadding(context);

    return PageFrame(
      title: l10n.devicesTitle,
      actions: [
        const VoiceButton(),
        SquareButton(
          icon: Icons.add,
          tooltip: l10n.addDevice,
          primary: true,
          onPressed: () => openAddDevice(context, qrScanner: qrScanner),
        ),
      ],
      child: LayoutBuilder(
        builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(1);
          final columns = ((box.maxWidth - 2 * p) / (300 * scale))
              .floor()
              .clamp(1, 3);
          final wide = columns > 1;
          final width = (box.maxWidth - 2 * p - 16 * (columns - 1)) / columns;
          return ListView(
            padding: EdgeInsets.fromLTRB(p, 0, p, 24),
            children: [
              const UpdateNotice(),
              if (paired.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    l10n.devicesEmpty,
                    style: TextStyle(color: c.muted),
                  ),
                )
              else
                Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    for (final a in paired)
                      SizedBox(
                        width: width,
                        child: DeviceCard(a, shortcuts: wide || a == lead),
                      ),
                  ],
                ),
              if (paired.isNotEmpty ||
                  BalanceDevicesRow.shows(ref, paired)) ...[
                const SizedBox(height: 28),
                SettingsGroup(
                  children: [
                    if (BalanceDevicesRow.shows(ref, paired))
                      const BalanceDevicesRow(),
                    if (balanceComputers(paired).length > 1)
                      NavRow(
                        icon: Icons.child_care,
                        title: l10n.allBalanceTitle,
                        subtitle: l10n.allBalanceHint,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AllComputersPage(),
                          ),
                        ),
                      ),
                    if (paired.isNotEmpty)
                      NavRow(
                        icon: Icons.shield_outlined,
                        title: l10n.sectionNetworkGuard,
                        subtitle: l10n.guardHubHint,
                        onTap: () => openGuardHub(context),
                      ),
                  ],
                ),
              ],
              if (btOnly.isNotEmpty) ...[
                const SizedBox(height: 28),
                SettingsGroup(
                  title: l10n.btOnlySection,
                  children: [
                    for (final h in btOnly)
                      NavRow(
                        icon: Icons.computer,
                        title: h.name.isEmpty ? l10n.btUnnamed : h.name,
                        subtitle: l10n.btOnlyHint,
                        onTap: () => ref.read(bluetoothTunnelProvider) == null
                            ? openBluetoothInput(
                                context,
                                computer: h.name.isEmpty ? null : h.name,
                              )
                            : openAddDevice(context, bluetooth: h),
                      ),
                  ],
                ),
              ],
              if (discovered.isNotEmpty) ...[
                const SizedBox(height: 28),
                GroupTitle(l10n.discoveredSection),
                for (final d in discovered)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        const IconTileBox(Icons.wifi_find, active: false),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                d.name,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Text(
                                d.host,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: c.muted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        SoftButton(
                          label: l10n.pairAction,
                          semanticLabel: l10n.pairNamed(d.name),
                          onPressed: () => openAddDevice(
                            context,
                            qrScanner: qrScanner,
                            host: d.host,
                            port: d.port,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Eşleşmiş cihazın kutusu. Ağda görünmeyen cihaza da dokunulur: VPN'de mDNS çalışmaz.
class DeviceCard extends ConsumerWidget {
  const DeviceCard(this.agent, {super.key, this.shortcuts = false});
  final PairedAgent agent;

  /// Ekran ve Dosyalar düğmeleri.
  final bool shortcuts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final presence = ref.watch(presenceProvider(agent.deviceId));
    final bluetooth =
        ref.watch(btInputDeviceProvider) != null &&
        (presence == Presence.unreachable ||
            presence == Presence.bluetoothPaired);
    void open([DeviceSection s = DeviceSection.overview]) =>
        ref.read(navProvider.notifier).openDevice(agent.deviceId, section: s);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Semantics(
              button: true,
              child: InkWell(
                onTap: open,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      IconTileBox(
                        deviceIcon(agent.platform),
                        active: presence.online,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              agent.displayName,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            StatusDot(presence),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, color: c.muted),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (shortcuts)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                children: bluetooth
                    ? _bluetooth(l10n)
                    : [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => open(DeviceSection.screen),
                            icon: const Icon(
                              Icons.desktop_windows_outlined,
                              size: 18,
                            ),
                            label: Text(
                              l10n.panelScreenTab,
                              semanticsLabel: l10n.openSectionOf(
                                agent.displayName,
                                l10n.panelScreenTab,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SoftButton(
                            icon: Icons.folder_outlined,
                            label: l10n.panelFilesTab,
                            semanticLabel: l10n.openSectionOf(
                              agent.displayName,
                              l10n.panelFilesTab,
                            ),
                            onPressed: () => open(DeviceSection.files),
                          ),
                        ),
                      ],
              ),
            ),
        ],
      ),
    );
  }

  /// Wi-Fi'den ulaşılamıyorken Bluetooth'tan çalışan iki kısayol.
  List<Widget> _bluetooth(RcLocalizations l10n) => [
    for (final (label, tab) in [
      (l10n.sectionInput, InputTab.mouse),
      (l10n.sectionGamepad, InputTab.pad),
    ]) ...[
      if (tab == InputTab.pad) const SizedBox(width: 10),
      Expanded(
        child: UseBluetoothButton(
          deviceId: agent.deviceId,
          label: label,
          tab: tab,
        ),
      ),
    ],
  ];
}
