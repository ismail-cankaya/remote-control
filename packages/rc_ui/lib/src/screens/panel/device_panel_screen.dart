import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/panel_providers.dart';
import '../../state/providers.dart';
import '../../screen/screen_tab.dart';
import '../error_text.dart';
import 'files_tab.dart';
import 'general_tab.dart';
import 'panel_common.dart';
import 'processes_tab.dart';

/// Eşleşmiş bir ajanın kontrol paneli (Genel, Ekran, İşlemler, Dosyalar; bağlantı panel açıkken kalır).
class DevicePanelScreen extends ConsumerWidget {
  const DevicePanelScreen({super.key, required this.agent});
  final PairedAgent agent;

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final l10n = RcLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      title: l10n.removeDevice,
      body: l10n.removeDeviceConfirm(agent.name),
      confirmLabel: l10n.removeAction,
    );
    if (!ok) return;
    await ref.read(pairedAgentsProvider.notifier).remove(agent.deviceId);
    if (context.mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final session = ref.watch(agentSessionProvider(agent.deviceId));
    final connected = session is AsyncData;
    final caps = connected
        ? ref.watch(capabilitiesProvider(agent.deviceId)).value
        : null;
    // İşlemler sekmesi yalnız ajan `process.list` sunuyorsa (Windows).
    final showProcesses =
        caps?.of(Cap.processList) == CapabilityState.available;
    // Dosyalar sekmesi yalnız ajan `fs.read` sunuyorsa.
    final showFiles = caps?.of(Cap.fsRead) == CapabilityState.available;
    // Ekran sekmesi yalnız ajan `screen.view` sunuyorsa (Faz 5: Windows).
    final showScreen = caps?.of(Cap.screenView) == CapabilityState.available;
    final tabs = [
      Tab(text: l10n.panelGeneralTab),
      if (showScreen) Tab(text: l10n.panelScreenTab),
      if (showProcesses) Tab(text: l10n.panelProcessesTab),
      if (showFiles) Tab(text: l10n.panelFilesTab),
    ];
    return DefaultTabController(
      key: ValueKey(tabs.length),
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(agent.name),
          actions: [
            IconButton(
              tooltip: l10n.removeDevice,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _remove(context, ref),
            ),
          ],
          bottom: connected ? TabBar(tabs: tabs) : null,
        ),
        body: switch (session) {
          AsyncData() => TabBarView(
            children: [
              GeneralTab(agent: agent),
              if (showScreen) ScreenTab(deviceId: agent.deviceId),
              if (showProcesses)
                ProcessesTab(deviceId: agent.deviceId, caps: caps),
              if (showFiles) FilesTab(agent: agent, caps: caps),
            ],
          ),
          AsyncError(:final error) => _ErrorView(
            message: describeError(l10n, error),
            // Kimlik değiştiyse veya eşleştirme iptal edildiyse yeniden bağlanmak çözmez.
            canRetry:
                error is! RcPinMismatchException &&
                !(error is RcPairingException && error.reason == 'revoked'),
            onRetry: () => ref
                .read(agentSessionProvider(agent.deviceId).notifier)
                .reconnect(),
            onRemove: () => _remove(context, ref),
          ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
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
              FilledButton(onPressed: onRetry, child: Text(l10n.reconnect))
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
