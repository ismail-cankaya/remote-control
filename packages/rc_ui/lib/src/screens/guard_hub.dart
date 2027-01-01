import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../help/help_here.dart';
import '../nav/device_sections.dart';
import '../nav/nav_state.dart';
import '../state/guard_installer.dart';
import '../state/panel_providers.dart';
import '../state/providers.dart';
import '../widgets/device_icon.dart';
import '../widgets/settings_group.dart';
import 'network_guard.dart';

/// Eşli bir cihazdaki Güvenlik ağının kısa durumu.
enum GuardGlance {
  /// Cihazın uygulaması ya da işletim sistemi eklentiyi bilmiyor ya da motor kurulu değil.
  absent,
  noManager,

  /// Kuralları başka bir cihaz yönetiyor.
  other,
  managed,
  problem,
  stopped,
  update,
}

GuardGlance guardGlance(Map<String, Object?> s) => switch (s) {
  {'state': 'absent'} => GuardGlance.absent,
  {'state': 'update'} => GuardGlance.update,
  {'state': 'ready', 'status': final Map<Object?, Object?> m} => switch (m) {
    {'hasManager': false} => GuardGlance.noManager,
    {'health': {'active': false}} => GuardGlance.problem,
    {'role': String()} => GuardGlance.managed,
    _ => GuardGlance.other,
  },
  _ => GuardGlance.stopped,
};

String guardGlanceText(RcLocalizations l, GuardGlance g) => switch (g) {
  GuardGlance.absent => l.guardHubAbsent,
  GuardGlance.noManager => l.guardHubNoManager,
  GuardGlance.other => l.guardHubOther,
  GuardGlance.managed => l.guardHubManaged,
  GuardGlance.problem => l.guardHubProblem,
  GuardGlance.stopped => l.guardHubStopped,
  GuardGlance.update => l.networkGuardUpdate,
};

/// Cihaza bağlanıp durumu sorar; ulaşılamazsa hata.
final guardGlanceProvider = FutureProvider.autoDispose
    .family<GuardGlance, String>((ref, id) async {
      final api = (await ref.watch(agentSessionProvider(id).future)).netguard;
      final caps = await ref.watch(capabilitiesProvider(id).future);
      if (caps.of(Cap.netguard) != CapabilityState.available) {
        return GuardGlance.absent;
      }
      final sub = api.changes.listen((_) => ref.invalidateSelf());
      ref.onDispose(sub.cancel);
      return guardGlance(await api.call('netguard.status'));
    }, retry: (_, _) => null);

Future<void> openGuardHub(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const GuardHubPage()));

/// Güvenlik ağının uygulamadaki tek girişi (5.8.0, ADR-0089): bu cihaz ve eşli cihazlar.
class GuardHubPage extends ConsumerWidget {
  const GuardHubPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final paired = ref.watch(pairedAgentsProvider).value ?? const [];
    final setup = ref.watch(guardSetupProvider).value;
    final local = ref.watch(localGuardProvider).value ?? false;
    return Scaffold(
      appBar: AppBar(
        title: HelpTitle(l10n.sectionNetworkGuard, topic: 'guard-block'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Align(
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(
              width: 760,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 20),
                    child: Text(l10n.guardHubIntro),
                  ),
                  if (paired.isNotEmpty)
                    SettingsGroup(
                      title: l10n.guardHubDevices,
                      children: [for (final a in paired) _Device(a)],
                    ),
                  if (local || setup != null)
                    SettingsGroup(
                      title: l10n.thisDeviceTitle,
                      children: [
                        NavRow(
                          icon: Icons.shield_outlined,
                          title: localGuardTitle(l10n, local, setup),
                          subtitle: localGuardHint(l10n, local, setup),
                          onTap: () async {
                            await openLocalNetworkGuard(context);
                            if (!context.mounted) return;
                            ref.invalidate(localGuardProvider);
                            ref.invalidate(guardSetupProvider);
                          },
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Device extends ConsumerWidget {
  const _Device(this.agent);
  final PairedAgent agent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final id = agent.deviceId;
    final glance = ref.watch(guardGlanceProvider(id));
    final failed = glance.hasError;
    final value = failed ? null : glance.value;
    return NavRow(
      icon: deviceIcon(agent.platform),
      title: agent.displayName,
      subtitle: switch (value) {
        _ when failed => l10n.guardHubNoReach,
        null => l10n.allBalanceLoading,
        final g => guardGlanceText(l10n, g),
      },
      onTap: () {
        if (failed) {
          ref.invalidate(agentSessionProvider(id));
          return;
        }
        if (value == null) return;
        if (value == GuardGlance.absent) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.guardHubHow(agent.displayName))),
          );
          return;
        }
        Navigator.of(context).pop();
        ref
            .read(navProvider.notifier)
            .openDevice(id, section: DeviceSection.networkGuard);
      },
    );
  }
}
