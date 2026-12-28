import 'dart:async';

import 'package:digital_balance_ui/digital_balance_ui.dart'
    show showBalanceSheet;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../nav/device_sections.dart';
import '../nav/nav_state.dart';
import '../screens/balance_page.dart';
import '../screens/guard_hub.dart';
import '../screens/network_guard.dart';
import '../state/balance.dart';
import '../state/guard_installer.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../theme/rc_colors.dart';
import 'device_icon.dart';
import 'status_dot.dart';

/// Kuralların hangi cihaza gittiği: Dijital denge ve Güvenlik ağı sayfalarının üstünde durur,
/// dokununca cihaz seçtirir. [deviceId] null: bu cihaz.
class ManagedDeviceBar extends ConsumerWidget {
  const ManagedDeviceBar({
    super.key,
    required this.deviceId,
    this.section = DeviceSection.balance,
    this.person,
    this.detail,
  });
  final String? deviceId;

  /// Seçilen cihazda açılacak bölüm: Dijital denge ya da Güvenlik ağı.
  final DeviceSection section;

  /// Bağlıyken durumun yanında yazar; yoksa "Değişiklikler hemen uygulanır".
  final String? detail;

  /// Telefonda cihazın yanındaki kişi seçimi.
  final ({String name, VoidCallback onTap})? person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final agent = deviceId == null
        ? null
        : ref.watch(pairedAgentProvider(deviceId!));
    final presence = deviceId == null
        ? null
        : ref.watch(presenceProvider(deviceId!));
    final connected =
        presence == Presence.connected ||
        presence == Presence.bluetoothConnected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: c.surface,
            border: Border.all(color: c.accent, width: 2),
            borderRadius: BorderRadius.circular(kButtonRadius + 6),
          ),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: _Pick(
                  icon: deviceId == null ? _here : deviceIcon(agent?.platform),
                  label: l10n.managedDevice,
                  value: deviceId == null
                      ? l10n.thisDeviceTitle
                      : agent?.displayName ?? '',
                  onTap: () => _choose(context, ref),
                ),
              ),
              if (person case final p?) ...[
                Container(width: 1, height: 40, color: c.line),
                Expanded(
                  flex: 2,
                  child: _Pick(
                    label: l10n.managedPerson,
                    value: p.name,
                    onTap: p.onTap,
                  ),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
          child: presence == null
              ? Text(
                  l10n.managedHere,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.muted),
                )
              : StatusDot(
                  presence,
                  detail: connected
                      ? detail ??
                            (section == DeviceSection.balance
                                ? l10n.managedNow
                                : null)
                      : null,
                ),
        ),
      ],
    );
  }

  static bool get _phone => defaultTargetPlatform == TargetPlatform.android;
  static IconData get _here => _phone ? Icons.smartphone : Icons.computer;

  Future<void> _choose(BuildContext context, WidgetRef ref) async {
    final l10n = RcLocalizations.of(context);
    final navigator = Navigator.of(context);
    final nav = ref.read(navProvider.notifier);
    final guard = section == DeviceSection.networkGuard;
    final own = ownAgents(ref.read(pairedAgentsProvider).value ?? const []);
    // Bu bilgisayarda sayaç yoksa (eski servis) satırı da yoktur.
    final here =
        deviceId == null ||
        ref.read(balanceInstallerProvider) != null ||
        ref.read(balanceProvider(null)).value != null;
    final id = await showBalanceSheet<String>(
      context,
      title: l10n.managedChoose,
      subtitle: l10n.managedChooseHint,
      children: [
        if (guard) ...[
          _GuardHere(selected: deviceId == null),
          for (final a in own)
            _GuardDevice(a, selected: a.deviceId == deviceId),
        ] else if (_phone)
          _Choice(
            icon: _here,
            title: l10n.managedThisPhone,
            subtitle: Text(l10n.managedPhoneNo),
          )
        else if (here)
          _Choice(
            icon: _here,
            title: l10n.thisDeviceTitle,
            subtitle: Text(l10n.managedHere),
            selected: deviceId == null,
            onTap: () => navigator.pop(''),
          ),
        if (!guard)
          for (final a in balanceComputers(own))
            _Device(a, selected: a.deviceId == deviceId),
      ],
    );
    if (id == null || id == (deviceId ?? '') || !navigator.mounted) return;
    navigator.popUntil((r) => r.isFirst);
    if (id.isEmpty) {
      unawaited(
        guard
            ? openLocalNetworkGuard(navigator.context)
            : openLocalBalance(navigator.context),
      );
    } else {
      nav.openDevice(id, section: section);
    }
  }
}

class _Pick extends StatelessWidget {
  const _Pick({
    this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });
  final IconData? icon;
  final String label, value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(kButtonRadius),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: kTouchTarget),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                children: [
                  if (icon case final i?) ...[
                    Icon(i, color: c.accent),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: text.bodySmall?.copyWith(color: c.muted),
                        ),
                        Text(
                          value,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleSmall,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.expand_more),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Device extends ConsumerWidget {
  const _Device(this.agent, {required this.selected});
  final PairedAgent agent;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Choice(
    icon: deviceIcon(agent.platform),
    title: agent.displayName,
    subtitle: StatusDot(ref.watch(presenceProvider(agent.deviceId))),
    selected: selected,
    onTap: () => Navigator.of(context).pop(agent.deviceId),
  );
}

/// Güvenlik ağında bu cihaz; motor burada ne kurulu ne kurulabilirse satırı yoktur.
class _GuardHere extends ConsumerWidget {
  const _GuardHere({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final setup = ref.watch(guardSetupProvider).value;
    final local = ref.watch(localGuardProvider).value ?? false;
    if (!selected && !local && setup == null) return const SizedBox.shrink();
    return _Choice(
      icon: ManagedDeviceBar._here,
      title: l10n.thisDeviceTitle,
      subtitle: Text(
        selected ? l10n.managedHere : localGuardTitle(l10n, local, setup),
      ),
      selected: selected,
      onTap: () => Navigator.of(context).pop(''),
    );
  }
}

/// Güvenlik ağında eşli cihaz; motor kurulu değilse seçilemez.
class _GuardDevice extends ConsumerWidget {
  const _GuardDevice(this.agent, {required this.selected});
  final PairedAgent agent;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = agent.deviceId;
    final glance = ref.watch(guardGlanceProvider(id));
    final value = glance.hasError ? null : glance.value;
    return _Choice(
      icon: deviceIcon(agent.platform),
      title: agent.displayName,
      subtitle: value == null
          ? StatusDot(ref.watch(presenceProvider(id)))
          : Text(guardGlanceText(RcLocalizations.of(context), value)),
      selected: selected,
      // Ulaşılamayan cihaz da seçilir: bekleyen değişiklikleri orada görünür.
      onTap: value == GuardGlance.absent
          ? null
          : () => Navigator.of(context).pop(id),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.selected = false,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final Widget subtitle;
  final bool selected;

  /// null: seçilemez, [subtitle] nedenini yazar.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    return ListTile(
      enabled: onTap != null,
      selected: selected,
      selectedTileColor: c.selected,
      selectedColor: c.ink,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kButtonRadius),
      ),
      leading: Icon(icon),
      title: Text(title),
      subtitle: subtitle,
      trailing: selected ? const Icon(Icons.check) : null,
      onTap: onTap,
    );
  }
}
