import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../nav/nav_state.dart';
import '../../shell/pairing_host.dart';
import '../../state/device_admin.dart';
import '../../state/providers.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/admin_mode.dart';
import '../../widgets/duration_text.dart';
import '../../widgets/settings_group.dart';
import '../error_text.dart';
import '../panel/panel_common.dart';
import '../this_device/admin_gateway.dart';
import '../this_device/this_device_screen.dart';
import 'device_settings.dart';

/// Bu cihaza ([deviceId] null) ya da karşı bilgisayara eşleşmiş kumandalar.
ProviderListenable<AsyncValue<List<PairedClient>?>> pairedClientsOf(
  String? deviceId,
) => deviceId == null ? pairedClientsProvider : deviceClientsProvider(deviceId);

/// Bu kumandanın kimliği; listede "Bu cihaz" yazılır.
final _myClientIdProvider = FutureProvider.autoDispose<String>(
  (ref) async => (await ref.watch(clientIdentityProvider)()).clientId,
);

/// Eşleşmiş kumandalar ve eşleşmeyi kaldırma. Yeni eşleştirme yalnız cihazın kendisindedir.
class PairedControllers extends ConsumerWidget {
  const PairedControllers({super.key, this.agent});

  /// null: bu cihaz.
  final PairedAgent? agent;

  Future<void> _revoke(
    BuildContext context,
    PairedClient c, {
    required bool self,
  }) async {
    final l10n = RcLocalizations.of(context);
    final container = ProviderScope.containerOf(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final ok = await confirmDialog(
      context,
      title: l10n.revokeConfirm(c.name),
      body: self ? l10n.revokeSelfBody : null,
      confirmLabel: l10n.revokeAccess,
      cancelLabel: l10n.back,
    );
    if (!ok || !context.mounted) return;
    final agent = this.agent;
    try {
      if (agent == null) {
        final gw = await container.read(adminGatewayProvider.future);
        if (!context.mounted) return;
        await withLocalElevation(context, () => gw.revoke(c.clientId));
        container.invalidate(pairedClientsProvider);
        return;
      }
      final id = agent.deviceId;
      final admin = await container.read(deviceAdminProvider(id).future);
      if (admin == null || !context.mounted) return;
      await withAdminMode(context, id, () => admin.revoke(c.clientId));
      if (self) {
        await forgetDevice(container, agent);
      } else {
        container.invalidate(deviceClientsProvider(id));
      }
    } catch (e) {
      messenger?.showSnackBar(
        SnackBar(content: Text(describeActionError(l10n, e))),
      );
      if (agent == null) container.invalidate(pairedClientsProvider);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final muted = TextStyle(color: RcColors.of(context).muted);
    final clients = ref.watch(pairedClientsOf(agent?.deviceId));
    if (agent != null && clients.hasValue && clients.value == null) {
      return const SizedBox.shrink(); // Yönetici Modu kapalı
    }
    final me = agent == null ? null : ref.watch(_myClientIdProvider).value;
    return SettingsGroup(
      title: l10n.pairedControllers,
      children: [
        if (clients.value case final list?)
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(l10n.noPairedClients, style: muted),
            )
          else
            for (final c in list)
              SettingRow(
                title: c.name,
                subtitle: [
                  if (c.clientId == me) l10n.thisDeviceMark,
                  if (c.guestUntil case final until?)
                    l10n.guestLeft(
                      durationText(
                        l10n,
                        until.difference(DateTime.now()),
                        roundUp: true,
                      ),
                    ),
                  l10n.lastSeen(
                    DateFormat('dd.MM.yyyy HH:mm')
                        .format(c.lastSeenAt.toLocal()),
                  ),
                ].join(' · '),
                end: SoftButton(
                  label: l10n.revokeAccess,
                  semanticLabel: l10n.revokeFor(c.name),
                  onPressed: () => _revoke(context, c, self: c.clientId == me),
                ),
              )
        else if (clients.error case final e?)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(describeError(l10n, e)),
          )
        else
          const LinearProgressIndicator(),
        if (agent == null)
          ActionRow(
            title: l10n.guestAccess,
            subtitle: l10n.guestAccessHint,
            label: l10n.guestInvite,
            onPressed: () {
              ref
                  .read(navProvider.notifier)
                  .openSettings(SettingsSection.thisDevice);
              if (ref.read(pairingOfferProvider) == null) {
                startGuestPairing(context, ref);
              }
            },
          ),
        if (agent == null)
          ActionRow(
            title: l10n.newController,
            subtitle: l10n.newControllerHint,
            label: l10n.pairAction,
            onPressed: () {
              ref
                  .read(navProvider.notifier)
                  .openSettings(SettingsSection.thisDevice);
              // Açık oturum varsa kodu değişmesin; sayfa onu gösterir.
              if (ref.read(pairingOfferProvider) == null) {
                startPairing(context, ref);
              }
            },
          ),
      ],
    );
  }
}
