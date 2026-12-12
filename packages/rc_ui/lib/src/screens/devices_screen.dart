import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../state/providers.dart';
import 'add_device_screen.dart';
import 'client_name_dialog.dart';
import 'panel/device_panel_screen.dart';

/// Eşleşmiş cihazlar ve yerel ağda bulunan (henüz eşleşmemiş) ajanlar.
class DevicesScreen extends ConsumerWidget {
  const DevicesScreen({super.key, this.qrScanner});

  /// Verilirse cihaz ekleme ekranında QR düğmesi görünür (mobil).
  final QrScanner? qrScanner;

  void _openAdd(BuildContext context, {String? host, int? port}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AddDeviceScreen(
            qrScanner: qrScanner,
            initialHost: host,
            initialPort: port,
          ),
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final paired = ref.watch(pairedAgentsProvider).value ?? const [];
    final discovered = ref.watch(discoveredAgentsProvider);
    final theme = Theme.of(context);

    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.devicesTitle),
        actions: [
          PopupMenuButton<void>(
            tooltip: l10n.menuTooltip,
            itemBuilder: (_) => [
              PopupMenuItem(
                onTap: () => showClientNameDialog(context),
                child: Text(l10n.clientNameMenu),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: l10n.addDevice,
        onPressed: () => _openAdd(context),
        child: const Icon(Icons.add),
      ),
      body: paired.isEmpty && discovered.isEmpty
          ? Center(child: Text(l10n.devicesEmpty))
          : ListView(
              children: [
                if (paired.isNotEmpty) ...[
                  header(l10n.pairedSection),
                  for (final a in paired)
                    ListTile(
                      leading: const Icon(Icons.computer),
                      title: Text(a.name),
                      subtitle: Text('${a.host}:${a.port}'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => DevicePanelScreen(agent: a),
                        ),
                      ),
                    ),
                ] else
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(l10n.devicesEmpty),
                  ),
                if (discovered.isNotEmpty) ...[
                  header(l10n.discoveredSection),
                  for (final d in discovered)
                    ListTile(
                      leading: const Icon(Icons.wifi_find),
                      title: Text(d.name),
                      subtitle: Text('${d.host}:${d.port}'),
                      onTap: () =>
                          _openAdd(context, host: d.host, port: d.port),
                    ),
                ],
              ],
            ),
    );
  }
}
