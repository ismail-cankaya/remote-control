import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/balance.dart';
import '../../widgets/settings_group.dart';
import '../settings/automation_settings.dart' show automationDays;
import 'balance_text.dart';
import 'tasks.dart';
import 'breaks.dart';
import 'day_limits.dart';
import 'week_page.dart';

/// Ekrandaki kişinin sayfası (5.6.5, ADR-0074): kalan süresi, kuralları ve neyin görüldüğü.
/// Yönetici Modu istemez, bir şey değiştirmez.
class ChildPage extends ConsumerStatefulWidget {
  const ChildPage({super.key});

  @override
  ConsumerState<ChildPage> createState() => _ChildPageState();
}

class _ChildPageState extends ConsumerState<ChildPage> {
  bool _busy = false;

  Future<void> _ask(int id) => _send((api) => api.ask(id));

  Future<void> _send(Future<BalanceList> Function(BalanceApi api) f) async {
    setState(() => _busy = true);
    await saveSetting(
      context,
      () => ref.read(balanceProvider(null).notifier).change(f),
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final list = ref.watch(balanceProvider(null)).value;
    final a = balanceOnScreen(list);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.childTitle)),
      body: a == null
          ? Center(child: Text(l10n.childNobody))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                Align(
                  alignment: AlignmentDirectional.topStart,
                  child: SizedBox(width: 760, child: _body(l10n, list!, a)),
                ),
              ],
            ),
    );
  }

  Widget _body(RcLocalizations l10n, BalanceList list, BalanceAccount a) {
    final rule = balanceTrayRule(list);
    final text = Theme.of(context).textTheme;
    final asks = [
      for (final r in a.allRules)
        if (r.over || r.asking) r,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          margin: const EdgeInsets.only(bottom: 20),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.shortName, style: text.titleMedium),
                const SizedBox(height: 8),
                Text(
                  balanceTrayLine(l10n, list) ?? l10n.childNoLimit,
                  style: text.headlineSmall,
                ),
                const SizedBox(height: 4),
                Text(l10n.childUsed(balanceTime(l10n, a.used))),
                if (rule != null && (rule.over || rule.asking)) ...[
                  const SizedBox(height: 12),
                  Text(_why(l10n, rule)),
                ],
              ],
            ),
          ),
        ),
        if (a.tasks case final tasks? when tasks.isNotEmpty)
          SettingsGroup(
            title: l10n.taskTitle,
            children: [
              for (final t in tasks)
                t.state == null || t.state == BalanceTaskState.denied
                    ? ActionRow(
                        title: t.name,
                        subtitle: balanceTaskText(l10n, a, t),
                        label: l10n.taskFinished,
                        onPressed: _busy
                            ? null
                            : () => _send((api) => api.taskDone(t.id)),
                      )
                    : SettingRow(
                        title: t.name,
                        subtitle: balanceTaskText(l10n, a, t),
                      ),
            ],
          ),
        if (a.breaks case final b?)
          if (balanceBreaksText(l10n, b) case final line?)
            SettingsGroup(
              children: [SettingRow(title: l10n.breaksTitle, subtitle: line)],
            ),
        if (a.limited)
          SettingsGroup(
            title: l10n.childRules,
            children: [
              if (a.limit case final r?)
                SettingRow(
                  title: l10n.childComputer,
                  subtitle: _limitText(l10n, r),
                ),
              if (a.hours case final r?)
                SettingRow(
                  title: l10n.balanceHoursTitle,
                  subtitle: [
                    for (final w in r.windows) balanceWindowText(l10n, w),
                    _then(l10n, r.action),
                  ].join('\n'),
                ),
              if (a.homework case final h? when h.windows.isNotEmpty)
                SettingRow(
                  title: l10n.homeworkTitle,
                  subtitle:
                      '${balanceHomeworkText(l10n, h, a.day)}\n${l10n.childHomework}',
                ),
              for (final r in a.appRules)
                SettingRow(title: r.app!.name, subtitle: _limitText(l10n, r)),
              if (a.gate case final g? when g.allowOnly)
                SettingRow(
                  title: l10n.childGateAllow,
                  subtitle: g.allowed.isEmpty
                      ? l10n.childGateNone
                      : [for (final x in g.allowed) x.name].join(', '),
                ),
              if (a.gate?.mode == BalanceGateMode.approve)
                SettingRow(
                  title: l10n.gateNewAsks,
                  subtitle: l10n.childGateNew,
                ),
              for (final q in a.gate?.requests ?? const <BalanceAppRequest>[])
                SettingRow(title: q.app.name, subtitle: l10n.childGateAsked),
              if (a.gate case final g? when g.blocked.isNotEmpty)
                SettingRow(
                  title: l10n.childGateBlock,
                  subtitle: [for (final x in g.blocked) x.name].join(', '),
                ),
              for (final x in a.exempt)
                SettingRow(title: x.name, subtitle: l10n.balanceNotCounted),
              for (final r in asks)
                if (r.asking)
                  SettingRow(
                    title: l10n.balanceAskSent,
                    subtitle: r.app?.name ?? l10n.balanceAskSentHint,
                  )
                else if (balanceCanAsk(r))
                  ActionRow(
                    title: l10n.balanceAskMore,
                    subtitle: r.app?.name ?? l10n.balanceAskMoreHint,
                    label: l10n.balanceAskShort,
                    onPressed: _busy ? null : () => _ask(r.id),
                  ),
            ],
          ),
        if (list.hasWeek)
          SettingsGroup(
            children: [
              NavRow(
                icon: Icons.calendar_view_week_outlined,
                title: l10n.weekNav,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        WeekPage(deviceId: null, sid: a.sid, name: a.shortName),
                  ),
                ),
              ),
            ],
          ),
        if (a.apps case final apps? when apps.isNotEmpty)
          SettingsGroup(
            title: l10n.childToday,
            children: [
              for (final x in apps.take(10))
                ValueRow(title: x.name, value: balanceTime(l10n, x.used)),
            ],
          ),
        SettingsGroup(
          title: l10n.childSeen,
          children: [
            SettingRow(
              leading: const Icon(Icons.visibility_outlined),
              title: l10n.childSeenApps,
              subtitle: l10n.childSeenAppsHint,
            ),
            SettingRow(
              leading: const Icon(Icons.history),
              title: l10n.childSeenLog,
              subtitle: l10n.childSeenLogHint,
            ),
            SettingRow(
              leading: const Icon(Icons.phonelink),
              title: l10n.childSeenPhone,
              subtitle: l10n.childSeenPhoneHint,
            ),
            SettingRow(
              leading: const Icon(Icons.visibility_off_outlined),
              title: l10n.childUnseen,
              subtitle: l10n.childUnseenHint,
            ),
          ],
        ),
      ],
    );
  }

  String _limitText(RcLocalizations l10n, BalanceRule r) => [
    '${l10n.balanceLimitValue(balanceTime(l10n, Duration(minutes: r.todayMinutes ?? r.minutes)))} · ${balanceRuleState(l10n, r)}',
    ?balanceDaysText(l10n, r),
    if (r.offDays.isNotEmpty)
      l10n.balanceOffDaysValue(automationDays(l10n, r.offDays)),
    _then(l10n, r.action),
  ].join('\n');

  String _then(RcLocalizations l10n, BalanceAction a) =>
      l10n.childThen(switch (a) {
        BalanceAction.warn => l10n.childThenWarn,
        BalanceAction.lock => l10n.childThenLock,
        BalanceAction.dim => l10n.childThenDim,
        BalanceAction.sleep => l10n.childThenSleep,
      });

  String _why(RcLocalizations l10n, BalanceRule r) => [
    if (r.over)
      r.isHours
          ? l10n.childWhyHours
          : r.app == null
          ? l10n.childWhyLimit
          : l10n.childWhyApp(r.app!.name),
    if (r.asking) l10n.balanceAskSentHint,
  ].join('\n');
}
