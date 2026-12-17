import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'agent_channel_gateway.dart';

/// Ajanın beş izni: her satırda ad, açıklama, durum ve verilmemişse "Ver".
/// İzin ekranından dönünce (`agent.permissionsChanged`) kendini yeniler.
class PermissionsScreen extends ConsumerStatefulWidget {
  const PermissionsScreen({super.key});
  @override
  ConsumerState<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends ConsumerState<PermissionsScreen> {
  Map<String, bool>? _perms;
  StreamSubscription<void>? _sub;

  @override
  void initState() {
    super.initState();
    final a = ref.read(agentControlProvider);
    _sub = a.permissionsChanged.listen((_) => _load());
    _load();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final p = await ref.read(agentControlProvider).permissions();
      if (mounted) setState(() => _perms = p);
    } catch (_) {}
  }

  (String, String, IconData) _row(RcLocalizations l10n, String name) =>
      switch (name) {
        'accessibility' => (
          l10n.permAccessibility,
          l10n.permAccessibilityHint,
          Icons.accessibility_new,
        ),
        'allFiles' => (l10n.permAllFiles, l10n.permAllFilesHint, Icons.folder),
        'notificationPolicy' => (
          l10n.permNotificationPolicy,
          l10n.permNotificationPolicyHint,
          Icons.do_not_disturb_on,
        ),
        'batteryOptimization' => (
          l10n.permBatteryOptimization,
          l10n.permBatteryOptimizationHint,
          Icons.battery_charging_full,
        ),
        _ => (
          l10n.permNotifications,
          l10n.permNotificationsHint,
          Icons.notifications,
        ),
      };

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final perms = _perms;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.permissionsTitle)),
      body: perms == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                for (final name in agentPermissionNames)
                  _tile(context, l10n, name, perms[name] ?? false),
              ],
            ),
    );
  }

  Widget _tile(
    BuildContext context,
    RcLocalizations l10n,
    String name,
    bool granted,
  ) {
    final (title, hint, icon) = _row(l10n, name);
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(hint),
      isThreeLine: true,
      trailing: granted
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_circle, color: scheme.primary, size: 18),
                const SizedBox(width: 4),
                Text(l10n.permissionGranted),
              ],
            )
          : FilledButton(
              onPressed: () =>
                  ref.read(agentControlProvider).openPermission(name),
              child: Text(l10n.permissionGrant),
            ),
    );
  }
}
