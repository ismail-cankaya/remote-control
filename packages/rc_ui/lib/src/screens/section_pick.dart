import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../nav/device_sections.dart';
import '../nav/nav_state.dart';
import '../shell/phone_menu.dart' show DeviceLine;
import '../state/balance.dart';
import '../state/providers.dart';
import '../theme/rc_colors.dart';
import '../widgets/page_frame.dart';
import '../widgets/settings_group.dart';
import 'add_device_screen.dart';
import 'balance_page.dart';
import 'files_switch.dart';

/// [section]'ı açabilecek eşli cihazlar. Misafir erişimi yalnız izlemedir.
List<PairedAgent> devicesFor(DeviceSection section, List<PairedAgent> paired) {
  final own = ownAgents(paired);
  return section == DeviceSection.balance ? balanceComputers(own) : own;
}

/// Sekmeyi açar. Cihaz seçili değilse ve açabilecek tek cihaz varsa sormadan onu seçer.
void openTab(WidgetRef ref, RcTab tab) {
  final nav = ref.read(navProvider.notifier);
  final section = switch (tab) {
    RcTab.files => DeviceSection.files,
    RcTab.balance => DeviceSection.balance,
    _ => null,
  };
  if (section != null && ref.read(navProvider).deviceId == null) {
    final here =
        section == DeviceSection.balance &&
        ref.read(balanceInstallerProvider) != null;
    final fit = devicesFor(
      section,
      ref.read(pairedAgentsProvider).value ?? const [],
    );
    if (fit.length == 1 && !here) {
      nav.openDevice(fit.single.deviceId, section: section);
      return;
    }
  }
  nav.openTab(tab);
}

/// Dosyalar ya da Denge sekmesi, cihaz seçili değilken.
class SectionPickPage extends ConsumerWidget {
  const SectionPickPage({super.key, required this.section, this.qrScanner});
  final DeviceSection section;
  final QrScanner? qrScanner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    final files = section == DeviceSection.files;
    final paired = ref.watch(pairedAgentsProvider).value ?? const [];
    final here = !files && ref.watch(balanceInstallerProvider) != null;
    final fit = devicesFor(section, paired);
    final empty = fit.isEmpty && !here;
    final list = ListView(
      padding: EdgeInsets.fromLTRB(p, 8, p, 24),
      children: [
        Text(
          paired.isEmpty && !here
              ? l10n.devicesEmpty
              : empty
              ? (files ? l10n.filesUnsupported : l10n.balancePhone)
              : files
              ? l10n.filesPickDevice
              : l10n.managedChoose,
          style: TextStyle(color: RcColors.of(context).muted),
        ),
        const SizedBox(height: 12),
        if (here) const SettingsGroup(children: [LocalBalanceRow()]),
        SectionDevices(section: section),
        if (!files && fit.length > 1) ...[
          const SizedBox(height: 16),
          const SettingsGroup(children: [AllComputersRow()]),
        ],
        if (paired.isEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.icon(
              onPressed: () => openAddDevice(context, qrScanner: qrScanner),
              icon: const Icon(Icons.add),
              label: Text(l10n.addDevice),
            ),
          ),
      ],
    );
    return PageFrame(
      title: files ? l10n.panelFilesTab : l10n.sectionBalance,
      child: files ? FilesSwitch(transfers: false, child: list) : list,
    );
  }
}

/// [section]'ı açabilecek cihazların satırları; [except] seçili olandır.
class SectionDevices extends ConsumerWidget {
  const SectionDevices({super.key, required this.section, this.except});
  final DeviceSection section;
  final String? except;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final a in devicesFor(
        section,
        ref.watch(pairedAgentsProvider).value ?? const [],
      ))
        if (a.deviceId != except)
          DeviceLine(
            name: a.displayName,
            platform: a.platform,
            presence: ref.watch(presenceProvider(a.deviceId)),
            onTap: () => ref
                .read(navProvider.notifier)
                .openDevice(a.deviceId, section: section),
          ),
    ],
  );
}

/// Seçili cihaz [section]'ı hiç desteklemiyor: nedeni ve açabilecek öbür cihazlar.
class SectionUnsupported extends ConsumerWidget {
  const SectionUnsupported({
    super.key,
    required this.section,
    required this.agent,
  });
  final DeviceSection section;
  final PairedAgent agent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    final others = devicesFor(
      section,
      ref.watch(pairedAgentsProvider).value ?? const [],
    ).any((a) => a.deviceId != agent.deviceId);
    return ListView(
      padding: EdgeInsets.fromLTRB(p, 16, p, 24),
      children: [
        Text(
          section == DeviceSection.files
              ? l10n.filesUnsupported
              : agent.platform == 'android'
              ? l10n.balancePhone
              : l10n.balanceOld,
        ),
        if (others) ...[
          const SizedBox(height: 24),
          GroupTitle(l10n.otherDevices),
          SectionDevices(section: section, except: agent.deviceId),
        ],
      ],
    );
  }
}
