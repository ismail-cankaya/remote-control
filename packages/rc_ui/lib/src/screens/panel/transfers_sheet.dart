import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/folder_download.dart';
import '../../state/transfers.dart';
import '../error_text.dart';
import 'format.dart';
import 'mobile_data.dart';

/// Cihazın aktarım listesini alt sayfada açar.
Future<void> showTransfersSheet(BuildContext context, String deviceId) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => TransfersSheet(deviceId: deviceId),
    );

/// Aktarımlar: durum, ilerleme ve duruma göre eylemler.
class TransfersSheet extends ConsumerWidget {
  const TransfersSheet({super.key, required this.deviceId});
  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final items = [
      for (final t in ref.watch(transfersProvider))
        if (t.deviceId == deviceId) t,
    ];
    final n = ref.read(transfersProvider.notifier);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.transfersTitle,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (items.any((t) => t.status == TransferStatus.done))
                    TextButton(
                      onPressed: n.clearFinished,
                      child: Text(l10n.transfersClear),
                    ),
                ],
              ),
            ),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(l10n.transfersEmpty),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [for (final t in items) TransferRow(t)],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Tek aktarım: ad, durum, ilerleme ve eylemler. [deviceName] verilirse satırda yazılır
/// (bütün cihazların aktarımlarını gösteren sayfa).
class TransferRow extends ConsumerWidget {
  const TransferRow(this.item, {super.key, this.deviceName});
  final TransferItem item;
  final String? deviceName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final n = ref.read(transfersProvider.notifier);
    final t = item;
    final status = switch (t.status) {
      TransferStatus.queued => l10n.transferQueued,
      TransferStatus.running => l10n.transferRunning,
      TransferStatus.paused => l10n.transferPaused,
      TransferStatus.done => l10n.transferDone,
      TransferStatus.failed => l10n.transferFailed,
    };
    final total = t.total;
    final folder = t.folder;
    final details = <String>[
      ?deviceName,
      status,
      if (folder != null)
        if (folder.files case final files?)
          l10n.transferFolderFiles(folder.next, files.length)
        else if (t.status == TransferStatus.running)
          l10n.transferListing,
      if (folder != null && folder.skipped > 0)
        l10n.transferFolderSkipped(folder.skipped),
      if (total != null && t.status != TransferStatus.done)
        l10n.transferProgress(formatBytes(t.transferred), formatBytes(total)),
      if (t.conflict)
        l10n.transferConflict
      else if (t.error case FolderTooBig(:final max))
        l10n.transferFolderTooBig('$max')
      else if (t.error case FolderListCut(:final folder))
        l10n.transferFolderListCut(folder)
      else if (t.status == TransferStatus.failed && t.error != null)
        describeActionError(l10n, t.error!),
      if (t.error is MobileDataHold) l10n.transferOnMobile,
      if (t.restarted) l10n.transferRestarted,
      if (t.savedPath != null) l10n.transferSavedTo(t.savedPath!),
    ];
    final showBar =
        t.status == TransferStatus.running || t.status == TransferStatus.paused;
    Widget action(String label, VoidCallback f) =>
        TextButton(onPressed: f, child: Text(label));
    Future<void> ask(void Function(bool mobileOk) go) async {
      final mobile = await askMobileData(context, ref);
      if (mobile != null) go(mobile);
    }

    final actions = switch (t.status) {
      TransferStatus.queued ||
      TransferStatus.running => [action(l10n.cancel, () => n.cancel(t.id))],
      TransferStatus.paused => [
        action(
          l10n.transferResume,
          () => ask((m) => n.resume(t.id, mobileOk: m)),
        ),
        action(l10n.transferRemove, () => n.remove(t.id)),
      ],
      TransferStatus.failed when t.conflict => [
        action(
          l10n.transferOverwrite,
          () => ask((m) => n.overwrite(t.id, mobileOk: m)),
        ),
        action(l10n.transferSkip, () => n.remove(t.id)),
      ],
      TransferStatus.failed => [
        action(
          l10n.transferRetry,
          () => ask((m) => n.resume(t.id, mobileOk: m)),
        ),
        action(l10n.transferRemove, () => n.remove(t.id)),
      ],
      TransferStatus.done => <Widget>[],
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            dense: true,
            leading: Icon(
              folder != null
                  ? Icons.folder_outlined
                  : t.isDownload
                  ? Icons.download_outlined
                  : Icons.upload_outlined,
            ),
            title: Text(t.name),
            subtitle: Text(details.join(' · ')),
          ),
          if (showBar)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: LinearProgressIndicator(
                // Toplam bilinmiyorsa yalnız sürerken belirsiz çubuk.
                value: total != null && total > 0
                    ? (t.transferred / total).clamp(0.0, 1.0)
                    : (t.status == TransferStatus.paused ? 0 : null),
              ),
            ),
          if (actions.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(children: actions),
            ),
        ],
      ),
    );
  }
}
