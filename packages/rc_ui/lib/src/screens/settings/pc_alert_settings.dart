import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/pc_alerts.dart';
import '../../widgets/settings_group.dart';

/// Bilgisayarın hangi olayları telefona bildireceği; yalnız telefonda ve Windows bilgisayarda.
class PcAlertSettings extends ConsumerWidget {
  const PcAlertSettings(this.agent, {super.key});
  final PairedAgent agent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref.watch(pcAlertsProvider);
    if (alerts == null || agent.platform == 'android') {
      return const SizedBox.shrink();
    }
    final l10n = RcLocalizations.of(context);
    final id = agent.deviceId;
    final state = ref.watch(pcAlertStateProvider(id)).value;
    Future<void> toggle(PcAlertKind k, bool on) => saveSetting(
      context,
      () async {
        // Bildirim izni yoksa uyarı görünmez; yine de kaydedilir, izin sonradan verilebilir.
        final allowed = !on || await alerts.ask();
        final kinds = {...?state?.kinds};
        on ? kinds.add(k) : kinds.remove(k);
        await alerts.set(agent, kinds);
        if (!context.mounted) return;
        ref.invalidate(pcAlertStateProvider(id));
        if (!allowed) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(l10n.pcAlertsNoPermission)));
        }
      },
    );
    return SettingsGroup(
      title: l10n.pcAlertsTitle,
      children: [
        for (final k in PcAlertKind.values)
          SwitchRow(
            title: switch (k) {
              PcAlertKind.disk => l10n.pcAlertDisk,
              PcAlertKind.battery => l10n.pcAlertBattery,
              PcAlertKind.job => l10n.pcAlertJob,
              PcAlertKind.rule => l10n.pcAlertRule,
            },
            subtitle: switch ((k, state?.error)) {
              (PcAlertKind.disk, 'old') => l10n.pcAlertsOld,
              (PcAlertKind.disk, 'unpaired') => l10n.backupUnpaired,
              (PcAlertKind.disk, _) => l10n.pcAlertDiskSubtitle,
              (PcAlertKind.battery, _) => l10n.pcAlertBatterySubtitle,
              (PcAlertKind.job, _) => l10n.pcAlertJobSubtitle,
              (PcAlertKind.rule, _) => l10n.pcAlertRuleSubtitle,
            },
            value: state?.kinds.contains(k) ?? false,
            onChanged: state == null ? null : (v) => toggle(k, v),
          ),
      ],
    );
  }
}
