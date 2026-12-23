import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/providers.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/settings_group.dart';
import '../client_name_dialog.dart';
import 'address_dialog.dart';

/// Adresin hangi ağdan kullanıldığı.
enum AddressKind { lan, vpn, other }

/// Türü adresin kendisinden çıkarır: özel IPv4 aralıkları, tek parçalı ve `.local` adlar yerel
/// ağ; Tailscale'in 100.64.0.0/10 aralığı ve `.ts.net` adları VPN'dir.
AddressKind addressKind(String host) {
  final h = host.toLowerCase();
  final p = h.split('.').map(int.tryParse).toList();
  if (p.length == 4 && !p.contains(null)) {
    final (a, b) = (p[0]!, p[1]!);
    if (a == 100 && b >= 64 && b < 128) return AddressKind.vpn;
    return a == 10 ||
            (a == 172 && b >= 16 && b < 32) ||
            (a == 192 && b == 168) ||
            (a == 169 && b == 254)
        ? AddressKind.lan
        : AddressKind.other;
  }
  if (h.endsWith('.ts.net')) return AddressKind.vpn;
  return !h.contains('.') || h.endsWith('.local')
      ? AddressKind.lan
      : AddressKind.other;
}

/// Ayarlar → Cihazlar → cihaz → Adresler: her adres türü ya da adıyla, IP'si altında küçük.
class AddressSettings extends ConsumerWidget {
  const AddressSettings(this.agent, {super.key});
  final PairedAgent agent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final id = agent.deviceId;
    final agents = ref.read(pairedAgentsProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          children: [
            for (final (i, a) in agent.addresses.indexed)
              _AddressRow(
                address: a,
                name: agent.addressNames[a],
                lastUsed: i == 0,
                onRename: () => _rename(context, ref, a),
                onDelete: agent.addresses.length == 1
                    ? null
                    : () => saveSetting(
                        context,
                        () => agents.removeAddress(id, a),
                      ),
              ),
          ],
        ),
        SettingsGroup(
          children: [
            ActionRow(
              title: l10n.addressNew,
              subtitle: l10n.addressNewSubtitle,
              label: l10n.addressAdd,
              onPressed: () async {
                final added = await showAddressDialog(context);
                if (added == null || !context.mounted) return;
                final (a, name) = added;
                await saveSetting(
                  context,
                  () => agents.addAddress(id, a, name: name),
                );
              },
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    AgentAddress a,
  ) async {
    final l10n = RcLocalizations.of(context);
    final agents = ref.read(pairedAgentsProvider.notifier);
    final name = await showNameDialog(
      context,
      title: l10n.addressNameTitle,
      hint: l10n.addressNameHint,
      initial: agent.addressNames[a] ?? '',
      allowEmpty: true,
    );
    if (name == null || !context.mounted) return;
    await saveSetting(
      context,
      () => agents.nameAddress(agent.deviceId, a, name),
    );
  }
}

class _AddressRow extends StatelessWidget {
  const _AddressRow({
    required this.address,
    required this.name,
    required this.lastUsed,
    required this.onRename,
    required this.onDelete,
  });
  final AgentAddress address;
  final String? name;
  final bool lastUsed;
  final VoidCallback onRename;

  /// null: cihazın tek adresi, silinemez.
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final kind = addressKind(address.host);
    final kindLabel = switch (kind) {
      AddressKind.lan => l10n.addressLan,
      AddressKind.vpn => l10n.addressVpn,
      AddressKind.other => l10n.addressOther,
    };
    final text = '${address.host}:${address.port}';
    final title = name ?? kindLabel;
    return SettingRow(
      leading: Tooltip(
        message: kindLabel,
        child: IconTileBox(switch (kind) {
          AddressKind.lan => Icons.home_outlined,
          AddressKind.vpn => Icons.vpn_lock,
          AddressKind.other => Icons.public,
        }, active: lastUsed),
      ),
      title: title,
      subtitle: lastUsed ? '$text · ${l10n.addressLastUsed}' : text,
      end: PopupMenuButton<VoidCallback>(
        tooltip: l10n.addressMenu(name ?? text),
        icon: Icon(Icons.more_vert, color: RcColors.of(context).muted),
        onSelected: (f) => f(),
        itemBuilder: (_) => [
          PopupMenuItem(value: onRename, child: Text(l10n.addressRename)),
          PopupMenuItem(
            value: () {
              Clipboard.setData(ClipboardData(text: text));
              ScaffoldMessenger.maybeOf(context)
                  ?.showSnackBar(SnackBar(content: Text(l10n.addressCopied)));
            },
            child: Text(l10n.addressCopy),
          ),
          if (onDelete case final f?)
            PopupMenuItem(value: f, child: Text(l10n.addressDelete)),
        ],
      ),
    );
  }
}
