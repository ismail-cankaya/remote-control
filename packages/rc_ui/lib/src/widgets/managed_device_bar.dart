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
import '../state/balance.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../theme/rc_colors.dart';
import 'device_icon.dart';
import 'status_dot.dart';

/// Kuralların hangi cihaza gittiği: Dijital denge sayfalarının üstünde durur, dokununca cihaz
/// seçtirir. [deviceId] null: bu cihaz.
class ManagedDeviceBar extends ConsumerWidget {
  const ManagedDeviceBar({super.key, required this.deviceId, this.person});
  final String? deviceId;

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
              : StatusDot(presence, detail: connected ? l10n.managedNow : null),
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
        if (_phone)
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
        for (final a in balanceComputers(
          ownAgents(ref.read(pairedAgentsProvider).value ?? const []),
        ))
          _Device(a, selected: a.deviceId == deviceId),
      ],
    );
    if (id == null || id == (deviceId ?? '')) return;
    navigator.popUntil((r) => r.isFirst);
    if (id.isEmpty) {
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const LocalBalancePage()),
        ),
      );
    } else {
      nav.openDevice(id, section: DeviceSection.balance);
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
