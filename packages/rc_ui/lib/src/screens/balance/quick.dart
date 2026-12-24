import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/balance.dart';
import '../../state/quick_approver.dart';
import '../../widgets/admin_mode.dart';
import '../../widgets/settings_group.dart';
import 'parent_password.dart';

/// Bir hesabın telefondan hızlı işlemleri (5.6.7, ADR-0076): ara ver, devam et, süre ver. Yönetici
/// Modu açık olsa da her işlem parmak izi ya da şifre ister.
class QuickRows extends ConsumerStatefulWidget {
  const QuickRows({
    super.key,
    required this.deviceId,
    required this.account,
    required this.list,
    required this.admin,
  });
  final String deviceId;
  final BalanceAccount account;
  final BalanceList list;

  /// Şifre penceresine önceden yazılan Windows yöneticisi.
  final String admin;

  static bool shows(BalanceList list, BalanceAccount a) =>
      list.quickKey != null && (a.limited || a.kid || a.shared);

  @override
  ConsumerState<QuickRows> createState() => _QuickRowsState();
}

class _QuickRowsState extends ConsumerState<QuickRows> {
  bool _busy = false;

  Future<void> _run(BalanceQuick q, String title) async {
    setState(() => _busy = true);
    await saveSetting(context, () async {
      if (await _approve(q, title) || !mounted) return;
      await showProofDialog(
        context,
        title: title,
        windows: !(widget.list.parent?.set ?? false),
        admin: widget.admin,
        submit: (proof, account) =>
            _send((api) => api.quick(q, account: account, password: proof)),
      );
    });
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _send(Future<BalanceList> Function(BalanceApi api) f) =>
      ref.read(balanceProvider(widget.deviceId).notifier).change(f);

  /// Parmak iziyle yapar. false: şifre sorulmalı.
  Future<bool> _approve(BalanceQuick q, String title) async {
    final approver = ref.read(quickApproverProvider);
    if (approver == null || widget.list.quickKey != true) return false;
    final l10n = RcLocalizations.of(context);
    final id = widget.deviceId;
    try {
      if (!await approver.has(id)) return false;
      var done = false;
      await _send((api) async {
        final signature = await approver.sign(
          id,
          q.signedText(id, await api.quickNonce()),
          title: title,
          cancel: l10n.quickUsePassword,
        );
        if (signature == null) {
          return ref.read(balanceProvider(id)).value ?? widget.list;
        }
        done = true;
        return api.quick(q, signature: signature);
      });
      return done;
    } on QuickApproverException {
      return false; // anahtar geçersiz
    } on RcRemoteException catch (e) {
      if (e.reason == 'bad_signature') return false;
      rethrow;
    }
  }

  Future<void> _give() async {
    final l10n = RcLocalizations.of(context);
    final a = widget.account;
    final title = l10n.quickGiveTitle(a.shortName);
    final minutes = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(title),
        children: [
          for (final m in const [15, 30, 60])
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(m),
              child: Text(l10n.balanceGive(m)),
            ),
        ],
      ),
    );
    if (minutes != null && mounted) {
      await _run(BalanceQuick.give(a.sid, minutes), title);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final a = widget.account;
    return Column(
      children: [
        ActionRow(
          title: a.paused ? l10n.quickPaused : l10n.quickPause,
          subtitle: a.paused ? l10n.quickPausedHint : l10n.quickPauseHint,
          label: a.paused ? l10n.quickResume : l10n.quickPauseShort,
          onPressed: _busy
              ? null
              : () => _run(
                  BalanceQuick.pause(a.sid, !a.paused),
                  a.paused
                      ? l10n.quickResumeTitle(a.shortName)
                      : l10n.quickPauseTitle(a.shortName),
                ),
        ),
        if (a.limit != null || (a.hours?.over ?? false))
          ActionRow(
            title: l10n.quickGive,
            subtitle: l10n.quickGiveHint,
            label: l10n.quickGiveShort,
            onPressed: _busy ? null : _give,
          ),
      ],
    );
  }
}

/// Parmak iziyle onayı açan anahtar; yalnız telefonda ve ekran kilidi varsa görünür.
class QuickApproveGroup extends ConsumerStatefulWidget {
  const QuickApproveGroup({
    super.key,
    required this.deviceId,
    required this.registered,
  });
  final String deviceId;

  /// Bilgisayar bu telefonun anahtarını biliyor.
  final bool registered;

  @override
  ConsumerState<QuickApproveGroup> createState() => _QuickApproveGroupState();
}

class _QuickApproveGroupState extends ConsumerState<QuickApproveGroup> {
  bool _busy = false;

  Future<void> _set(QuickApprover approver, bool on) async {
    setState(() => _busy = true);
    final n = ref.read(balanceProvider(widget.deviceId).notifier);
    await saveSetting(context, () async {
      final key = on ? await approver.create(widget.deviceId) : '';
      if (!mounted) return;
      await withAdminMode(
        context,
        widget.deviceId,
        () => n.change((api) => api.quickKey(key)),
      );
      if (!on) await approver.delete(widget.deviceId);
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final approver = ref.watch(quickApproverProvider);
    if (approver == null ||
        ref.watch(quickApproverReadyProvider).value != true) {
      return const SizedBox.shrink();
    }
    final l10n = RcLocalizations.of(context);
    return SettingsGroup(
      title: l10n.quickTitle,
      children: [
        SwitchRow(
          title: l10n.quickFinger,
          subtitle: l10n.quickFingerHint,
          value: widget.registered,
          onChanged: _busy ? null : (on) => _set(approver, on),
        ),
      ],
    );
  }
}
