import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/elevation.dart';
import '../../state/panel_providers.dart';
import '../../widgets/admin_mode.dart';
import '../../widgets/settings_group.dart';
import '../audit/audit_page.dart';

/// Yönetici Modu ve denetim günlüğü. Bilgisayarın kendi ayarlarında ([deviceId] null) ve
/// eşleşmiş bilgisayarın ayarlarında aynı kutudur; desteklenmiyorsa yer kaplamaz.
class AdminModeGroup extends ConsumerWidget {
  const AdminModeGroup({super.key, required this.deviceId});
  final String? deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = deviceId;
    if (ref.watch(elevationProvider(id).select((s) => s == null))) {
      return const SizedBox.shrink();
    }
    final l10n = RcLocalizations.of(context);
    final audit =
        id == null ||
        ref.watch(
          capabilitiesProvider(id).select(
            (c) => c.value?.of(Cap.adminAudit) == CapabilityState.available,
          ),
        );
    return SettingsGroup(
      title: l10n.adminMode,
      children: [
        AdminModeRow(deviceId: id),
        if (audit)
          NavRow(
            icon: Icons.history,
            title: l10n.auditTitle,
            onTap: () => openAuditPage(context, id),
          ),
      ],
    );
  }
}
