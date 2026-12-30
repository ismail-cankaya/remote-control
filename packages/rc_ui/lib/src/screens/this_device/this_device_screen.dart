import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/rc_localizations.dart';
import '../../nav/nav_state.dart';
import '../../shell/pairing_host.dart';
import '../../state/providers.dart';
import '../../widgets/admin_mode.dart';
import '../../widgets/duration_text.dart';
import '../../widgets/motion.dart';
import '../../widgets/settings_group.dart';
import '../error_text.dart';
import '../messages/conversations_page.dart';
import 'admin_gateway.dart';
import 'pairing_offer_card.dart';
import 'service_error.dart';

/// Ayarlar'ın en üstündeki "Bu cihaz": kısa durum ve eşleştirme. Ayarların yeri erişim bölümüdür
/// (tasarım §5); kaydırmayı ve başlığı Ayarlar verir, eşleşme isteğinin onayı da kabuğun kökündeki `PairingHost`'ta sorulur.
/// [status] uygulamanın kendi durum satırıdır (telefonda uzaktan kontrol durumu).
class ThisDeviceScreen extends ConsumerWidget {
  const ThisDeviceScreen({super.key, this.status});
  final Widget? status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final gateway = ref.watch(adminGatewayProvider);
    final phone = ref.watch(clientDescriptionProvider).platform == 'android';
    // Hizmet sonradan durduysa eski değer de durur: önce hataya bakılır.
    if (gateway.isLoading && !gateway.hasValue && !gateway.hasError) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (!gateway.hasValue || gateway.hasError) return const ServiceError();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(children: [status ?? const _ServiceStatus()]),
        const _Pairing(),
        const SizedBox(height: 20),
        const ConversationsRow(),
        SettingsGroup(
          children: [
            NavRow(
              icon: Icons.shield_outlined,
              title: l10n.accessSettings,
              subtitle: phone
                  ? l10n.settingsAccessPhoneHint
                  : l10n.accessSettingsPcHint,
              onTap: () => ref
                  .read(navProvider.notifier)
                  .openSettings(SettingsSection.access),
            ),
          ],
        ),
      ],
    );
  }
}

/// PC: hizmet çalışıyor ve kaç kumanda eşleşmiş. Ajan anlık bağlantı sayısını bildirmez.
class _ServiceStatus extends ConsumerWidget {
  const _ServiceStatus();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final clients = ref.watch(pairedClientsProvider).value;
    return SettingRow(
      leading: const IconTileBox(Icons.check),
      title: l10n.serviceRunning,
      subtitle: clients == null ? null : l10n.pairedCount(clients.length),
    );
  }
}

class _Pairing extends ConsumerWidget {
  const _Pairing();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final offer = ref.watch(pairingOfferProvider);
    final offers = ref.read(pairingOfferProvider.notifier);
    if (offer != null) {
      return PairingOfferCard(
        offer: offer,
        onStop: offers.stop,
        onExpired: () {
          offers.clear();
          ScaffoldMessenger.maybeOf(context)
              ?.showSnackBar(SnackBar(content: Text(l10n.pairingExpired)));
        },
      );
    }
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            onPressed: () => startPairing(context, ref),
            icon: const Icon(Icons.qr_code_2),
            label: Text(l10n.pairNewDevice),
          ),
          OutlinedButton.icon(
            onPressed: () => startGuestPairing(context, ref),
            icon: const Icon(Icons.schedule),
            label: Text(l10n.guestCreate),
          ),
        ],
      ),
    );
  }
}

/// Eşleştirme oturumu açar; açılamazsa nedenini bildirir.
Future<void> startPairing(
  BuildContext context,
  WidgetRef ref, {
  Duration? guest,
}) async {
  final l10n = RcLocalizations.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    final offers = ref.read(pairingOfferProvider.notifier);
    await withLocalElevation(
      context,
      () => offers.start(guest: guest),
      title: l10n.pairingNeedsApproval,
    );
  } catch (e) {
    messenger?.showSnackBar(
      SnackBar(content: Text(describeActionError(l10n, e))),
    );
  }
}

/// Misafirin izleme süreleri.
const guestDurations = [
  Duration(minutes: 15),
  Duration(minutes: 30),
  Duration(hours: 1),
  Duration(hours: 4),
  Duration(hours: 24),
];

/// Süreyi sorar ve misafir kodu açar (ADR-0097).
Future<void> startGuestPairing(BuildContext context, WidgetRef ref) async {
  final l10n = RcLocalizations.of(context);
  final picked = await showRcDialog<Duration>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(l10n.guestPickTitle),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(l10n.guestPickBody),
        ),
        for (final d in guestDurations)
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(d),
            child: Text(durationText(l10n, d)),
          ),
      ],
    ),
  );
  if (picked == null || !context.mounted) return;
  await startPairing(context, ref, guest: picked);
}
