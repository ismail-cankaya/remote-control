import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/panel_providers.dart';
import 'android_controls_section.dart';
import 'audio_section.dart';
import 'panel_common.dart';
import 'power_section.dart';
import 'system_cards.dart';

/// Genel sekmesi: bekleyen kapatma, cihaz bilgisi, güç, ses, (Android) telefon kontrolleri,
/// sistem kartları. Android ajanında bekleyen kapatma bandı ve desteklenmeyen güç düğmeleri yok.
class GeneralTab extends ConsumerWidget {
  const GeneralTab({super.key, required this.agent});
  final PairedAgent agent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final id = agent.deviceId;
    final session = ref.watch(agentSessionProvider(id)).value;
    if (session == null) return const SizedBox.shrink();
    final caps = ref.watch(capabilitiesProvider(id)).value;
    final info = session.info;
    final android = info.platform == 'android';
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!android) PendingPowerBanner(deviceId: id),
          PanelSection(
            title: info.deviceName,
            children: [
              ListTile(
                dense: true,
                title: Text(l10n.deviceName),
                subtitle: Text(info.deviceName),
              ),
              ListTile(
                dense: true,
                title: Text(l10n.osVersion),
                subtitle: Text(info.osVersion),
              ),
              ListTile(
                dense: true,
                title: Text(l10n.appVersion),
                subtitle: Text(info.appVersion),
              ),
              ListTile(
                dense: true,
                title: Text(l10n.address),
                subtitle: Text('${agent.host}:${agent.port}'),
              ),
            ],
          ),
          PowerSection(deviceId: id, caps: caps, hideUnsupported: android),
          AudioSection(deviceId: id, caps: caps),
          if (android) AndroidControlsSection(deviceId: id, caps: caps),
          SystemCards(deviceId: id),
        ],
      ),
    );
  }
}
