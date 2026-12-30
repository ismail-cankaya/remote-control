import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/device_lock.dart';
import '../../state/pc_alerts.dart';
import '../../widgets/settings_group.dart';

/// Bilgisayarın hangi olayları telefona bildireceği; yalnız telefonda.
class PcAlertSettings extends ConsumerWidget {
  const PcAlertSettings(this.agent, {super.key});
  final PairedAgent agent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref.watch(pcAlertsProvider);
    if (alerts == null) return const SizedBox.shrink();
    final l10n = RcLocalizations.of(context);
    final id = agent.deviceId;
    final state = ref.watch(pcAlertStateProvider(id)).value;
    // Telefonun uyarıları Güvenlik ağı ve ayar kilididir; o sayfalarda açılır, burada kapatılır
    // (ADR-0087, ADR-0108).
    final phone = agent.platform == 'android';
    final mine =
        phone && (ref.watch(deviceLockProvider(id)).value?.mine ?? false);
    final kinds = [
      for (final k in PcAlertKind.values)
        if (!phone ||
            (state?.kinds.contains(k) ?? false) ||
            k == PcAlertKind.lock && mine)
          k,
    ];
    if (kinds.isEmpty) return const SizedBox.shrink();
    return SettingsGroup(
      title: l10n.pcAlertsTitle,
      children: [
        for (final k in kinds)
          SwitchRow(
            title: switch (k) {
              PcAlertKind.message => l10n.pcAlertMessage,
              PcAlertKind.ask => l10n.pcAlertAsk,
              PcAlertKind.disk => l10n.pcAlertDisk,
              PcAlertKind.battery => l10n.pcAlertBattery,
              PcAlertKind.job => l10n.pcAlertJob,
              PcAlertKind.rule => l10n.pcAlertRule,
              PcAlertKind.clock => l10n.pcAlertClock,
              PcAlertKind.parent => l10n.pcAlertParent,
              PcAlertKind.guard => l10n.pcAlertGuard,
              PcAlertKind.lock => l10n.pcAlertLock,
            },
            subtitle: switch ((k, state?.error)) {
              (PcAlertKind.message, _) => l10n.pcAlertMessageSubtitle,
              (PcAlertKind.ask, _) => l10n.pcAlertAskSubtitle,
              (PcAlertKind.disk, 'old') => l10n.pcAlertsOld,
              (PcAlertKind.disk, 'unpaired') => l10n.backupUnpaired,
              (PcAlertKind.disk, _) => l10n.pcAlertDiskSubtitle,
              (PcAlertKind.battery, _) => l10n.pcAlertBatterySubtitle,
              (PcAlertKind.job, _) => l10n.pcAlertJobSubtitle,
              (PcAlertKind.rule, _) => l10n.pcAlertRuleSubtitle,
              (PcAlertKind.clock, _) => l10n.pcAlertClockSubtitle,
              (PcAlertKind.parent, _) => l10n.pcAlertParentSubtitle,
              (PcAlertKind.guard, _) => l10n.pcAlertGuardSubtitle,
              (PcAlertKind.lock, _) when phone => l10n.pcAlertLockPhone,
              (PcAlertKind.lock, _) => l10n.pcAlertLockSubtitle,
            },
            value: state?.kinds.contains(k) ?? false,
            onChanged: state == null
                ? null
                : (v) => setPcAlert(context, ref, agent, k, v),
          ),
      ],
    );
  }
}

/// Bir uyarı türünü açar ya da kapatır; bildirim izni yoksa söyler.
Future<void> setPcAlert(
  BuildContext context,
  WidgetRef ref,
  PairedAgent agent,
  PcAlertKind k,
  bool on,
) => saveSetting(context, () async {
  final alerts = ref.read(pcAlertsProvider)!;
  // Bildirim izni yoksa uyarı görünmez; yine de kaydedilir, izin sonradan verilebilir.
  final allowed = !on || await alerts.ask();
  final kinds = {...(await alerts.get(agent.deviceId)).kinds};
  on ? kinds.add(k) : kinds.remove(k);
  await alerts.set(agent, kinds);
  if (!context.mounted) return;
  ref.invalidate(pcAlertStateProvider(agent.deviceId));
  if (!allowed) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(RcLocalizations.of(context).pcAlertsNoPermission)),
    );
  }
});
