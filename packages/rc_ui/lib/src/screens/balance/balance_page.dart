import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../state/providers.dart';
import '../../state/panel_providers.dart';
import '../settings/pc_alert_settings.dart';
import '../../state/pc_alerts.dart';
import '../../l10n/rc_localizations.dart';
import '../../state/balance.dart';
import '../../widgets/admin_mode.dart';
import '../../widgets/settings_group.dart';
import '../../widgets/weekdays.dart';
import '../settings/automation_settings.dart' show automationDays;
import '../error_text.dart';
import '../panel/panel_common.dart';
import 'app_picker.dart';
import 'app_rules.dart';
import 'balance_text.dart';
import 'child_page.dart';
import 'day_limits.dart';
import 'breaks.dart';
import 'categories.dart';
import 'holidays.dart';
import 'kids.dart';
import 'parent_password.dart';
import 'protection.dart';
import 'quick.dart';
import 'tasks.dart';
import 'week_page.dart';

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
        if (deviceId case final id? when accounts.any((a) => a.limited))
          _AskAlertOffer(id),
        if (balanceOnScreen(accounts) case final a? when deviceId == null)
          SettingsGroup(
            children: [
              NavRow(
                icon: Icons.child_care,
                title: l10n.childTitle,
                subtitle: a.shortName,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const ChildPage()),
                ),
              ),
            ],
          ),
        for (final a in accounts.where((a) => !a.private || a.shared))
          _AccountGroup(
            key: ValueKey(a.sid),
            deviceId: deviceId,
            account: a,
            parent: accounts.parent,
            perDay: accounts.holidays != null,
            kids: accounts.kids ?? const [],
            list: accounts,
            admins: [
              for (final x in accounts)
                if (x.sid != a.sid && x.canAdmin) x.shortName,
            ],
          ),
        if (accounts.any((a) => a.private))
          SettingsGroup(
            title: l10n.balancePrivate,
            children: [
              ActionRow(
                title: [
                  for (final a in accounts)
                    if (a.private) a.shortName,
                ].join(', '),
                subtitle: l10n.balancePrivateHint,
                label: l10n.balancePrivateShow,
                onPressed: () {
                  if (elevationApiOf(context, deviceId) case final api?) {
                    unawaited(openElevation(context, api));
                  }
                },
              ),
            ],
          ),
        if (accounts.kids != null) KidAddGroup(deviceId: deviceId),
        if (accounts.doors case final doors?
            when accounts.any((a) => a.limited))
          SettingsGroup(
            children: [
              NavRow(
                icon: Icons.shield_outlined,
                title: l10n.protectTitle,
                subtitle: doors.isEmpty
                    ? l10n.protectNoDoors
                    : l10n.protectCount(doors.length),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ProtectionPage(doors: doors),
                  ),
                ),
              ),
            ],
          ),
        if (accounts.categorized != null &&
            accounts.any((a) => a.limited || (a.apps?.isNotEmpty ?? false)))
          SettingsGroup(
            children: [
              NavRow(
                icon: Icons.category_outlined,
                title: l10n.categoryTitle,
                subtitle: l10n.categoryNavHint,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CategoriesPage(deviceId: deviceId),
                  ),
                ),
              ),
            ],
          ),
        if (accounts.holidays case final list?
            when accounts.any((a) => a.limited))
          HolidayGroup(deviceId: deviceId, holidays: list),
        if ((deviceId, accounts.quickKey) case (final id?, final key?)
            when accounts.any((a) => QuickRows.shows(accounts, a)))
          QuickApproveGroup(deviceId: id, registered: key),
        if (accounts.parent case final p?)
          ParentPasswordGroup(
            deviceId: deviceId,
            parent: p,
            admin:
                (accounts.where((a) => a.canAdmin && a.current).firstOrNull ??
                        accounts.where((a) => a.canAdmin).firstOrNull)
                    ?.shortName ??
                '',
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
    required this.parent,
    required this.perDay,
    required this.kids,
    required this.list,
  });
  final BalanceList list;
  final String? deviceId;

  /// Bilgisayardaki çocuk profilleri.
  final List<BalanceAccount> kids;
  final BalanceAccount account;

  /// Bilgisayar günlere ayrı süre tutabiliyor (5.6.3).
  final bool perDay;

  /// null: ortak hesabı bilmeyen bilgisayar.
  final BalanceParent? parent;

  /// Sınırdan sonra Yönetici Modu'nu açabilecek öteki hesaplar.
  final List<String> admins;

  @override
  ConsumerState<_AccountGroup> createState() => _AccountGroupState();
}

class _AccountGroupState extends ConsumerState<_AccountGroup> {
  bool _busy = false;

  Future<void> _change(Future<BalanceList> Function(BalanceApi api) f) async {
    if (_busy) return;
    setState(() => _busy = true);
    final n = ref.read(balanceProvider(widget.deviceId).notifier);
    await saveSetting(
      context,
      () => withAdminMode(context, widget.deviceId, () => n.change(f)),
    );
    if (mounted) setState(() => _busy = false);
  }

  /// Tek yönetici hesabına sınır konabilmesi için önce ortak hesap olması gerekir; nedenini
  /// yazar ve yaptırır. Sınır konabiliyorsa true.
  Future<bool> _ready() async {
    final a = widget.account;
    if (a.shared || a.kid || a.limited || widget.admins.isNotEmpty) return true;
    final l10n = RcLocalizations.of(context);
    final p = widget.parent;
    final ok = p == null
        ? await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(l10n.balanceNoLimit),
              content: Text(l10n.balanceNoOtherAdmin),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(l10n.filesOk),
                ),
              ],
            ),
          )
        : await confirmDialog(
            context,
            title: l10n.balanceShareFirst,
            body: l10n.balanceShareFirstBody(a.shortName),
            confirmLabel: l10n.balanceShareMake,
          );
    return ok == true && mounted && await _share();
  }

  Future<bool> _share() => showShareDialog(
    context,
    deviceId: widget.deviceId,
    account: widget.account,
    parent: widget.parent!,
    admin: widget.account.canAdmin
        ? widget.account.shortName
        : widget.admins.firstOrNull ?? '',
  );

  /// Hesabın son hâli; pencere açıkken değişmiş olabilir.
  BalanceAccount get _latest =>
      ref
          .read(balanceProvider(widget.deviceId))
          .value
          ?.where((a) => a.sid == widget.account.sid)
          .firstOrNull ??
      widget.account;

  String _note(BalanceAccount a) => a.kid
      ? RcLocalizations.of(context).balanceKidLimitNote
      : a.shared
      ? balanceSharedText(RcLocalizations.of(context), widget.parent)
      : RcLocalizations.of(context)
            .balanceElevationNote(widget.admins.join(', '));

  /// [app] null: bilgisayarın tamamı.
  Future<void> _edit([BalanceApp? app]) async {
    if (!await _ready() || !mounted) return;
    final a = _latest;
    final rule = app == null
        ? a.limit
        : a.appRules.where((r) => r.app!.id == app.id).firstOrNull;
    final picked = await showDialog<_LimitChoice>(
      context: context,
      builder: (_) => _LimitDialog(
        account: a,
        note: _note(a),
        rule: rule,
        app: app,
        perDay: widget.perDay,
        canAsk: rule != null && _canAsk(rule),
        actions: a.shared || a.kid
            ? balanceSharedActions
            : balanceActions(ref, widget.deviceId),
      ),
    );
    if (picked == null || !mounted) return;
    await _apply(picked, rule, app);
  }

  Future<void> _editHours() async {
    if (!await _ready() || !mounted) return;
    final a = _latest;
    final picked = await showDialog<_LimitChoice>(
      context: context,
      builder: (_) => _HoursDialog(
        account: a,
        note: _note(a),
        canAsk: a.hours != null && _canAsk(a.hours!),
      ),
    );
    if (picked != null && mounted) await _apply(picked, a.hours, null);
  }

  Future<void> _editHomework() async {
    if (!await _ready() || !mounted) return;
    final a = _latest;
    final h = a.homework!;
    final picked = await showDialog<_LimitChoice>(
      context: context,
      builder: (_) =>
          _HoursDialog(account: a, note: _note(a), canAsk: false, homework: h),
    );
    if (picked == null || !mounted) return;
    if (picked is _SkipLimit) {
      await _change((api) => api.homeworkSkip(a.sid, picked.on));
    } else {
      await _apply(picked, null, null);
    }
  }

  Future<void> _apply(
    _LimitChoice picked,
    BalanceRule? rule,
    BalanceApp? app,
  ) async {
    final a = widget.account;
    switch (picked) {
      case _SaveLimit(
        :final minutes,
        :final action,
        :final offDays,
        :final dayMinutes,
      ):
        await _change(
          (api) => api.save(
            a.sid,
            app: app?.id,
            minutes: minutes,
            action: action,
            offDays: offDays,
            dayMinutes: dayMinutes,
          ),
        );
      case _SaveHours(:final windows, :final action):
        await _change((api) => api.hours(a.sid, windows, action));
      case _SaveHomework(:final windows):
        await _change((api) => api.homework(a.sid, windows));
      case _AskMore():
        await _ask(rule!);
      case _SkipLimit(:final on):
        await _change((api) => api.skip(a.sid, rule!.id, on));
      case _RemoveLimit():
        await _remove(rule!);
    }
  }

  Future<void> _child(bool on) async {
    String? kid;
    if (on && widget.kids.isNotEmpty) {
      kid = widget.kids.length == 1
          ? widget.kids.single.sid
          : await showKidPicker(
              context,
              widget.kids,
              title: RcLocalizations.of(context).balanceKidWho,
            );
      if (kid == null || !mounted) return;
    }
    await _change((api) => api.child(widget.account.sid, on, kid: kid));
  }

  Future<void> _profile() async {
    final l10n = RcLocalizations.of(context);
    final kid = await showKidPicker(
      context,
      widget.kids,
      title: l10n.balanceKidOf(widget.account.shortName),
      none: l10n.balanceKidNone,
    );
    if (kid != null && mounted && (kid.isEmpty || await _ready()) && mounted) {
      await _change((api) => api.profile(widget.account.sid, kid));
    }
  }

  Future<void> _editKid() async {
    final v = await showKidDialog(context, widget.account);
    if (v != null && mounted) {
      await _change((api) => api.kid(widget.account.sid, v.name, v.age));
    }
  }

  Future<void> _removeKid() async {
    final l10n = RcLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      title: l10n.balanceKidRemoveConfirm(widget.account.name),
      body: l10n.balanceKidRemoveBody,
      confirmLabel: l10n.balanceKidRemove,
      cancelLabel: l10n.back,
    );
    if (ok && mounted) {
      await _change((api) => api.removeKid(widget.account.sid));
    }
  }

  Future<void> _preset(KidPreset p) async {
    final l10n = RcLocalizations.of(context);
    final a = widget.account;
    final ok = await confirmDialog(
      context,
      title: l10n.balancePresetTitle(a.age),
      body: '${p.describe(l10n)}\n\n${l10n.balancePresetNote}',
      confirmLabel: l10n.balancePresetApply,
      cancelLabel: l10n.back,
    );
    if (ok && mounted) await _change((api) => p.apply(api, a.sid));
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

  void _tasks(String sid) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => TasksPage(deviceId: widget.deviceId, sid: sid),
    ),
  );

  Future<void> _answerTask(BalanceTask t) async {
    final l10n = RcLocalizations.of(context);
    final allow = await showDialog<bool>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.taskAsking(widget.account.shortName, t.name)),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.taskApproveGive(t.minutes)),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.balanceDeny),
          ),
        ],
      ),
    );
    if (allow == null || !mounted) return;
    await _change(
      (api) => api.taskAnswer(widget.account.sid, t.id, allow: allow),
    );
  }

  Future<void> _answerApp(BalanceAppRequest q) async {
    final l10n = RcLocalizations.of(context);
    final allow = await showDialog<bool>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.gateAsking(widget.account.shortName, q.app.name)),
        children: [
          for (final v in const [true, false])
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(v),
              child: Text(v ? l10n.gateAllow : l10n.gateDeny),
            ),
        ],
      ),
    );
    if (allow == null || !mounted) return;
    await _change(
      (api) => api.appAnswer(widget.account.sid, q.id, allow: allow),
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
      widget.deviceId == null && widget.account.current && balanceCanAsk(r);

  Future<void> _pick(Future<void> Function(BalanceApp app) then) async {
    final app = await pickBalanceApp(context, ref, widget.deviceId);
    if (app != null && mounted) await then(app);
  }

  Future<void> _exempt(BalanceApp app, bool on) =>
      _change((api) => api.exempt(widget.account.sid, app.id, on));

  Future<void> _remove(BalanceRule r) async {
    final l10n = RcLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      title: r.isHours
          ? l10n.balanceHoursRemoveConfirm(widget.account.shortName)
          : r.app == null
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
    // Ortak hesabı bilen bilgisayarda düğme açıktır, dokununca yolu gösterilir.
    final blocked = widget.parent == null && widget.admins.isEmpty
        ? l10n.balanceNoOtherAdmin
        : null;
    final computer = SettingsGroup(
      title: a.shortName,
      children: [
        if (a.now case final now?
            when a.limited || now.reason == BalanceReason.exempt)
          SettingRow(
            title: l10n.balanceNow,
            subtitle: balanceNowText(l10n, now, a.day),
          ),
        for (final q in a.gate?.requests ?? const <BalanceAppRequest>[])
          ActionRow(
            title: l10n.gateAsking(a.shortName, q.app.name),
            subtitle: l10n.gateAskingHint,
            label: l10n.balanceAnswer,
            onPressed: when(() => _answerApp(q)),
          ),
        for (final t in a.tasks ?? const <BalanceTask>[])
          if (t.state == BalanceTaskState.waiting)
            ActionRow(
              title: l10n.taskAsking(a.shortName, t.name),
              subtitle: balanceTaskText(l10n, a, t),
              label: l10n.balanceAnswer,
              onPressed: when(() => _answerTask(t)),
            ),
        for (final r in a.allRules)
          if (r.asking)
            ActionRow(
              title: _askTitle(l10n, r),
              subtitle: balanceRuleState(l10n, r, a.day),
              label: l10n.balanceAnswer,
              onPressed: when(() => _answer(r)),
            ),
        if (widget.deviceId case final id?
            when QuickRows.shows(widget.list, a) && !a.hasProfile)
          QuickRows(
            deviceId: id,
            account: a,
            list: widget.list,
            admin: a.canAdmin ? a.shortName : widget.admins.firstOrNull ?? '',
          ),
        if (!a.private)
          ValueRow(
            title: l10n.balanceUsedToday,
            subtitle: a.current ? l10n.balanceCurrent : null,
            value: balanceTime(l10n, a.used),
          ),
        if (a.kid) ...[
          ActionRow(
            title: l10n.balanceKidEdit,
            subtitle: kidAgeText(l10n, a.age),
            label: l10n.balanceChange,
            onPressed: when(_editKid),
          ),
          if (KidPreset.byAge[a.age] case final p?)
            ActionRow(
              title: l10n.balancePreset,
              subtitle: l10n.balancePresetHint,
              label: l10n.balancePresetShow,
              onPressed: when(() => _preset(p)),
            ),
        ] else if (widget.parent case final p?)
          SwitchRow(
            title: l10n.balanceShared,
            subtitle: a.shared
                ? balanceSharedText(l10n, p)
                : l10n.balanceSharedHint,
            value: a.shared,
            onChanged: _busy
                ? null
                : (on) =>
                      on ? _share() : _change((api) => api.share(a.sid, false)),
          ),
        if (a.child case final child?) ...[
          SwitchRow(
            title: l10n.balanceChildOnly,
            subtitle: l10n.balanceChildOnlyHint,
            value: child != BalanceChild.always,
            onChanged: _busy
                ? null
                : (on) => _change((api) => api.childOnly(a.sid, on)),
          ),
          if (child != BalanceChild.always)
            SwitchRow(
              title: l10n.balanceChild,
              subtitle: child == BalanceChild.on
                  ? l10n.balanceChildOnHint
                  : l10n.balanceChildOffHint,
              value: child == BalanceChild.on,
              onChanged: _busy ? null : _child,
            ),
        ],
        if (widget.kids.isNotEmpty && !a.kid)
          ActionRow(
            title: l10n.balanceKidUser,
            subtitle: a.hasProfile
                ? l10n.balanceKidUserHint(
                    widget.kids
                            .where((k) => k.sid == a.profile)
                            .firstOrNull
                            ?.name ??
                        '',
                  )
                : l10n.balanceKidUserNone,
            label: a.hasProfile ? l10n.balanceChange : l10n.balancePick,
            onPressed: when(_profile),
          ),
        if (a.hasProfile || a.private)
          ...const <Widget>[]
        else if (a.limit case final r?) ...[
          ActionRow(
            title: l10n.balanceLimitValue(
              balanceTime(l10n, Duration(minutes: r.todayMinutes ?? r.minutes)),
            ),
            subtitle: [
              balanceRuleState(l10n, r),
              balanceActionText(l10n, r.action),
              ?balanceDaysText(l10n, r),
              if (r.offDays.isNotEmpty)
                l10n.balanceOffDaysValue(automationDays(l10n, r.offDays)),
            ].join(' · '),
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
            disabledReason: blocked,
            onPressed: when(_edit),
          ),
        if (a.hasProfile || a.private)
          ...const <Widget>[]
        else if (a.hours case final r?)
          ActionRow(
            title: l10n.balanceHoursTitle,
            subtitle: [
              for (final w in r.windows) balanceWindowText(l10n, w),
              '${balanceRuleState(l10n, r, a.day)} · ${balanceActionText(l10n, r.action)}',
            ].join('\n'),
            label: l10n.balanceChange,
            onPressed: when(_editHours),
          )
        else if (a.now != null)
          ActionRow(
            title: l10n.balanceNoHours,
            subtitle: l10n.balanceHoursHint,
            label: l10n.balanceAdd,
            disabledReason: blocked,
            onPressed: when(_editHours),
          ),
        if (a.clockBehind && a.limited)
          ActionRow(
            title: l10n.balanceClockBehind,
            subtitle: l10n.balanceClockBehindHint(a.day),
            label: l10n.balanceAlign,
            onPressed: when(() => _change((api) => api.align(a.sid))),
          ),
        if (a.kid)
          ActionRow(
            title: l10n.balanceKidRemoveTitle,
            label: l10n.balanceKidRemove,
            danger: true,
            onPressed: when(_removeKid),
          ),
      ],
    );
    final apps = a.apps;
    // Kullanılmamış ve kuralsız hesapta uygulama kutusu yer kaplamaz.
    if (apps == null ||
        a.hasProfile ||
        a.private ||
        (apps.isEmpty &&
            !a.kid &&
            !a.limited &&
            a.exempt.isEmpty &&
            !a.current)) {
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
                icon: r.category == null
                    ? Icons.hourglass_bottom_outlined
                    : Icons.category_outlined,
                title: r.app!.name,
                subtitle: [
                  if (r.category != null) l10n.categoryShared,
                  l10n.balanceLimitValue(
                    balanceTime(
                      l10n,
                      Duration(minutes: r.todayMinutes ?? r.minutes),
                    ),
                  ),
                  balanceRuleState(l10n, r),
                  balanceActionText(l10n, r.action),
                  ?balanceDaysText(l10n, r),
                  if (r.offDays.isNotEmpty)
                    l10n.balanceOffDaysValue(automationDays(l10n, r.offDays)),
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
                onTap: when(() => _edit(x)),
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
              disabledReason: blocked,
              onPressed: when(() async {
                if (await _ready() && mounted) await _pick(_edit);
              }),
            ),
            if (widget.list.categorized != null)
              ActionRow(
                title: l10n.categoryLimit,
                subtitle: l10n.categoryLimitHint,
                label: l10n.balancePick,
                disabledReason: blocked,
                onPressed: when(() async {
                  if (!await _ready() || !context.mounted) return;
                  final c = await pickBalanceCategory(context);
                  if (c != null && mounted) await _edit(c);
                }),
              ),
            for (final x in a.exempt)
              ActionRow(
                title: x.name,
                subtitle: l10n.balanceNotCounted,
                label: l10n.balanceExemptRemove,
                onPressed: when(() => _exempt(x, false)),
              ),
            if (widget.list.hasWeek)
              NavRow(
                icon: Icons.calendar_view_week_outlined,
                title: l10n.weekNav,
                onTap: when(
                  () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => WeekPage(
                        deviceId: widget.deviceId,
                        sid: a.sid,
                        name: a.shortName,
                      ),
                    ),
                  ),
                ),
              ),
            if (a.gate case final g?)
              NavRow(
                icon: Icons.apps_outage_outlined,
                title: l10n.gateTitle,
                subtitle: balanceGateText(l10n, g),
                onTap: when(() async {
                  if (!await _ready() || !context.mounted) return;
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          AppRulesPage(deviceId: widget.deviceId, sid: a.sid),
                    ),
                  );
                }),
              ),
            if (a.homework case final h?)
              ActionRow(
                title: l10n.homeworkTitle,
                subtitle: h.windows.isEmpty
                    ? l10n.homeworkHint
                    : balanceHomeworkText(l10n, h, a.day),
                label: h.windows.isEmpty ? l10n.balanceAdd : l10n.balanceChange,
                disabledReason: blocked,
                onPressed: when(_editHomework),
              ),
            if (a.tasks case final l?)
              NavRow(
                icon: Icons.task_alt,
                title: l10n.taskTitle,
                subtitle: l.isEmpty ? l10n.taskHint : l10n.taskCount(l.length),
                onTap: when(() => _tasks(a.sid)),
              ),
            if (a.breaks case final b?)
              ActionRow(
                title: l10n.breaksTitle,
                subtitle: balanceBreaksText(l10n, b) ?? l10n.breaksHint,
                label: b.isOff ? l10n.breaksSet : l10n.balanceChange,
                onPressed: when(() async {
                  if (!await _ready() || !context.mounted) return;
                  final v = await showBreaksDialog(context, a.shortName, b);
                  if (v != null && mounted) {
                    await _change((api) => api.breaks(a.sid, v));
                  }
                }),
              ),
            if (a.now != null)
              ActionRow(
                title: l10n.balanceExemptAdd,
                subtitle: l10n.balanceExemptHint,
                label: l10n.balancePick,
                onPressed: when(() => _pick((x) => _exempt(x, true))),
              ),
          ],
        ),
      ],
    );
  }

  bool _allApps = false;
  static const _shownApps = 5;

  static Duration _usedOf(List<BalanceApp> apps, BalanceRule r) =>
      r.used ??
      apps.where((x) => x.id == r.app!.id).firstOrNull?.used ??
      Duration.zero;
}

sealed class _LimitChoice {
  const _LimitChoice();
}

class _SaveHours extends _LimitChoice {
  const _SaveHours(this.windows, this.action);
  final List<BalanceWindow> windows;
  final BalanceAction action;
}

class _SaveHomework extends _LimitChoice {
  const _SaveHomework(this.windows);
  final List<BalanceWindow> windows;
}

class _SaveLimit extends _LimitChoice {
  const _SaveLimit(this.minutes, this.action, this.offDays, this.dayMinutes);

  /// null: bilgisayar günlere ayrı süre tutmuyor (5.6.3 öncesi).
  final List<int>? dayMinutes;

  /// null: bilgisayar uygulanmayan günleri bilmiyor (5.4 öncesi).
  final List<int>? offDays;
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
    required this.note,
    this.rule,
    this.app,
    this.canAsk = false,
    this.perDay = false,
  });
  final bool canAsk, perDay;
  final BalanceAccount account;
  final BalanceRule? rule;
  final BalanceApp? app;
  final List<BalanceAction> actions;

  /// Sınırın Yönetici Modu'na ya da kararan ekrana etkisi.
  final String note;

  @override
  State<_LimitDialog> createState() => _LimitDialogState();
}

class _LimitDialogState extends State<_LimitDialog> {
  late int _minutes = widget.rule?.minutes ?? (widget.app == null ? 120 : 60);
  late BalanceAction _action =
      widget.rule?.action ??
      (widget.account.shared || widget.account.kid
          ? BalanceAction.dim
          : BalanceAction.lock);
  late final Set<int> _off = {...?widget.rule?.offDays};
  late final _days = DayLimits.of(widget.rule, _minutes);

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
    final time = Row(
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
          if (widget.perDay)
            DayLimitsPicker(
              value: _days,
              minutes: _minutes,
              onChanged: () => setState(() {}),
              child: time,
            )
          else
            time,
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
          if (widget.account.now != null && !widget.perDay) ...[
            Text(
              l10n.balanceOffDays,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            WeekdayChips(
              days: _off,
              onToggle: (d, on) =>
                  setState(() => on ? _off.add(d) : _off.remove(d)),
            ),
            const SizedBox(height: 16),
          ],
          if (widget.app != null && widget.rule != null) ...[
            _RuleButtons(rule: widget.rule!, canAsk: widget.canAsk),
            const SizedBox(height: 16),
          ],
          if (widget.account.admin) ...[
            Text(
              widget.account.shared
                  ? l10n.balanceSharedAdminWarning
                  : l10n.balanceAdminWarning,
            ),
            const SizedBox(height: 12),
          ],
          Text(widget.note),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: widget.perDay && !_days.valid
              ? null
              : () => Navigator.of(context).pop(
                  widget.perDay
                      ? _SaveLimit(
                          _days.minutes(_minutes),
                          _action,
                          _days.offDays,
                          _days.dayMinutes,
                        )
                      : _SaveLimit(
                          _minutes,
                          _action,
                          widget.account.now == null
                              ? null
                              : (_off.toList()..sort()),
                          null,
                        ),
                ),
          child: Text(l10n.balanceSave),
        ),
      ],
    );
  }
}

/// Kuralın ek süre, durdurma ve kaldırma düğmeleri; iletişim kutusunu seçimle kapatır.
class _RuleButtons extends StatelessWidget {
  const _RuleButtons({required this.rule, required this.canAsk});
  final BalanceRule rule;
  final bool canAsk;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    void pick(_LimitChoice c) => Navigator.of(context).pop(c);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (canAsk)
          SoftButton(
            label: l10n.balanceAskMore,
            onPressed: () => pick(const _AskMore()),
          ),
        SoftButton(
          label: rule.skipped ? l10n.balanceApplyAgain : l10n.balanceSkipToday,
          onPressed: () => pick(_SkipLimit(!rule.skipped)),
        ),
        SoftButton(
          label: rule.isHours
              ? l10n.balanceHoursRemove
              : l10n.balanceRemoveTitle,
          danger: true,
          onPressed: () => pick(const _RemoveLimit()),
        ),
      ],
    );
  }
}

/// Düzenlenen bir kullanım saati.
class _Window {
  _Window(this.days, this.from, this.to);
  final Set<int> days;
  TimeOfDay from, to;

  static TimeOfDay _parse(String s) {
    final p = s.split(':').map(int.tryParse).toList();
    return TimeOfDay(
      hour: p.firstOrNull ?? 0,
      minute: p.length > 1 ? p[1] ?? 0 : 0,
    );
  }

  factory _Window.of(BalanceWindow w) =>
      _Window({...w.days}, _parse(w.from), _parse(w.to));

  bool get valid => days.isNotEmpty && from != to;
  bool get overnight => to.hour * 60 + to.minute < from.hour * 60 + from.minute;
  BalanceWindow get value => BalanceWindow(
    days: days.toList()..sort(),
    from: clockText(from),
    to: clockText(to),
  );
}

/// Bilgisayarın kullanım saatleri ve saat dolunca yapılacak eylem.
class _HoursDialog extends StatefulWidget {
  const _HoursDialog({
    required this.account,
    required this.note,
    required this.canAsk,
    this.homework,
  });
  final BalanceAccount account;
  final String note;
  final bool canAsk;

  /// Doluysa kullanım saati değil, ödev saati düzenlenir.
  final BalanceHomework? homework;

  @override
  State<_HoursDialog> createState() => _HoursDialogState();
}

class _HoursDialogState extends State<_HoursDialog> {
  static const _max = 20;
  late final List<_Window> _windows = [
    for (final w
        in widget.homework?.windows ??
            widget.account.hours?.windows ??
            const <BalanceWindow>[])
      _Window.of(w),
    if (widget.homework?.windows.isEmpty ?? widget.account.hours == null)
      _fresh(),
  ];
  late BalanceAction _action =
      widget.account.hours?.action ??
      (widget.account.shared || widget.account.kid
          ? BalanceAction.dim
          : BalanceAction.lock);

  _Window _fresh() => widget.homework == null
      ? _Window(
          {1, 2, 3, 4, 5, 6, 7},
          const TimeOfDay(hour: 9, minute: 0),
          const TimeOfDay(hour: 21, minute: 0),
        )
      : _Window(
          {1, 2, 3, 4, 5},
          const TimeOfDay(hour: 17, minute: 0),
          const TimeOfDay(hour: 18, minute: 0),
        );

  Widget _clock(String label, TimeOfDay value, ValueChanged<TimeOfDay> set) =>
      OutlinedButton(
        onPressed: () async {
          final t = await pickClock(context, value);
          if (t != null && mounted) setState(() => set(t));
        },
        child: Text('$label ${clockText(value)}'),
      );

  @override
  Widget build(BuildContext context) {
    final study = widget.homework;
    final l10n = RcLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(
        study == null
            ? l10n.balanceHoursDialog(widget.account.shortName)
            : l10n.homeworkDialog(widget.account.shortName),
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(study == null ? l10n.balanceHoursNote : l10n.homeworkNote),
            const SizedBox(height: 16),
            for (final w in _windows) ...[
              WeekdayChips(
                days: w.days,
                onToggle: (d, on) =>
                    setState(() => on ? w.days.add(d) : w.days.remove(d)),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _clock(l10n.balanceFrom, w.from, (t) => w.from = t),
                  _clock(l10n.balanceTo, w.to, (t) => w.to = t),
                  if (_windows.length > 1)
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: l10n.balanceWindowRemove,
                      onPressed: () => setState(() => _windows.remove(w)),
                    ),
                ],
              ),
              if (!w.valid || w.overnight)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    w.days.isEmpty
                        ? l10n.balanceWindowNoDay
                        : w.valid
                        ? l10n.balanceOvernight
                        : l10n.balanceWindowSame,
                  ),
                ),
              const Divider(height: 24),
            ],
            if (study == null)
              SoftButton(
                label: l10n.balanceSchoolNight,
                onPressed: () => setState(
                  () => _windows
                    ..clear()
                    ..addAll([
                      _Window(
                        {1, 2, 3, 4, 7},
                        const TimeOfDay(hour: 9, minute: 0),
                        const TimeOfDay(hour: 20, minute: 30),
                      ),
                      _Window(
                        {5, 6},
                        const TimeOfDay(hour: 9, minute: 0),
                        const TimeOfDay(hour: 22, minute: 0),
                      ),
                    ]),
                ),
              ),
            if (study == null)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 12),
                child: Text(l10n.balanceSchoolNightHint),
              ),
            if (_windows.length < _max)
              SoftButton(
                label: l10n.balanceWindowAdd,
                onPressed: () => setState(() => _windows.add(_fresh())),
              ),
            const SizedBox(height: 16),
            if (study != null) ...[
              if (study.windows.isNotEmpty) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SoftButton(
                      label: study.skipped
                          ? l10n.balanceApplyAgain
                          : l10n.balanceSkipToday,
                      onPressed: () =>
                          Navigator.of(context).pop(_SkipLimit(!study.skipped)),
                    ),
                    SoftButton(
                      label: l10n.homeworkRemove,
                      danger: true,
                      onPressed: () =>
                          Navigator.of(context).pop(const _SaveHomework([])),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ] else ...[
              Text(
                l10n.balanceHoursActionLabel,
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              RcChoice<BalanceAction>(
                options: {
                  for (final a
                      in widget.account.shared || widget.account.kid
                          ? balanceSharedActions
                          : BalanceAction.values)
                    a: balanceActionText(l10n, a),
                },
                value: _action,
                onChanged: (a) => setState(() => _action = a),
              ),
              const SizedBox(height: 16),
            ],
            if (widget.account.hours case final r? when study == null) ...[
              _RuleButtons(rule: r, canAsk: widget.canAsk),
              const SizedBox(height: 16),
            ],
            if (widget.account.admin) ...[
              Text(
                widget.account.shared
                    ? l10n.balanceSharedAdminWarning
                    : l10n.balanceAdminWarning,
              ),
              const SizedBox(height: 12),
            ],
            Text(widget.note),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _windows.every((w) => w.valid)
              ? () => Navigator.of(context).pop(
                  study == null
                      ? _SaveHours([for (final w in _windows) w.value], _action)
                      : _SaveHomework([for (final w in _windows) w.value]),
                )
              : null,
          child: Text(l10n.balanceSave),
        ),
      ],
    );
  }
}
