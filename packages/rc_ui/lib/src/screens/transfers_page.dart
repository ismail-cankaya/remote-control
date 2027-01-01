import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../state/providers.dart';
import '../state/transfers.dart';
import '../widgets/page_frame.dart';
import 'files_switch.dart';
import 'panel/transfers_sheet.dart';

/// Dosyalar'ın ikinci görünümü: bütün cihazların aktarımları tek listede, en yenisi üstte.
class TransfersPage extends ConsumerWidget {
  const TransfersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final items = ref.watch(transfersProvider).reversed.toList();
    final names = {
      for (final a in ref.watch(pairedAgentsProvider).value ?? const [])
        a.deviceId: a.displayName,
    };
    final p = pagePadding(context);
    return PageFrame(
      title: l10n.panelFilesTab,
      help: 'watch-transfers',
      actions: [
        if (items.any((t) => t.status == TransferStatus.done))
          TextButton(
            onPressed: ref.read(transfersProvider.notifier).clearFinished,
            child: Text(l10n.transfersClear),
          ),
      ],
      child: FilesSwitch(
        transfers: true,
        child: items.isEmpty
            ? Center(child: Text(l10n.transfersEmpty))
            : ListView(
                padding: EdgeInsets.fromLTRB(p, 0, p, 24),
                children: [
                  for (final t in items)
                    Card(
                      key: ValueKey(t.id),
                      margin: const EdgeInsets.only(bottom: 10),
                      child: TransferRow(
                        t,
                        deviceName: names[t.deviceId] ?? t.agent.displayName,
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
