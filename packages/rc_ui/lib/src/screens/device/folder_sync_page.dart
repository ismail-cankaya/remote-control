import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/folder_sync.dart';
import '../../state/providers.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/page_frame.dart';
import '../../widgets/rc_box.dart';
import '../panel/mobile_data.dart';
import '../panel/panel_common.dart';
import 'folder_picker.dart';

/// **Klasör eşitleme** bölümü (telefonda): klasör çiftleri, son sonuçları ve ayarları (ADR-0095).
class FolderSyncPage extends ConsumerStatefulWidget {
  const FolderSyncPage({super.key, required this.deviceId});
  final String deviceId;

  @override
  ConsumerState<FolderSyncPage> createState() => _FolderSyncPageState();
}

class _FolderSyncPageState extends ConsumerState<FolderSyncPage> {
  String get _id => widget.deviceId;
  FolderSync get _sync => ref.read(folderSyncProvider)!;

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Telefondaki, sonra bilgisayardaki klasör seçilir; ilk eşitleme hemen başlar.
  Future<void> _add() async {
    final l10n = RcLocalizations.of(context);
    if (!await _sync.allowed()) {
      if (!mounted) return;
      final ok = await confirmDialog(
        context,
        title: l10n.permAllFiles,
        body: l10n.syncAccess,
        confirmLabel: l10n.backupAllow,
        cancelLabel: l10n.giveUp,
      );
      if (ok) await _sync.ask();
      return;
    }
    _say(l10n.syncPickPhone);
    final String? local;
    try {
      local = await _sync.pick();
    } on PlatformException {
      if (mounted) _say(l10n.syncUnsupported);
      return;
    }
    if (local == null || !mounted) return;
    final remote = await pickRemoteFolder(context, _id);
    final agent = ref.read(pairedAgentProvider(_id));
    if (remote == null || agent == null || !mounted) return;
    await runAction(context, () async {
      final error = await _sync.add(agent, local!, remote);
      if (!mounted) return;
      if (error != null) {
        return _say(switch (error) {
          'overlap' => l10n.syncOverlap,
          'whole' => l10n.syncWhole,
          _ => l10n.syncAccess,
        });
      }
      ref.invalidate(syncFoldersProvider(_id));
      final f = (await ref.read(syncFoldersProvider(_id).future)).lastOrNull;
      if (f != null && mounted) await _run(f);
    });
  }

  Future<void> _run(
    SyncFolder f, {
    bool mass = false,
    bool restore = false,
  }) async {
    if (await askMobileData(context, ref) == null || !mounted) return;
    await runAction(
      context,
      () => _sync.run(f.id, mass: mass, restore: restore),
    );
  }

  Future<void> _auto(SyncFolder f, bool on) => runAction(context, () async {
    final error = await _sync.setAuto(f.id, on: on);
    if (!mounted) return;
    ref.invalidate(syncFoldersProvider(_id));
    final l10n = RcLocalizations.of(context);
    if (error != null) {
      _say(error == 'wifi' ? l10n.autoBackupWifi : l10n.autoBackupAway);
    }
  });

  Future<void> _remove(SyncFolder f) async {
    final l10n = RcLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      title: l10n.syncRemoveTitle,
      body: l10n.syncRemoveBody,
      confirmLabel: l10n.syncRemove,
      cancelLabel: l10n.giveUp,
    );
    if (!ok || !mounted) return;
    await runAction(context, () => _sync.remove(f.id));
    if (mounted) ref.invalidate(syncFoldersProvider(_id));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    final folders = ref.watch(syncFoldersProvider(_id));
    final status = ref.watch(syncStatusProvider).value;
    final running = status != null && !status.finished;
    return ListView(
      padding: EdgeInsets.fromLTRB(p, 0, p, 24),
      children: [
        Text(
          l10n.syncIntro,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: RcColors.of(context).muted),
        ),
        const SizedBox(height: 16),
        for (final f in folders.value ?? const <SyncFolder>[]) ...[
          _FolderBox(
            folder: f,
            status: running && status.id == f.id ? status : null,
            busy: running,
            onRun: _run,
            onStop: () => runAction(context, _sync.cancel),
            onAuto: (on) => _auto(f, on),
            onRemove: () => _remove(f),
          ),
          const SizedBox(height: 12),
        ],
        if (folders.hasError) Text(l10n.syncErrorOther),
        FilledButton.icon(
          onPressed: running ? null : _add,
          icon: const Icon(Icons.create_new_folder_outlined),
          label: Text(l10n.syncAdd),
        ),
      ],
    );
  }
}

class _FolderBox extends StatelessWidget {
  const _FolderBox({
    required this.folder,
    required this.status,
    required this.busy,
    required this.onRun,
    required this.onStop,
    required this.onAuto,
    required this.onRemove,
  });
  final SyncFolder folder;

  /// Bu çift eşitleniyorsa.
  final SyncStatus? status;

  /// Herhangi biri eşitleniyor.
  final bool busy;
  final Future<void> Function(SyncFolder, {bool mass, bool restore}) onRun;
  final VoidCallback onStop, onRemove;
  final ValueChanged<bool> onAuto;

  static String _name(String path) =>
      path.split(RegExp(r'[\\/]')).lastWhere((x) => x.isNotEmpty);

  String _phone(String path) =>
      path.replaceFirst(RegExp(r'^/storage/(emulated/\d+/)?'), '');

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final f = folder;
    final s = status;
    final small = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: RcColors.of(context).muted);
    Widget line(String text, [TextStyle? style]) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(text, style: style ?? small),
    );
    return RcBox(
      icon: Icons.sync,
      title: _name(f.local),
      trailing: IconButton(
        tooltip: l10n.syncRemove,
        icon: const Icon(Icons.delete_outline),
        onPressed: busy ? null : onRemove,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          line(l10n.syncPhoneSide(_phone(f.local))),
          line(l10n.syncPcSide(f.remote)),
          const SizedBox(height: 8),
          if (s != null) ...[
            Text(
              s.total == 0
                  ? l10n.syncChecking
                  : l10n.syncRunning(s.done, s.total, s.name),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: s.total == 0
                  ? null
                  : ((s.done + s.fraction) / s.total).clamp(0, 1).toDouble(),
            ),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: onStop, child: Text(l10n.backupStop)),
          ] else ...[
            Text(_result(l10n)),
            if (f.conflicts > 0) line(l10n.syncConflicts(f.conflicts)),
            if (f.failed > 0) line(l10n.syncFailed(f.failed)),
            if (f.skipped > 0) line(l10n.syncSkipped(f.skipped)),
            const SizedBox(height: 8),
            if (f.error == 'mass_delete') ...[
              FilledButton(
                onPressed: busy ? null : () => onRun(f, restore: true),
                child: Text(l10n.syncAskRestore),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: busy ? null : () => onRun(f, mass: true),
                child: Text(l10n.syncAskDelete),
              ),
            ] else
              FilledButton.tonal(
                onPressed: busy ? null : () => onRun(f),
                child: Text(l10n.syncNow),
              ),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.syncAuto),
            subtitle: Text(l10n.syncAutoHint),
            value: f.auto,
            onChanged: onAuto,
          ),
        ],
      ),
    );
  }

  String _result(RcLocalizations l10n) {
    final f = folder;
    final at = f.lastAt;
    if (at == null) return l10n.syncNever;
    final when = DateFormat('dd.MM.yyyy HH:mm').format(at);
    return switch (f.error) {
      null when f.sent + f.received + f.trashed + f.conflicts + f.failed == 0 =>
        l10n.syncSame(when),
      null => l10n.syncResult(when, f.sent, f.received, f.trashed),
      'mass_delete' => l10n.syncAsk(f.ask),
      'unpaired' => l10n.backupUnpaired,
      'forbidden' => l10n.backupBadFolder,
      'folder' => l10n.syncErrorFolder,
      'local' => l10n.syncErrorLocal,
      'no_space' => l10n.backupNoSpace,
      'phone_space' => l10n.syncErrorPhoneSpace,
      'too_many' => l10n.syncErrorTooMany,
      'access' => l10n.syncAccess,
      'connection' => l10n.syncErrorConnection,
      'cancelled' => l10n.syncCancelled,
      _ => l10n.syncErrorOther,
    };
  }
}
