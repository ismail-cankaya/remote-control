import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../state/providers.dart';
import '../../state/panel_providers.dart';
import '../settings/pc_alert_settings.dart';
import '../../state/pc_alerts.dart';
import '../../l10n/rc_localizations.dart';
import '../../state/apps_providers.dart';
import '../../state/balance.dart';
import '../../widgets/admin_mode.dart';
import '../../widgets/settings_group.dart';
import '../error_text.dart';
import '../panel/panel_common.dart';
import '../panel/processes_tab.dart' show foldForSearch;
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
        if (deviceId case final id?
            when accounts.any((a) => a.rules.isNotEmpty))
          _AskAlertOffer(id),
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

/// Telefonda ek süre isteklerinin bildirimi kapalıysa açmayı önerir.
class _AskAlertOffer extends ConsumerWidget {
  const _AskAlertOffer(this.deviceId);
  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(pcAlertStateProvider(deviceId)).value;
    final agent = ref.watch(pairedAgentProvider(deviceId));
    if (state == null ||
        agent == null ||
        state.kinds.contains(PcAlertKind.ask) ||
        ref.watch(capabilitiesProvider(deviceId)).value?.of(Cap.balanceExtra) !=
            CapabilityState.available) {
      return const SizedBox.shrink();
    }
    final l10n = RcLocalizations.of(context);
    return Row(
      children: [
        Expanded(child: Text(l10n.balanceAskOffer)),
        TextButton(
          onPressed: () =>
              setPcAlert(context, ref, agent, PcAlertKind.ask, true),
          child: Text(l10n.messagesNotifyOn),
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

  /// [app] null: bilgisayarın tamamı.
  Future<void> _edit([BalanceApp? app]) async {
    final a = widget.account;
    final rule = app == null
        ? a.limit
        : a.appRules.where((r) => r.app!.id == app.id).firstOrNull;
    final picked = await showDialog<_LimitChoice>(
      context: context,
      builder: (_) => _LimitDialog(
        account: a,
        admins: widget.admins,
        rule: rule,
        app: app,
        canAsk: rule != null && _canAsk(rule),
        actions: balanceActions(ref, widget.deviceId),
      ),
    );
    if (picked == null || !mounted) return;
    switch (picked) {
      case _SaveLimit(:final minutes, :final action):
        await _change(
          (api) =>
              api.save(a.sid, app: app?.id, minutes: minutes, action: action),
        );
      case _AskMore():
        await _ask(rule!);
      case _SkipLimit(:final on):
        await _change((api) => api.skip(a.sid, rule!.id, on));
      case _RemoveLimit():
        await _remove(rule!);
    }
  }

  /// İsteği yanıtlar. Başka cihaz önce yanıtladıysa süre yeniden eklenmez.
  Future<void> _answer(BalanceRule r) async {
    final l10n = RcLocalizations.of(context);
    final minutes = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(_askTitle(l10n, r)),
        children: [
          for (final m in const [15, 30, 60])
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(m),
              child: Text(l10n.balanceGive(m)),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(0),
            child: Text(l10n.balanceDeny),
          ),
        ],
      ),
    );
    if (minutes == null || !mounted) return;
    await _change(
      (api) => api.answer(
        widget.account.sid,
        r.id,
        request: r.request!.id,
        minutes: minutes,
      ),
    );
  }

  String _askTitle(RcLocalizations l10n, BalanceRule r) => r.app == null
      ? l10n.balanceAsking(widget.account.shortName)
      : l10n.balanceAskingApp(widget.account.shortName, r.app!.name);

  /// Ek süre istemek Yönetici Modu istemez.
  Future<void> _ask(BalanceRule r) async {
    if (_busy) return;
    setState(() => _busy = true);
    await saveSetting(
      context,
      () => ref
          .read(balanceProvider(null).notifier)
          .change((api) => api.ask(r.id)),
    );
    if (mounted) setState(() => _busy = false);
  }

  /// Bu bilgisayarın ekrandaki hesabı bu sınır için ek süre isteyebilir.
  bool _canAsk(BalanceRule r) =>
      widget.deviceId == null &&
      widget.account.current &&
      !r.skipped &&
      !r.asking;

  Future<void> _pick() async {
    final n = ref.read(balanceProvider(widget.deviceId).notifier);
    final app = await showDialog<BalanceApp>(
      context: context,
      builder: (_) => _AppPicker(load: n.apps),
    );
    if (app != null && mounted) await _edit(app);
  }

  Future<void> _remove(BalanceRule r) async {
    final l10n = RcLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      title: r.app == null
          ? l10n.balanceRemoveConfirm(widget.account.shortName)
          : l10n.balanceAppRemoveConfirm(widget.account.shortName, r.app!.name),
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
    final computer = SettingsGroup(
      title: a.shortName,
      children: [
        for (final r in a.rules)
          if (r.asking)
            ActionRow(
              title: _askTitle(l10n, r),
              subtitle: balanceRuleState(l10n, r),
              label: l10n.balanceAnswer,
              onPressed: when(() => _answer(r)),
            ),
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
          if (_canAsk(r))
            ActionRow(
              title: l10n.balanceAskMore,
              subtitle: l10n.balanceAskMoreHint,
              label: l10n.balanceAskShort,
              onPressed: when(() => _ask(r)),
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
    final apps = a.apps;
    // Kullanılmamış ve kuralsız hesapta uygulama kutusu yer kaplamaz.
    if (apps == null || (apps.isEmpty && a.rules.isEmpty && !a.current)) {
      return computer;
    }
    final ruled = {for (final r in a.appRules) r.app!.id};
    final others = [
      for (final x in apps)
        if (!ruled.contains(x.id)) x,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        computer,
        SettingsGroup(
          title: l10n.balanceAppsOf(a.shortName),
          children: [
            for (final r in a.appRules)
              NavRow(
                icon: Icons.hourglass_bottom_outlined,
                title: r.app!.name,
                subtitle: [
                  l10n.balanceLimitValue(
                    balanceTime(l10n, Duration(minutes: r.minutes)),
                  ),
                  balanceRuleState(l10n, r),
                  balanceActionText(l10n, r.action),
                ].join(' · '),
                value: balanceTime(l10n, _usedOf(apps, r)),
                onTap: when(() => _edit(r.app)),
              ),
            for (final x in _allApps ? others : others.take(_shownApps))
              NavRow(
                title: x.name,
                value: x.used.inMinutes == 0
                    ? l10n.balanceUnderMinute
                    : balanceTime(l10n, x.used),
                onTap: widget.admins.isEmpty ? null : when(() => _edit(x)),
              ),
            if (!_allApps && others.length > _shownApps)
              NavRow(
                title: l10n.balanceMoreApps(others.length - _shownApps),
                onTap: () => setState(() => _allApps = true),
              ),
            ActionRow(
              title: l10n.balanceAddApp,
              subtitle: l10n.balanceAppHint,
              label: l10n.balancePick,
              disabledReason: widget.admins.isEmpty
                  ? l10n.balanceNoOtherAdmin
                  : null,
              onPressed: when(_pick),
            ),
          ],
        ),
      ],
    );
  }

  bool _allApps = false;
  static const _shownApps = 5;

  static Duration _usedOf(List<BalanceApp> apps, BalanceRule r) =>
      apps.where((x) => x.id == r.app!.id).firstOrNull?.used ?? Duration.zero;
}

/// Yüklü uygulamalardan biri; bilgisayar listeyi hazırlarken yeniden sorulur.
class _AppPicker extends StatefulWidget {
  const _AppPicker({required this.load});
  final Future<AppList> Function() load;

  @override
  State<_AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends State<_AppPicker> {
  List<AppInfo> _apps = const [];
  bool _loading = true;
  Object? _error;
  String _query = '';
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final l = await widget.load();
      if (!mounted) return;
      setState(() {
        _apps = [...l.apps]..sort((a, b) => compareTurkish(a.name, b.name));
        _loading = !l.ready;
      });
      if (!l.ready) _retry = Timer(kAppScanInterval, _load);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final q = foldForSearch(_query.trim());
    final shown = [
      for (final a in _apps)
        if (q.isEmpty || foldForSearch(a.name).contains(q)) a,
    ];
    return AlertDialog(
      title: Text(l10n.balancePickApp),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              decoration: InputDecoration(
                labelText: l10n.balanceSearchApp,
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            if (_loading) const LinearProgressIndicator(),
            Expanded(
              child: shown.isEmpty && !_loading
                  ? Center(
                      child: Text(
                        _error == null
                            ? l10n.balanceNoApps
                            : describeActionError(l10n, _error!),
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (context, i) => ListTile(
                        title: Text(shown[i].name),
                        onTap: () => Navigator.of(
                          context,
                        ).pop(BalanceApp(id: shown[i].id, name: shown[i].name)),
                      ),
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
      ],
    );
  }
}

sealed class _LimitChoice {
  const _LimitChoice();
}

class _SaveLimit extends _LimitChoice {
  const _SaveLimit(this.minutes, this.action);
  final int minutes;
  final BalanceAction action;
}

class _SkipLimit extends _LimitChoice {
  const _SkipLimit(this.on);
  final bool on;
}

class _AskMore extends _LimitChoice {
  const _AskMore();
}

class _RemoveLimit extends _LimitChoice {
  const _RemoveLimit();
}

/// Süre ve eylem seçimi. Uygulama kuralında durdurma ve kaldırma da buradadır.
class _LimitDialog extends StatefulWidget {
  const _LimitDialog({
    required this.actions,
    required this.account,
    required this.admins,
    this.rule,
    this.app,
    this.canAsk = false,
  });
  final bool canAsk;
  final BalanceAccount account;
  final BalanceRule? rule;
  final BalanceApp? app;
  final List<BalanceAction> actions;
  final List<String> admins;

  @override
  State<_LimitDialog> createState() => _LimitDialogState();
}

class _LimitDialogState extends State<_LimitDialog> {
  late int _minutes = widget.rule?.minutes ?? (widget.app == null ? 120 : 60);
  late BalanceAction _action = widget.rule?.action ?? BalanceAction.lock;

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
      title: Text(
        l10n.balanceDialogTitle(widget.app?.name ?? widget.account.shortName),
      ),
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
              for (final a in widget.actions) a: balanceActionText(l10n, a),
            },
            value: _action,
            onChanged: (a) => setState(() => _action = a),
          ),
          const SizedBox(height: 16),
          if (balanceActionHint(l10n, _action, app: widget.app != null)
              case final hint?) ...[
            Text(hint),
            const SizedBox(height: 12),
          ],
          if (widget.app != null && widget.rule != null) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (widget.canAsk)
                  SoftButton(
                    label: l10n.balanceAskMore,
                    onPressed: () =>
                        Navigator.of(context).pop(const _AskMore()),
                  ),
                SoftButton(
                  label: widget.rule!.skipped
                      ? l10n.balanceApplyAgain
                      : l10n.balanceSkipToday,
                  onPressed: () =>
                      Navigator.of(context)
                          .pop(_SkipLimit(!widget.rule!.skipped)),
                ),
                SoftButton(
                  label: l10n.balanceRemoveTitle,
                  danger: true,
                  onPressed: () =>
                      Navigator.of(context).pop(const _RemoveLimit()),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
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
          onPressed: () =>
              Navigator.of(context).pop(_SaveLimit(_minutes, _action)),
          child: Text(l10n.balanceSave),
        ),
      ],
    );
  }
}
