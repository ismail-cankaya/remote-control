import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../help/help_here.dart';
import '../../state/device_lock.dart';
import '../../state/pc_alerts.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/admin_mode.dart';
import '../../widgets/function_gate.dart';
import '../../widgets/motion.dart';
import '../../widgets/page_frame.dart';
import '../../widgets/settings_group.dart';
import '../error_text.dart';
import '../panel/panel_common.dart';
import 'pc_alert_settings.dart';

/// Kilidin tek satırlık durumu.
String lockStateText(RcLocalizations l10n, DeviceLock l) => switch (l.state) {
  LockPhase.off => l10n.lockOff,
  LockPhase.pending => l10n.lockWaiting,
  LockPhase.on when l.mine && l.asking => l10n.lockAskingRow,
  LockPhase.on when l.phone => l10n.lockOnPhone,
  LockPhase.on => l10n.lockOnFor(l.lockedNames),
};

String lockFunctionName(RcLocalizations l10n, LockFunction f) => switch (f) {
  LockFunction.screen => l10n.panelScreenTab,
  LockFunction.files => l10n.panelFilesTab,
  LockFunction.messages => l10n.sectionMessages,
  LockFunction.camera => l10n.sectionCamera,
  LockFunction.audio => l10n.sectionAudio,
  LockFunction.power => l10n.powerSection,
  LockFunction.app => l10n.lockWholeApp,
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
    if (l.phone) {
      final open = l.permit > Duration.zero;
      return SettingsGroup(
        children: [
          ActionRow(
            title: l10n.lockTitle,
            subtitle: open
                ? l10n.lockPermitLeft(adminModeLeft(l10n, l.permit))
                : l10n.lockLocalPhone(l.manager),
            label: l10n.lockOpen,
            onPressed: open ? null : () => openLocalLock(context, l.manager),
          ),
        ],
      );
    }
    return SettingsGroup(
      children: [
        ActionRow(
          title: l10n.lockTitle,
          subtitle: l.permit > Duration.zero
              ? l10n.lockPermitLeft(adminModeLeft(l10n, l.permit))
              : l10n.lockLocalNote(l.manager, l.lockedNames),
          label: l10n.lockRemove,
          // İzin kilidi kaldırmaya yetmez.
          onPressed: l.permit > Duration.zero
              ? null
              : () => _remove(context, ref),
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
  Set<LockFunction> _functions = const {};
  bool _busy = false;
  bool _cancelled = false;
  String? _code; // yeni alınan kurtarma kodu, yazılana dek

  late final _lock = deviceLockProvider(widget.agent.deviceId);

  Future<void> _newCode(bool renew) async {
    final l10n = RcLocalizations.of(context);
    if (renew &&
        !await confirmDialog(
          context,
          title: l10n.lockCodeRenewAsk,
          body: l10n.lockCodeRenewBody,
          confirmLabel: l10n.lockCodeRenew,
          cancelLabel: l10n.back,
        )) {
      return;
    }
    await _run((n) async {
      final code = await n.code();
      if (mounted) setState(() => _code = code);
    });
  }

  Future<void> _addManager(DeviceLock l) async {
    final l10n = RcLocalizations.of(context);
    final id = await showRcDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(l10n.lockManagerAdd),
        children: [
          for (final d in l.devices)
            SimpleDialogOption(
              onPressed: () => Navigator.of(c).pop(d.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(d.name),
              ),
            ),
        ],
      ),
    );
    if (id != null) await _run((n) => n.manager(id, true));
  }

  Future<void> _dropManager(LockDevice d) async {
    final l10n = RcLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      title: l10n.lockManagerRemove(d.name),
      confirmLabel: l10n.removeAction,
      cancelLabel: l10n.back,
    );
    if (ok) await _run((n) => n.manager(d.id, false));
  }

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
      appBar: AppBar(title: HelpTitle(l10n.lockTitle, topic: 'settings-lock')),
      body: l == null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(l10n.lockUnavailable),
                  const HelpLinkButton('unreachable'),
                ],
              ),
            )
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
        note(
          l10n.lockWaiting,
          l.phone
              ? l10n.lockWaitingPhone(widget.agent.name)
              : l10n.lockWaitingBody(widget.agent.name),
        ),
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
      return [
        note(
          l10n.lockManagedBy(l.manager),
          l.phone ? l10n.lockManagedByPhone : l10n.lockManagedByBody,
        ),
      ];
    }
    if (l.accounts.isEmpty && !l.phone) {
      return [note(l10n.lockNoAccount, l10n.lockNoAccountBody)];
    }
    final picked = mine ? l.lockedSids : _picked ?? _suggested(l);
    if (_code case final code? when mine) {
      return [
        note(l10n.lockCodeWrite, l10n.lockCodeWriteBody),
        SettingsGroup(
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: SelectableText(
                  '${code.substring(0, 4)} ${code.substring(4, 8)} ${code.substring(8)}',
                  style: text.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ],
        ),
        FilledButton(
          onPressed: () => setState(() => _code = null),
          child: Text(l10n.lockCodeDone),
        ),
      ];
    }
    // 7.4.1 ve öncesi yönetenleri bildirmez.
    final manage = mine && l.managers.isNotEmpty;
    final body = l.phone ? l10n.lockBodyPhone : l10n.lockBody;
    return [
      if (manage && l.asking)
        SettingsGroup(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.lockAsking(widget.agent.name),
                    style: text.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        onPressed: _busy
                            ? null
                            : () => _run((n) => n.permit(true)),
                        child: Text(l10n.lockPermit),
                      ),
                      OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => _run((n) => n.permit(false)),
                        child: Text(l10n.reject),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      if (mine)
        note(lockStateText(l10n, l), body)
      else
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
          child: Text(body, style: text.bodyMedium),
        ),
      if (l.managerGone)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
          child: Text(l10n.lockManagerGone(l.manager), style: muted),
        ),
      if (!l.phone)
        SettingsGroup(
          title: l10n.lockAccounts,
          children: [
            for (final a in l.accounts)
              CheckboxListTile(
                title: Text(a.name),
                subtitle: a.own ? Text(l10n.lockOwnHint) : null,
                value: picked.contains(a.sid),
                // Son hesabın işareti kalkmaz; onun yerine kilit kaldırılır.
                onChanged:
                    _busy || (picked.length == 1 && picked.contains(a.sid))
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
      if (l.functions case final locked?)
        SettingsGroup(
          title: l10n.lockFunctions,
          children: [
            for (final f in [
              if (l.known.contains(LockFunction.app)) LockFunction.app,
              if (!(mine ? locked : _functions).contains(LockFunction.app))
                for (final f in LockFunction.values)
                  if (f != LockFunction.app && l.known.contains(f)) f,
            ])
              SwitchListTile(
                title: Text(lockFunctionName(l10n, f)),
                subtitle: f == LockFunction.app
                    ? Text(l10n.lockWholeAppHint)
                    : null,
                value: (mine ? locked : _functions).contains(f),
                onChanged: _busy
                    ? null
                    : (on) {
                        final next = {...mine ? locked : _functions};
                        on ? next.add(f) : next.remove(f);
                        if (mine) {
                          _run((n) => n.set(picked, functions: next));
                        } else {
                          setState(() => _functions = next);
                        }
                      },
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Text(
                (mine ? locked : _functions).contains(LockFunction.app)
                    ? l10n.lockWholeAppNote
                    : l10n.lockFunctionsHint,
                style: muted,
              ),
            ),
          ],
        ),
      if (manage)
        SettingsGroup(
          children: [
            if (l.permit > Duration.zero)
              ActionRow(
                title: l10n.lockPermitLeft(adminModeLeft(l10n, l.permit)),
                label: l10n.lockPermitEnd,
                onPressed: _busy ? null : () => _run((n) => n.permit(false)),
              )
            else if (l.effective && !l.asking)
              ActionRow(
                title: l10n.lockPermit,
                subtitle: l10n.lockPermitHint,
                label: l10n.lockPermit,
                onPressed: _busy ? null : () => _run((n) => n.permit(true)),
              ),
            ActionRow(
              title: l10n.lockCode,
              subtitle: l.recovery ? l10n.lockCodeSaved : l10n.lockCodeMissing,
              label: l.recovery ? l10n.lockCodeRenew : l10n.lockCodeGet,
              onPressed: _busy ? null : () => _newCode(l.recovery),
            ),
          ],
        ),
      if (manage)
        SettingsGroup(
          title: l10n.lockManagers,
          children: [
            for (final m in l.managers)
              ListTile(
                title: Text(m.name),
                subtitle: m.self ? Text(l10n.lockManagerSelf) : null,
                trailing: m.self
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        tooltip: l10n.removeAction,
                        onPressed: _busy ? null : () => _dropManager(m),
                      ),
              ),
            NavRow(
              icon: Icons.add,
              title: l10n.lockManagerAdd,
              subtitle: l.devices.isEmpty
                  ? l10n.lockManagerNone
                  : l10n.lockManagerAddHint,
              onTap: _busy || l.devices.isEmpty ? null : () => _addManager(l),
            ),
          ],
        ),
      if (l.phone)
        note(
          l10n.lockPhoneLimits,
          ref.watch(pcAlertsProvider) == null
              ? l10n.lockPhoneLimitsBody
              : '${l10n.lockPhoneLimitsBody} ${l10n.lockPhoneLost}',
        ),
      if (!l.phone && !l.accounts.any((a) => a.own))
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
                  _run(
                    (n) => n.set(
                      picked,
                      functions: l.functions == null ? null : _functions,
                    ),
                  );
                  // İzin isteği gelince telefon haber versin.
                  if (ref.read(pcAlertsProvider) != null) {
                    unawaited(
                      setPcAlert(
                        context,
                        ref,
                        widget.agent,
                        PcAlertKind.lock,
                        true,
                      ),
                    );
                  }
                },
          child: Text(l10n.lockAsk),
        ),
    ];
  }
}
