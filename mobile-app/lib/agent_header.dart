import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'agent_channel_gateway.dart';
import 'permissions_screen.dart';
import 'screen_share_settings.dart';

/// "Bu cihaz" ekranının telefondaki başı: ajan aç/kapa, "İzinler" girişi ve altında ekran
/// paylaşımı ayarları.
/// Ajan durumu değişince eşleşmiş kumanda listesi de yenilenir.
class AgentHeader extends ConsumerStatefulWidget {
  const AgentHeader({super.key});
  @override
  ConsumerState<AgentHeader> createState() => _AgentHeaderState();
}

class _AgentHeaderState extends ConsumerState<AgentHeader> {
  AgentStatus? _status;
  Map<String, bool>? _perms;
  final _subs = <StreamSubscription<void>>[];

  @override
  void initState() {
    super.initState();
    final a = ref.read(agentControlProvider);
    _subs
      ..add(
        a.statusChanged.listen((_) {
          _loadStatus();
          ref.invalidate(pairedClientsProvider);
        }),
      )
      ..add(a.permissionsChanged.listen((_) => _loadPerms()));
    _loadStatus();
    _loadPerms();
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  // Kanal yoksa (ör. Android dışı test ortamı) satırlar boş kalır; ekran çökmez.
  Future<void> _loadStatus() async {
    try {
      final s = await ref.read(agentControlProvider).status();
      if (mounted) setState(() => _status = s);
    } catch (_) {}
  }

  Future<void> _loadPerms() async {
    try {
      final p = await ref.read(agentControlProvider).permissions();
      if (mounted) setState(() => _perms = p);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final s = _status;
    final perms = _perms;
    final card = Card(
      child: Column(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.phonelink_ring),
            title: Text(l10n.agentSwitchTitle),
            subtitle: Text(
              s == null
                  ? ''
                  : s.running
                  ? l10n.agentRunning(s.connections)
                  : l10n.agentStopped,
            ),
            value: s?.running ?? false,
            onChanged: s == null
                ? null
                : (v) async {
                    await ref.read(agentControlProvider).setEnabled(v);
                    await _loadStatus();
                  },
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.verified_user),
            title: Text(l10n.permissionsTitle),
            subtitle: perms == null
                ? null
                : Text(
                    l10n.permissionsEntrySubtitle(
                      perms.values.where((g) => g).length,
                      perms.length,
                    ),
                  ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const PermissionsScreen(),
              ),
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        card,
        ScreenShareSettingsCard(
          accessibility: perms?['accessibility'] ?? false,
        ),
      ],
    );
  }
}
