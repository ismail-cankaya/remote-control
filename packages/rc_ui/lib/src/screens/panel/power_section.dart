import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/agent_session.dart';
import '../../state/last_value.dart';
import '../../state/panel_providers.dart';
import '../../widgets/motion.dart';
import 'format.dart';
import 'panel_common.dart';

/// Tek güç eylemi; liste (bölüm sayfası) ve düğmeler (PC Genel bakış) aynı eylemleri çizer.
class PowerItem {
  const PowerItem(this.icon, this.label, this.cap, this.run);
  final IconData icon;
  final String label;
  final String cap;
  final Future<void> Function() run;
}

/// Kapat / yeniden başlat / uyku / hazırda beklet / oturumu kapat / kilitle.
/// Hassas eylemler kumandada onaylanır (tasarım §5.5); kilit onaysızdır.
List<PowerItem> powerItems(
  BuildContext context,
  WidgetRef ref,
  String deviceId,
) {
  final l10n = RcLocalizations.of(context);
  AgentSession session() =>
      ref.read(agentSessionProvider(deviceId)).requireValue;

  Future<void> schedule(PowerAction action) async {
    final restart = action == PowerAction.restart;
    final choice = await showRcDialog<({int delay, bool force})>(
      context: context,
      builder: (_) => _ScheduleDialog(restart: restart),
    );
    if (choice == null || !context.mounted) return;
    await runAction(
      context,
      () => restart
          ? session().restart(delaySeconds: choice.delay, force: choice.force)
          : session().shutdown(delaySeconds: choice.delay, force: choice.force),
      success: restart ? l10n.restartScheduled : l10n.shutdownScheduled,
    );
    if (context.mounted) ref.invalidate(powerStateProvider(deviceId));
  }

  Future<void> suspend(bool hibernate) async {
    final label = hibernate ? l10n.actionHibernate : l10n.actionSleep;
    final ok = await confirmDialog(
      context,
      title: hibernate ? l10n.confirmHibernateTitle : l10n.confirmSleepTitle,
      body: l10n.cannotWakeWarning,
      confirmLabel: label,
    );
    if (!ok || !context.mounted) return;
    await runAction(
      context,
      () => hibernate ? session().hibernate() : session().sleep(),
      success: hibernate ? l10n.hibernateStarted : l10n.sleepStarted,
    );
  }

  Future<void> logoff() async {
    final force = await showRcDialog<bool>(
      context: context,
      builder: (_) => const _LogoffDialog(),
    );
    if (force == null || !context.mounted) return;
    await runAction(
      context,
      () => session().logoff(force: force),
      success: l10n.logoffStarted,
    );
  }

  return [
    PowerItem(
      Icons.power_settings_new,
      l10n.actionShutdown,
      Cap.powerShutdown,
      () => schedule(PowerAction.shutdown),
    ),
    PowerItem(
      Icons.restart_alt,
      l10n.actionRestart,
      Cap.powerRestart,
      () => schedule(PowerAction.restart),
    ),
    PowerItem(
      Icons.bedtime_outlined,
      l10n.actionSleep,
      Cap.powerSleep,
      () => suspend(false),
    ),
    PowerItem(
      Icons.ac_unit,
      l10n.actionHibernate,
      Cap.powerHibernate,
      () => suspend(true),
    ),
    PowerItem(Icons.logout, l10n.actionLogoff, Cap.powerLogoff, logoff),
    PowerItem(
      Icons.lock_outline,
      l10n.actionLock,
      Cap.powerLock,
      () =>
          runAction(context, () => session().lock(), success: l10n.lockedDone),
    ),
  ];
}

/// Güç eylemleri listesi; kullanılamayan nedeniyle pasif.
class PowerSection extends ConsumerWidget {
  const PowerSection({
    super.key,
    required this.deviceId,
    required this.caps,
    this.hideUnsupported = false,
  });

  /// Android: desteklenmeyen (PC'ye özgü) düğmeler hiç gösterilmez.
  final bool hideUnsupported;
  final String deviceId;
  final Capabilities? caps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    return PanelSection(
      title: l10n.powerSection,
      children: [
        for (final i in powerItems(context, ref, deviceId))
          if (caps?.of(i.cap) case final state
              when !hideUnsupported || state != CapabilityState.unsupported)
            ListTile(
              leading: Icon(i.icon),
              title: Text(i.label),
              subtitle: state == null || state == CapabilityState.available
                  ? null
                  : Text(capabilityReason(l10n, state)),
              enabled: state == CapabilityState.available,
              onTap: i.run,
            ),
      ],
    );
  }
}

class _ScheduleDialog extends StatefulWidget {
  const _ScheduleDialog({required this.restart});
  final bool restart;

  @override
  State<_ScheduleDialog> createState() => _ScheduleDialogState();
}

class _ScheduleDialogState extends State<_ScheduleDialog> {
  var _delay = 0;
  var _force = false;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final options = {
      0: l10n.delayNow,
      30: l10n.delay30s,
      60: l10n.delay1m,
      300: l10n.delay5m,
    };
    final label = widget.restart ? l10n.actionRestart : l10n.actionShutdown;
    return AlertDialog(
      title: Text(
        widget.restart ? l10n.confirmRestartTitle : l10n.confirmShutdownTitle,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in options.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: _delay == e.key,
                  onSelected: (_) => setState(() => _delay = e.key),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.forceCloseApps),
            subtitle: Text(l10n.forceCloseAppsHint),
            value: _force,
            onChanged: (v) => setState(() => _force = v),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, (delay: _delay, force: _force)),
          child: Text(label),
        ),
      ],
    );
  }
}

class _LogoffDialog extends StatefulWidget {
  const _LogoffDialog();

  @override
  State<_LogoffDialog> createState() => _LogoffDialogState();
}

class _LogoffDialogState extends State<_LogoffDialog> {
  var _force = false;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.confirmLogoffTitle),
      content: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.forceCloseApps),
        subtitle: Text(l10n.forceCloseAppsHint),
        value: _force,
        onChanged: (v) => setState(() => _force = v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _force),
          child: Text(l10n.actionLogoff),
        ),
      ],
    );
  }
}

/// Bekleyen kapatma/yeniden başlatma bandı ve iptal düğmesi.
class PendingPowerBanner extends ConsumerWidget {
  const PendingPowerBanner({super.key, required this.deviceId});
  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final p = watchLast(ref, powerStateProvider(deviceId));
    if (p == null || !p.at.isAfter(DateTime.now().toUtc())) {
      return const SizedBox.shrink();
    }
    final time = DateFormat('HH:mm:ss').format(p.at.toLocal());
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.tertiaryContainer,
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: const Icon(Icons.schedule),
        title: Text(
          p.action == PowerAction.restart
              ? l10n.pendingRestart(time)
              : l10n.pendingShutdown(time),
        ),
        trailing: TextButton(
          onPressed: () async {
            final session = ref
                .read(agentSessionProvider(deviceId))
                .requireValue;
            var cancelled = false;
            final ok = await runAction(context, () async {
              cancelled = await session.cancelPower();
            });
            ref.invalidate(powerStateProvider(deviceId));
            // Hata zaten gösterildi; "iptal edilecek yok" demek yanıltır.
            if (ok && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    cancelled ? l10n.shutdownCancelled : l10n.nothingToCancel,
                  ),
                ),
              );
            }
          },
          child: Text(l10n.cancelShutdown),
        ),
      ),
    );
  }
}
