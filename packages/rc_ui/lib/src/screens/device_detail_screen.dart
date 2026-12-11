import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../state/providers.dart';
import 'error_text.dart';

/// Eşleşmiş bir ajanın `device.info` bilgileri.
class DeviceDetailScreen extends ConsumerWidget {
  const DeviceDetailScreen({super.key, required this.agent});
  final PairedAgent agent;

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    await ref.read(pairedAgentsProvider.notifier).remove(agent.deviceId);
    if (context.mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final info = ref.watch(deviceInfoProvider(agent.deviceId));
    final address = '${agent.host}:${agent.port}';
    return Scaffold(
      appBar: AppBar(
        title: Text(agent.name),
        actions: [
          IconButton(
            tooltip: l10n.removeDevice,
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _remove(context, ref),
          ),
        ],
      ),
      body: switch (info) {
        AsyncData(:final value) => ListView(
          children: [
            ListTile(
              title: Text(l10n.deviceName),
              subtitle: Text(value.deviceName),
            ),
            ListTile(
              title: Text(l10n.osVersion),
              subtitle: Text(value.osVersion),
            ),
            ListTile(
              title: Text(l10n.appVersion),
              subtitle: Text(value.appVersion),
            ),
            ListTile(title: Text(l10n.address), subtitle: Text(address)),
          ],
        ),
        AsyncError(:final error) => _ErrorView(
          message: describeError(l10n, error),
          // Kimlik değiştiyse veya eşleştirme iptal edildiyse yeniden denemek çözmez.
          canRetry:
              error is! RcPinMismatchException &&
              !(error is RcPairingException && error.reason == 'revoked'),
          onRetry: () => ref.invalidate(deviceInfoProvider(agent.deviceId)),
          onRemove: () => _remove(context, ref),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    required this.message,
    required this.canRetry,
    required this.onRetry,
    required this.onRemove,
  });
  final String message;
  final bool canRetry;
  final VoidCallback onRetry;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            if (canRetry)
              FilledButton(onPressed: onRetry, child: Text(l10n.retry))
            else
              OutlinedButton(
                onPressed: onRemove,
                child: Text(l10n.removeDevice),
              ),
          ],
        ),
      ),
    );
  }
}
