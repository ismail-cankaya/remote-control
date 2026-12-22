import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/panel_providers.dart';
import '../../state/providers.dart';
import '../panel/panel_common.dart';

/// Cihazın adı, işletim sistemi, uygulama sürümü ve bağlanılan adresi.
class DeviceInfoCard extends ConsumerWidget {
  const DeviceInfoCard({super.key, required this.deviceId});
  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final info = ref.watch(agentSessionProvider(deviceId)).value?.info;
    final agent = ref.watch(pairedAgentProvider(deviceId));
    if (info == null) return const SizedBox.shrink();
    return PanelSection(
      title: l10n.deviceSection,
      children: [
        for (final (title, value) in [
          (l10n.deviceName, info.deviceName),
          (l10n.osVersion, info.osVersion),
          (l10n.appVersion, info.appVersion),
          if (agent != null) (l10n.address, '${agent.host}:${agent.port}'),
        ])
          ListTile(dense: true, title: Text(title), subtitle: Text(value)),
      ],
    );
  }
}
