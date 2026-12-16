import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/rc_localizations.dart';
import '../error_text.dart';
import 'admin_gateway.dart';

String _time(DateTime t) {
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(l.day)}.${two(l.month)}.${l.year} ${two(l.hour)}:${two(l.minute)}';
}

/// Bu bilgisayara eşleşmiş kumandalar; her biri onayla iptal edilebilir.
class PairedClientsList extends ConsumerWidget {
  const PairedClientsList({super.key});

  Future<void> _revoke(
    BuildContext context,
    WidgetRef ref,
    String clientId,
    String name,
  ) async {
    final l10n = RcLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text(l10n.revokeConfirm(name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: Text(l10n.back),
          ),
          FilledButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: Text(l10n.revokeAccess),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final gw = await ref.read(adminGatewayProvider.future);
    await gw.revoke(clientId);
    ref.invalidate(pairedClientsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final clients = ref.watch(pairedClientsProvider);
    return switch (clients) {
      AsyncData(:final value) when value.isEmpty => Padding(
        padding: const EdgeInsets.all(16),
        child: Text(l10n.noPairedClients),
      ),
      AsyncData(:final value) => Column(
        children: [
          for (final c in value)
            ListTile(
              leading: Icon(
                c.platform == 'android' ? Icons.smartphone : Icons.computer,
              ),
              title: Text(c.name),
              subtitle: Text(l10n.lastSeen(_time(c.lastSeenAt))),
              trailing: TextButton(
                onPressed: () => _revoke(context, ref, c.clientId, c.name),
                child: Text(l10n.revokeAccess),
              ),
            ),
        ],
      ),
      AsyncError(:final error) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text(describeError(l10n, error)),
      ),
      _ => const Padding(
        padding: EdgeInsets.all(16),
        child: LinearProgressIndicator(),
      ),
    };
  }
}
