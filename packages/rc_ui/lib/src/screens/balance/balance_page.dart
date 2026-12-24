import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/balance.dart';
import '../../widgets/admin_mode.dart';
import '../../widgets/settings_group.dart';
import '../error_text.dart';
import '../panel/panel_common.dart';
import 'balance_text.dart';

/// Bu bilgisayarın dijital denge sayfasını açar (Ayarlar → Bu PC'ye erişim).
Future<void> openLocalBalance(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const LocalBalancePage()));

class LocalBalancePage extends StatelessWidget {
  const LocalBalancePage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(RcLocalizations.of(context).sectionBalance)),
    body: AdminModeActivity(
      deviceId: null,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: const [
          Align(
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(width: 760, child: BalanceView(deviceId: null)),
          ),
        ],
      ),
    ),
  );
}

/// Dijital denge (ADR-0068): hesapların bugünkü kullanımı ve günlük sınırı. [deviceId] null:
/// bu bilgisayar.
class BalanceView extends ConsumerWidget {
  const BalanceView({super.key, required this.deviceId});
  final String? deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final state = ref.watch(balanceProvider(deviceId));
    final accounts = state.value;
    if (accounts == null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: state.isLoading
              ? const CircularProgressIndicator()
              : Text(
                  state.hasError
                      ? describeActionError(l10n, state.error!)
                      : l10n.balanceUnsupported,
                  textAlign: TextAlign.center,
                ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text(l10n.balanceHint),
        ),
        for (final a in accounts)
          _AccountGroup(
            key: ValueKey(a.sid),
            deviceId: deviceId,
            account: a,
            admins: [
              for (final x in accounts)
                if (x.admin && x.sid != a.sid && x.rules.isEmpty) x.shortName,
            ],
          ),
      ],
    );
  }
}

class _AccountGroup extends ConsumerStatefulWidget {
  const _AccountGroup({
    super.key,
    required this.deviceId,
    required this.account,
    required this.admins,
  });
  final String? deviceId;
  final BalanceAccount account;

  /// Sınırdan sonra Yönetici Modu'nu açabilecek öteki hesaplar.
  final List<String> admins;

  @override
  ConsumerState<_AccountGroup> createState() => _AccountGroupState();
}

class _AccountGroupState extends ConsumerState<_AccountGroup> {
  bool _busy = false;

  Future<void> _change(
    Future<List<BalanceAccount>> Function(BalanceApi api) f,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    final n = ref.read(balanceProvider(widget.deviceId).notifier);
    await saveSetting(
      context,
      () => withAdminMode(context, widget.deviceId, () => n.change(f)),
    );
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _edit() async {
    final a = widget.account;
    final picked = await showDialog<(int, BalanceAction)>(
      context: context,
      builder: (_) => _LimitDialog(account: a, admins: widget.admins),
    );
    if (picked == null || !mounted) return;
    await _change(
      (api) => api.save(a.sid, minutes: picked.$1, action: picked.$2),
    );
  }

  Future<void> _remove(BalanceRule r) async {
    final l10n = RcLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      title: l10n.balanceRemoveConfirm(widget.account.shortName),
      confirmLabel: l10n.balanceRemove,
      cancelLabel: l10n.back,
    );
    if (ok && mounted) {
      await _change((api) => api.remove(widget.account.sid, r.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final a = widget.account;
    VoidCallback? when(VoidCallback f) => _busy ? null : f;
    return SettingsGroup(
      title: a.shortName,
      children: [
        ValueRow(
          title: l10n.balanceUsedToday,
          subtitle: a.current ? l10n.balanceCurrent : null,
          value: balanceTime(l10n, a.used),
        ),
        if (a.limit case final r?) ...[
          ActionRow(
            title: l10n.balanceLimitValue(
              balanceTime(l10n, Duration(minutes: r.minutes)),
            ),
            subtitle:
                '${balanceRuleState(l10n, r)} · ${balanceActionText(l10n, r.action)}',
            label: l10n.balanceChange,
            onPressed: when(_edit),
          ),
          if (a.clockBehind)
            ActionRow(
              title: l10n.balanceClockBehind,
              subtitle: l10n.balanceClockBehindHint(a.day),
              label: l10n.balanceAlign,
              onPressed: when(() => _change((api) => api.align(a.sid))),
            ),
          SwitchRow(
            title: l10n.balanceSkipToday,
            subtitle: l10n.balanceSkipHint,
            value: r.skipped,
            onChanged: _busy
                ? null
                : (v) => _change((api) => api.skip(a.sid, r.id, v)),
          ),
          ActionRow(
            title: l10n.balanceRemoveTitle,
            label: l10n.balanceRemove,
            danger: true,
            onPressed: when(() => _remove(r)),
          ),
        ] else
          ActionRow(
            title: l10n.balanceNoLimit,
            subtitle: a.admin ? l10n.balanceAdminAccount : null,
            label: l10n.balanceAdd,
            disabledReason: widget.admins.isEmpty
                ? l10n.balanceNoOtherAdmin
                : null,
            onPressed: when(_edit),
          ),
      ],
    );
  }
}

/// Süre ve eylem seçimi; sonuç (dakika, eylem).
class _LimitDialog extends StatefulWidget {
  const _LimitDialog({required this.account, required this.admins});
  final BalanceAccount account;
  final List<String> admins;

  @override
  State<_LimitDialog> createState() => _LimitDialogState();
}

class _LimitDialogState extends State<_LimitDialog> {
  late int _minutes = widget.account.limit?.minutes ?? 120;
  late BalanceAction _action =
      widget.account.limit?.action ?? BalanceAction.lock;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final h = _minutes ~/ 60, m = _minutes % 60;
    void set(int hours, int minutes) =>
        setState(() => _minutes = (hours * 60 + minutes).clamp(1, 24 * 60));
    Widget pick(
      Key key,
      String label,
      int value,
      List<int> options,
      ValueChanged<int> onPick,
    ) => Expanded(
      child: DropdownButtonFormField<int>(
        key: key,
        // Değer dışarıdan da değişir (24 saat dakikayı sıfırlar).
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final o in options)
            DropdownMenuItem(value: o, child: Text('$o')),
        ],
        onChanged: (v) => onPick(v!),
      ),
    );
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.balanceDialogTitle(widget.account.shortName)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              pick(const Key('balanceHours'), l10n.balanceHoursLabel, h, [
                for (var i = 0; i <= 24; i++) i,
              ], (v) => set(v, v == 24 ? 0 : m)),
              const SizedBox(width: 12),
              pick(
                ValueKey(('balanceMinutes', h, m)),
                l10n.balanceMinutesLabel,
                m,
                h == 24
                      ? [0]
                      : {
                          // 0 sa 0 dk sınır olmaz.
                          if (h > 0) 0,
                          for (var i = 5; i < 60; i += 5) i,
                          m,
                        }.toList()
                  ..sort(),
                (v) => set(h, v),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            l10n.balanceActionLabel,
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          RcChoice<BalanceAction>(
            options: {
              for (final a in BalanceAction.values)
                a: balanceActionText(l10n, a),
            },
            value: _action,
            onChanged: (a) => setState(() => _action = a),
          ),
          const SizedBox(height: 16),
          if (widget.account.admin) ...[
            Text(l10n.balanceAdminWarning),
            const SizedBox(height: 12),
          ],
          Text(l10n.balanceElevationNote(widget.admins.join(', '))),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop((_minutes, _action)),
          child: Text(l10n.balanceSave),
        ),
      ],
    );
  }
}
