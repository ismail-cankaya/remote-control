import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/rc_localizations.dart';
import '../../help/help_here.dart';
import '../../state/app_prefs.dart';
import '../../state/photo_backup.dart';
import '../../state/providers.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/page_frame.dart';
import '../../widgets/rc_box.dart';
import '../error_text.dart';
import '../panel/format.dart';
import '../panel/mobile_data.dart';
import '../panel/panel_common.dart';
import '../settings/look_settings.dart' show savePref;
import 'folder_picker.dart';

/// Bir seferde okunan fotoğraf sayısı.
const kPhotoPage = 120;

/// **Fotoğraf yedeği** bölümü (telefonda): seçilen ya da yedeklenmemiş bütün fotoğraf ve videolar
/// bilgisayardaki klasöre kopyalanır; hiçbir şey silinmez (ADR-0049).
class PhotoBackupPage extends ConsumerStatefulWidget {
  const PhotoBackupPage({super.key, required this.deviceId});
  final String deviceId;

  @override
  ConsumerState<PhotoBackupPage> createState() => _PhotoBackupPageState();
}

class _PhotoBackupPageState extends ConsumerState<PhotoBackupPage> {
  final _photos = <PhotoItem>[];
  final _selected = <int>{};
  var _loading = false;

  /// Liste baştan okununca artar; eski listenin geç gelen sayfası atılır.
  var _round = 0;
  var _end = false;

  String get _id => widget.deviceId;
  PhotoBackup get _backup => ref.read(photoBackupProvider)!;

  /// Sayım bitince (ilk açılış, yedek sonrası) liste baştan okunur.
  void _reload() {
    _photos.clear();
    _end = false;
    _loading = false;
    _round++;
    unawaited(_more());
  }

  Future<void> _more() async {
    if (_loading || _end) return;
    _loading = true;
    final round = _round;
    try {
      final next = await _backup.page(_id, _photos.length, kPhotoPage);
      if (!mounted || round != _round) return;
      setState(() {
        _photos.addAll(next);
        _end = next.length < kPhotoPage;
      });
    } on Exception {
      if (round == _round) _end = true; // sayım hatası sayfada yazar
    } finally {
      if (round == _round) _loading = false;
    }
  }

  Future<void> _ask() async {
    final ok = await _backup.ask();
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(RcLocalizations.of(context).backupNoAccess)),
      );
    }
    ref.invalidate(photoScanProvider(_id));
  }

  bool get _videos => ref.read(appPrefsProvider).backupVideos;

  /// Videoları açar/kapatır; açarken okuma izni istenir. Otomatik yedek de izler.
  Future<void> _setVideos(bool on) async {
    if (on) await _backup.ask(videos: true);
    if (!mounted) return;
    final saved = await savePref(
      context,
      ref,
      (p) => p.copyWith(backupVideos: on),
    );
    if (!saved || !mounted) return;
    final auto = ref.read(autoBackupProvider(_id)).value;
    if (auto != null) await _setAuto(allFolders: auto.allFolders);
  }

  Future<void> _start({bool resume = false}) async {
    if (await askMobileData(context, ref) == null || !mounted) return;
    await runAction(context, () async {
      final folder = await ref.read(backupFolderProvider(_id).future);
      final agent = ref.read(pairedAgentProvider(_id));
      if (agent == null) return;
      await _backup.start(
        agent,
        folder,
        ids: _selected.isEmpty ? null : _selected.toList(),
        videos: _videos,
        resume: resume,
      );
      if (mounted) setState(_selected.clear);
    });
  }

  Future<void> _pickFolder() async {
    final f = await pickRemoteFolder(context, _id);
    if (f == null || !mounted) return;
    savePref(
      context,
      ref,
      (p) => p.copyWith(backupFolders: {...p.backupFolders, _id: f}),
    );
    final auto = ref.read(autoBackupProvider(_id)).value;
    if (auto != null) {
      unawaited(_setAuto(allFolders: auto.allFolders, folder: f));
    }
  }

  /// Otomatik yedeği açar ya da ayarını değiştirir; bütün fotoğraflara izin gerekir.
  Future<void> _setAuto({required bool allFolders, String? folder}) async {
    await runAction(context, () async {
      final String to =
          folder ?? await ref.read(backupFolderProvider(_id).future);
      final agent = ref.read(pairedAgentProvider(_id));
      if (agent == null) return;
      Future<String?> set() =>
          _backup.setAuto(agent, to, allFolders: allFolders, videos: _videos);
      var error = await set();
      if (error == 'access') {
        await _backup.ask(videos: _videos);
        error = await set();
      }
      if (!mounted) return;
      ref.invalidate(autoBackupProvider(_id));
      if (error == null) return;
      final l10n = RcLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(switch (error) {
            'access' => l10n.autoBackupAccess,
            'wifi' => l10n.autoBackupWifi,
            _ => l10n.autoBackupAway,
          }),
        ),
      );
    });
  }

  Future<void> _autoOff() => runAction(context, () async {
    await _backup.autoOff(_id);
    if (mounted) ref.invalidate(autoBackupProvider(_id));
  });

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    final scan = ref.watch(photoScanProvider(_id));
    ref.listen(photoScanProvider(_id), (_, next) {
      if (next is AsyncData && next.value != null && !next.isLoading) _reload();
    }, onError: (_, _) {});
    ref.listen(backupStatusProvider, (prev, next) {
      if (next.value?.finished == true && prev?.value?.finished == false) {
        ref.invalidate(photoScanProvider(_id));
      }
    });
    final status = ref.watch(backupStatusProvider).value;
    final running = status != null && !status.finished;
    final counts = scan.value;

    Widget message(String text, {String? action, VoidCallback? onAction}) =>
        Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(text, textAlign: TextAlign.center),
                if (action != null) ...[
                  const SizedBox(height: 16),
                  FilledButton(onPressed: onAction, child: Text(action)),
                ],
              ],
            ),
          ),
        );

    if (scan.hasError && !scan.isLoading) {
      return message(
        l10n.backupReadFailed,
        action: l10n.retry,
        onAction: () => ref.invalidate(photoScanProvider(_id)),
      );
    }
    if (!scan.hasValue) return const Center(child: CircularProgressIndicator());
    if (counts == null) {
      return message(
        l10n.backupPermission,
        action: l10n.backupAllow,
        onAction: _ask,
      );
    }
    final (:total, :missing, :pending) = counts;
    final videos = ref.watch(appPrefsProvider.select((p) => p.backupVideos));
    final folder = ref.watch(backupFolderProvider(_id));
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.extentAfter < 800) unawaited(_more());
        return false;
      },
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: p),
            sliver: SliverList.list(
              children: [
                RcBox(
                  title: missing == 0
                      ? l10n.backupAllDone
                      : l10n.backupMissing(missing),
                  subtitle: videos
                      ? l10n.backupTotalVideos(total)
                      : l10n.backupTotal(total),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              switch (folder) {
                                AsyncValue(:final value?) => l10n.backupFolder(
                                  value,
                                ),
                                AsyncError(:final error) => describeError(
                                  l10n,
                                  error,
                                ),
                                _ => '',
                              },
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: RcColors.of(context).muted),
                            ),
                          ),
                          TextButton(
                            onPressed: running ? null : _pickFolder,
                            child: Text(l10n.change),
                          ),
                        ],
                      ),
                      if (status != null && (running || status.deviceId == _id))
                        BackupStatusView(status: status),
                      const SizedBox(height: 8),
                      if (running)
                        OutlinedButton(
                          onPressed: () => unawaited(_backup.cancel()),
                          child: Text(l10n.backupStop),
                        )
                      else ...[
                        if (pending > 0) ...[
                          FilledButton.tonal(
                            onPressed: folder.hasValue
                                ? () => _start(resume: true)
                                : null,
                            child: Text(l10n.backupResume(pending)),
                          ),
                          const SizedBox(height: 8),
                        ],
                        FilledButton(
                          onPressed:
                              _selected.isEmpty && missing == 0 ||
                                  !folder.hasValue
                              ? null
                              : () => _start(),
                          child: Text(
                            _selected.isEmpty
                                ? l10n.backupStartAll
                                : l10n.backupStartSelected(_selected.length),
                          ),
                        ),
                      ],
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(l10n.backupVideos),
                        value: videos,
                        onChanged: running ? null : _setVideos,
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => BackupHistoryPage(deviceId: _id),
                            ),
                          ),
                          icon: const Icon(Icons.history),
                          label: Text(l10n.backupHistory),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                AutoBackupBox(
                  state: ref.watch(autoBackupProvider(_id)).value,
                  onChanged: !folder.hasValue
                      ? null
                      : (on) => on ? _setAuto(allFolders: false) : _autoOff(),
                  onAllFolders: (v) => _setAuto(allFolders: v),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(p, 0, p, 24),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 120,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
              ),
              itemCount: _photos.length,
              itemBuilder: (_, i) {
                final photo = _photos[i];
                return PhotoTile(
                  key: ValueKey(photo.id),
                  photo: photo,
                  selected: _selected.contains(photo.id),
                  onTap: running
                      ? null
                      : () => setState(() {
                          if (!_selected.remove(photo.id)) {
                            _selected.add(photo.id);
                          }
                        }),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Süren ya da biten yedeğin durumu.
class BackupStatusView extends StatelessWidget {
  const BackupStatusView({super.key, required this.status});
  final BackupStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final s = status;
    final finished = s.done + s.failed;
    final text = !s.finished
        ? l10n.backupRunning(finished, s.total)
        : switch (s.error) {
            null when s.failed > 0 => l10n.backupPartly(s.done, s.failed),
            null => l10n.backupDone(s.done),
            'cancelled' => l10n.backupCancelled(s.done),
            'unpaired' => l10n.backupUnpaired,
            'forbidden' || 'folder' => l10n.backupBadFolder,
            'no_space' => l10n.backupNoSpace,
            _ => l10n.backupNoConnection(s.done),
          };
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(text),
          if (!s.finished) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: s.total == 0
                  ? null
                  : ((finished + s.fraction) / s.total).clamp(0, 1).toDouble(),
            ),
          ],
        ],
      ),
    );
  }
}

/// Ev ağında kendiliğinden yedekleme ayarı ve son sonucu.
class AutoBackupBox extends StatelessWidget {
  const AutoBackupBox({
    super.key,
    required this.state,
    required this.onChanged,
    required this.onAllFolders,
  });
  final AutoBackupState? state;
  final ValueChanged<bool>? onChanged;
  final ValueChanged<bool> onAllFolders;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final s = state;
    final last = switch (s) {
      AutoBackupState(lastAt: final at?) => switch (s.lastError) {
        null => l10n.autoBackupLast(
          DateFormat('dd.MM.yyyy HH:mm').format(at),
          s.lastDone,
        ),
        'access' => l10n.autoBackupAccess,
        'unpaired' => l10n.backupUnpaired,
        'forbidden' || 'folder' => l10n.backupBadFolder,
        'no_space' => l10n.backupNoSpace,
        _ => l10n.autoBackupUnfinished(
          DateFormat('dd.MM.yyyy HH:mm').format(at),
        ),
      },
      _ => null,
    };
    return RcBox(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            title: Text(l10n.autoBackupTitle),
            subtitle: Text(l10n.autoBackupSubtitle),
            value: s != null,
            onChanged: onChanged,
          ),
          if (s != null)
            SwitchListTile(
              title: Text(l10n.autoBackupAllFolders),
              subtitle: Text(l10n.autoBackupAllFoldersSubtitle),
              value: s.allFolders,
              onChanged: onAllFolders,
            ),
          if (last != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                last,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: RcColors.of(context).muted),
              ),
            ),
        ],
      ),
    );
  }
}

/// Küçük resim; seçilince çerçeve ve onay, yedeklenmişse bulut işareti.
class PhotoTile extends ConsumerWidget {
  const PhotoTile({
    super.key,
    required this.photo,
    required this.selected,
    required this.onTap,
  });
  final PhotoItem photo;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final image = ref.watch(photoThumbnailProvider((photo.id, photo.video)));
    Widget badge(IconData icon) => Container(
      margin: const EdgeInsets.all(4),
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
      child: Icon(icon, size: 16, color: scheme.onPrimary),
    );
    return Semantics(
      label: photo.done ? l10n.photoBackedUp(photo.name) : photo.name,
      button: true,
      selected: selected,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: c.raised,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: selected
              ? BorderSide(color: scheme.primary, width: 3)
              : BorderSide.none,
        ),
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              switch (image) {
                AsyncValue(:final value?) => Ink.image(
                  image: MemoryImage(value),
                  fit: BoxFit.cover,
                ),
                AsyncLoading() => const SizedBox.shrink(),
                _ => Icon(Icons.broken_image_outlined, color: c.muted),
              },
              if (photo.video)
                Align(
                  alignment: Alignment.bottomLeft,
                  child: badge(Icons.videocam_outlined),
                ),
              if (selected)
                Align(alignment: Alignment.topRight, child: badge(Icons.check)),
              if (photo.done)
                Align(
                  alignment: Alignment.bottomRight,
                  child: badge(Icons.cloud_done_outlined),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bu bilgisayara kopyalananlar, güne göre.
class BackupHistoryPage extends ConsumerWidget {
  const BackupHistoryPage({super.key, required this.deviceId});
  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final day = DateFormat('dd.MM.yyyy');
    final time = DateFormat('HH:mm');
    return Scaffold(
      appBar: AppBar(
        title: HelpTitle(l10n.backupHistory, topic: 'photo-backup'),
      ),
      body: switch (ref.watch(backupHistoryProvider(deviceId))) {
        AsyncValue(value: []) => Center(child: Text(l10n.backupHistoryEmpty)),
        AsyncValue(:final value?) => ListView.builder(
          itemCount: value.length,
          itemBuilder: (_, i) {
            final r = value[i];
            final date = day.format(r.at);
            final tile = ListTile(
              title: Text(r.name),
              subtitle: Text('${formatBytes(r.size)} · ${r.path}'),
              trailing: Text(time.format(r.at)),
            );
            if (i > 0 && day.format(value[i - 1].at) == date) return tile;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Text(
                    date,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                tile,
              ],
            );
          },
        ),
        AsyncError() => Center(child: Text(l10n.backupReadFailed)),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}
