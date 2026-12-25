import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../state/app_prefs.dart';
import '../state/app_update.dart';
import '../state/providers.dart';
import 'settings_group.dart';

/// Güncelleme sürerken durumun okunma aralığı.
const kUpdatePoll = Duration(seconds: 1);

String? updateProblem(RcLocalizations l, UpdateResult? r) => switch (r) {
  null || UpdateResult.missing => null,
  UpdateResult.started => l.updateStarted,
  UpdateResult.waiting => l.updateWaiting,
  UpdateResult.permission => l.updatePermission,
  UpdateResult.cancelled => l.updateCancelled,
  UpdateResult.offline => l.updateOffline,
  UpdateResult.untrusted => l.updateUntrusted,
  UpdateResult.busy => l.updateBusy,
  UpdateResult.unsupported => l.updateUnsupported,
  UpdateResult.failed => l.updateFailed,
};

/// Yeni sürüm varsa: ne geldiği ve **Kur**. [onLater] verilirse "Sonra" da görünür.
class UpdateCard extends ConsumerStatefulWidget {
  const UpdateCard({super.key, required this.info, this.onLater});
  final UpdateInfo info;
  final VoidCallback? onLater;

  @override
  ConsumerState<UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends ConsumerState<UpdateCard> {
  UpdateResult? _result;
  UpdateInfo? _progress;
  var _busy = false;
  Timer? _poll;

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final s = await ref.read(appUpdaterProvider)?.state();
    if (!mounted || !_busy) return;
    setState(() => _progress = s);
    _poll = Timer(kUpdatePoll, _refresh);
  }

  Future<void> _install() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _result = null;
      _progress = null;
    });
    _poll = Timer(kUpdatePoll, _refresh);
    UpdateResult r;
    try {
      r = await ref.read(appUpdaterProvider)!.install();
    } catch (_) {
      r = UpdateResult.failed;
    }
    _poll?.cancel();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = r;
    });
    // Yayından kalkmış ya da başka yerden kurulmuş olabilir.
    if (r == UpdateResult.missing) ref.invalidate(updateProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final lang = ref.watch(appPrefsProvider.select((p) => p.language)).name;
    final phone = ref.watch(clientDescriptionProvider).platform == 'android';
    final info = widget.info;
    final notes = info.notes[lang] ?? info.notes['tr'];
    final percent = _progress?.percent;
    final done =
        _result == UpdateResult.started || _result == UpdateResult.waiting;
    final title = l10n.updateNew(info.latest!);
    return SettingsGroup(
      children: [
        if (_busy) ...[
          SettingRow(
            title: title,
            subtitle: percent == null
                ? l10n.updatePreparing
                : l10n.updateDownloading(percent),
          ),
          LinearProgressIndicator(
            value: percent == null ? null : percent / 100,
          ),
        ] else if (done)
          SettingRow(title: title, subtitle: updateProblem(l10n, _result))
        else
          ActionRow(
            title: title,
            subtitle:
                updateProblem(l10n, _result) ??
                (info.failedTarget == info.latest
                    ? l10n.updateLastFailed(info.latest!)
                    : phone
                    ? l10n.updateHintPhone
                    : l10n.updateHintPc),
            label: _result == null ? l10n.updateInstall : l10n.updateRetry,
            onPressed: _install,
          ),
        if (notes != null && notes.isNotEmpty)
          SettingRow(title: l10n.updateNotes, subtitle: notes),
        if (widget.onLater != null && !_busy && !done)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: TextButton(
                onPressed: widget.onLater,
                child: Text(l10n.updateLater),
              ),
            ),
          ),
      ],
    );
  }
}

/// Cihazlar sayfasının başındaki haber; yeni sürüm yoksa ya da "Sonra" dendiyse boş.
class UpdateNotice extends ConsumerWidget {
  const UpdateNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(updateProvider).value;
    final latest = info?.latest;
    if (latest == null || ref.watch(updateSnoozeProvider) == latest) {
      return const SizedBox.shrink();
    }
    return UpdateCard(
      info: info!,
      onLater: () => ref.read(updateSnoozeProvider.notifier).snooze(latest),
    );
  }
}

/// Ayarlar → Hakkında: elle denetleme ve kendiliğinden denetleme ayarı.
class UpdateSettings extends ConsumerWidget {
  const UpdateSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(appUpdaterProvider) == null) return const SizedBox.shrink();
    final state = ref.watch(updateProvider);
    final info = state.value;
    if (info == null && !state.isLoading && !state.hasError) {
      return const SizedBox.shrink(); // geliştirme derlemesi
    }
    final l10n = RcLocalizations.of(context);
    final auto = ref.watch(appPrefsProvider.select((p) => p.updateCheck));
    final unsupported = info?.reason == UpdateResult.unsupported;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (info?.latest != null) UpdateCard(info: info!),
        SettingsGroup(
          children: [
            ActionRow(
              title: l10n.updateGroup,
              subtitle: state.isLoading
                  ? l10n.updateChecking
                  : state.hasError
                  ? l10n.updateFailed
                  : info?.latest != null
                  ? l10n.updateNew(info!.latest!)
                  : info?.reason == UpdateResult.missing
                  ? l10n.updateNoRelease
                  : updateProblem(l10n, info?.reason) ??
                        ((info?.checked ?? false) ? l10n.updateNone : null),
              label: l10n.updateCheckNow,
              onPressed: state.isLoading || unsupported
                  ? null
                  : ref.read(updateProvider.notifier).check,
            ),
            if (!unsupported)
              SwitchRow(
                title: l10n.updateAuto,
                subtitle: l10n.updateAutoHint,
                value: auto,
                onChanged: (v) => saveSetting(
                  context,
                  () => ref
                      .read(appPrefsProvider.notifier)
                      .change((p) => p.copyWith(updateCheck: v)),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
