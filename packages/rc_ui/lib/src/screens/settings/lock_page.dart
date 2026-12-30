import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/device_lock.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/admin_mode.dart';
import '../../widgets/page_frame.dart';
import '../../widgets/settings_group.dart';
import '../error_text.dart';
import '../panel/panel_common.dart';

/// Kilidin tek satırlık durumu.
String lockStateText(RcLocalizations l10n, DeviceLock l) => switch (l.state) {
  LockPhase.off => l10n.lockOff,
  LockPhase.pending => l10n.lockWaiting,
  LockPhase.on => l10n.lockOnFor(l.lockedNames),
};

/// Eşleşmiş bilgisayarın ayarlarındaki "Ayar kilidi" satırı; desteklenmiyorsa yer kaplamaz.
class LockRow extends ConsumerWidget {
  const LockRow(this.agent, {super.key});
  final PairedAgent agent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(deviceLockProvider(agent.deviceId)).value;
    if (l == null) return const SizedBox.shrink();
    final l10n = RcLocalizations.of(context);
    return SettingsGroup(
      children: [
        NavRow(
          icon: Icons.lock_outline,
          title: l10n.lockTitle,
          subtitle: lockStateText(l10n, l),
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => LockPage(agent))),
        ),
      ],
    );
  }
}

/// Bu bilgisayarın ayarlarının başındaki not: kim kilitledi ve kilidi kaldırma.
class LocalLockNote extends ConsumerWidget {
  const LocalLockNote({super.key});

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final l10n = RcLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final n = ref.read(deviceLockProvider(null).notifier);
    try {
      await withLocalElevation(context, n.remove, title: l10n.lockRemove);
    } catch (e) {
      messenger?.showSnackBar(
        SnackBar(content: Text(describeActionError(l10n, e))),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(deviceLockProvider(null)).value;
    if (l == null || l.state != LockPhase.on) return const SizedBox.shrink();
    final l10n = RcLocalizations.of(context);
    return SettingsGroup(
      children: [
        ActionRow(
          title: l10n.lockTitle,
          subtitle: l10n.lockLocalNote(l.manager, l.lockedNames),
          label: l10n.lockRemove,
          onPressed: () => _remove(context, ref),
        ),
      ],
    );
  }
}

/// Eşleşmiş bilgisayarın ayarlarını kilitleme (ADR-0105).
class LockPage extends ConsumerStatefulWidget {
  const LockPage(this.agent, {super.key});
  final PairedAgent agent;

  @override
  ConsumerState<LockPage> createState() => _LockPageState();
}

class _LockPageState extends ConsumerState<LockPage> {
  Set<String>? _picked;
  bool _busy = false;
  bool _cancelled = false;

  late final _lock = deviceLockProvider(widget.agent.deviceId);

  Future<void> _run(Future<void> Function(DeviceLockNotifier n) f) async {
    if (_busy) return;
    setState(() => _busy = true);
    final l10n = RcLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await f(ref.read(_lock.notifier));
    } catch (e) {
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            e is RcRemoteException && e.reason == 'locked'
                ? l10n.lockOther
                : describeActionError(l10n, e),
          ),
        ),
      );
    }
    if (mounted) setState(() => _busy = false);
  }

  void _changed(DeviceLock? was, DeviceLock? now) {
    if (was?.state == LockPhase.pending &&
        was!.mine &&
        now?.state == LockPhase.off &&
        !_cancelled) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(RcLocalizations.of(context).lockDenied)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    ref.listen(_lock, (a, b) {
      if (!b.isLoading) _changed(a?.value, b.value);
    });
    final l = ref.watch(_lock).value;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.lockTitle)),
      body: l == null
          ? Center(child: Text(l10n.lockUnavailable))
          : ListView(
              padding: EdgeInsets.fromLTRB(
                p,
                12,
                p,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              children: _body(l10n, l),
            ),
    );
  }

  /// Standart hesaplar seçili gelir; yoksa verilen hesap.
  Set<String> _suggested(DeviceLock l) {
    final always = {
      for (final a in l.accounts)
        if (!a.own) a.sid,
    };
    return always.isEmpty ? {for (final a in l.accounts) a.sid} : always;
  }

  List<Widget> _body(RcLocalizations l10n, DeviceLock l) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: RcColors.of(context).muted);
    Widget note(String title, String body) => SettingsGroup(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: text.titleMedium),
              const SizedBox(height: 6),
              Text(body, style: muted),
            ],
          ),
        ),
      ],
    );

    if (l.state == LockPhase.pending) {
      if (!l.mine) return [note(l10n.lockWaiting, l10n.lockOther)];
      return [
        note(l10n.lockWaiting, l10n.lockWaitingBody(widget.agent.name)),
        OutlinedButton(
          onPressed: _busy
              ? null
              : () => _run((n) {
                  _cancelled = true;
                  return n.cancel();
                }),
          child: Text(l10n.cancel),
        ),
      ];
    }
    final mine = l.state == LockPhase.on && l.mine;
    if (l.state == LockPhase.on && !mine && !l.managerGone) {
      return [note(l10n.lockManagedBy(l.manager), l10n.lockManagedByBody)];
    }
    if (l.accounts.isEmpty) {
      return [note(l10n.lockNoAccount, l10n.lockNoAccountBody)];
    }
    final picked = mine ? l.lockedSids : _picked ?? _suggested(l);
    return [
      if (mine)
        note(l10n.lockOnFor(l.lockedNames), l10n.lockBody)
      else
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
          child: Text(l10n.lockBody, style: text.bodyMedium),
        ),
      if (l.managerGone)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
          child: Text(l10n.lockManagerGone(l.manager), style: muted),
        ),
      SettingsGroup(
        title: l10n.lockAccounts,
        children: [
          for (final a in l.accounts)
            CheckboxListTile(
              title: Text(a.name),
              subtitle: a.own ? Text(l10n.lockOwnHint) : null,
              value: picked.contains(a.sid),
              // Son hesabın işareti kalkmaz; onun yerine kilit kaldırılır.
              onChanged: _busy || (picked.length == 1 && picked.contains(a.sid))
                  ? null
                  : (on) {
                      final next = {...picked};
                      on == true ? next.add(a.sid) : next.remove(a.sid);
                      if (mine) {
                        _run((n) => n.set(next));
                      } else {
                        setState(() => _picked = next);
                      }
                    },
            ),
        ],
      ),
      if (!l.accounts.any((a) => a.own))
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
          child: Text(l10n.lockOwnSetup, style: muted),
        ),
      if (l.accounts.any((a) => a.admin && picked.contains(a.sid)))
        SettingsGroup(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.lockAdminTitle, style: text.titleMedium),
                  const SizedBox(height: 6),
                  Text(l10n.lockAdminBody, style: muted),
                  const SizedBox(height: 12),
                  Text(l10n.lockAdminSteps, style: text.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      if (mine)
        OutlinedButton(
          onPressed: _busy
              ? null
              : () async {
                  final ok = await confirmDialog(
                    context,
                    title: l10n.lockRemoveAsk,
                    confirmLabel: l10n.lockRemove,
                    cancelLabel: l10n.back,
                  );
                  if (ok) await _run((n) => n.remove());
                },
          child: Text(l10n.lockRemove),
        )
      else
        FilledButton(
          onPressed: _busy
              ? null
              : () {
                  _cancelled = false;
                  _run((n) => n.set(picked));
                },
          child: Text(l10n.lockAsk),
        ),
    ];
  }
}
