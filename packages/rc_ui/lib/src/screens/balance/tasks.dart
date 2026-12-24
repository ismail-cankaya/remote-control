import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/balance.dart';
import '../../widgets/admin_mode.dart';
import '../../widgets/settings_group.dart';
import '../panel/panel_common.dart' show confirmDialog;

/// Süresi görevle artabilen sınırlar: bilgisayarın günlük süresi, uygulamalar ve kategoriler.
List<BalanceRule> balanceTaskLimits(BalanceAccount a) => [
  ?a.limit,
  ...a.appRules,
];

/// "Her gün · 20 dk, Oyunlar".
String balanceTaskText(RcLocalizations l10n, BalanceAccount a, BalanceTask t) {
  final app = t.app == null
      ? null
      : a.appRules.where((r) => r.app!.id == t.app).firstOrNull?.app?.name;
  return [
    if (t.daily) l10n.taskDaily,
    app == null ? l10n.taskBonus(t.minutes) : l10n.taskBonusFor(app, t.minutes),
    switch (t.state) {
      BalanceTaskState.waiting => l10n.taskWaiting,
      BalanceTaskState.done => l10n.taskDone,
      BalanceTaskState.denied => l10n.taskDenied,
      null => null,
    },
  ].nonNulls.join(' · ');
}

/// Görevler ve kazanılan süre (5.6.14, ADR-0083).
class TasksPage extends ConsumerStatefulWidget {
  const TasksPage({super.key, required this.deviceId, required this.sid});
  final String? deviceId;
  final String sid;

  @override
  ConsumerState<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends ConsumerState<TasksPage> {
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

  Future<void> _edit(BalanceAccount a, [BalanceTask? task]) async {
    final t = await showDialog<BalanceTask>(
      context: context,
      builder: (_) => _TaskDialog(limits: balanceTaskLimits(a), task: task),
    );
    if (t != null && mounted) {
      await _change((api) => api.taskSave(widget.sid, t));
    }
  }

  Future<void> _remove(BalanceTask t) async {
    final l10n = RcLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      title: l10n.taskRemoveConfirm(t.name),
      confirmLabel: l10n.balanceRemove,
      cancelLabel: l10n.back,
    );
    if (ok && mounted) await _change((api) => api.taskRemove(widget.sid, t.id));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final a = ref
        .watch(balanceProvider(widget.deviceId))
        .value
        ?.where((a) => a.sid == widget.sid)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.taskTitle)),
      body: AdminModeActivity(
        deviceId: widget.deviceId,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Align(
              alignment: AlignmentDirectional.topStart,
              child: SizedBox(
                width: 760,
                child: a == null ? null : _body(l10n, a),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(RcLocalizations l10n, BalanceAccount a) {
    VoidCallback? when(VoidCallback f) => _busy ? null : f;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text(l10n.taskHint),
        ),
        for (final t in a.tasks ?? const <BalanceTask>[])
          SettingsGroup(
            children: [
              ActionRow(
                title: t.name,
                subtitle: balanceTaskText(l10n, a, t),
                label: l10n.balanceChange,
                onPressed: when(() => _edit(a, t)),
              ),
              if (t.state != BalanceTaskState.done)
                ActionRow(
                  title: l10n.taskApproveTitle,
                  label: l10n.taskApprove,
                  onPressed: when(
                    () => _change(
                      (api) => api.taskAnswer(a.sid, t.id, allow: true),
                    ),
                  ),
                ),
              if (t.state == BalanceTaskState.waiting)
                ActionRow(
                  title: l10n.taskNotYet,
                  label: l10n.balanceDeny,
                  onPressed: when(
                    () => _change(
                      (api) => api.taskAnswer(a.sid, t.id, allow: false),
                    ),
                  ),
                ),
              ActionRow(
                title: l10n.taskRemove,
                label: l10n.balanceRemove,
                danger: true,
                onPressed: when(() => _remove(t)),
              ),
            ],
          ),
        SettingsGroup(
          children: [
            ActionRow(
              title: l10n.taskAdd,
              subtitle: balanceTaskLimits(a).isEmpty ? l10n.taskNoLimit : null,
              label: l10n.taskAddShort,
              disabledReason: balanceTaskLimits(a).isEmpty
                  ? l10n.taskNoLimit
                  : null,
              onPressed: when(() => _edit(a)),
            ),
          ],
        ),
      ],
    );
  }
}

class _TaskDialog extends StatefulWidget {
  const _TaskDialog({required this.limits, this.task});
  final List<BalanceRule> limits;
  final BalanceTask? task;

  @override
  State<_TaskDialog> createState() => _TaskDialogState();
}

class _TaskDialogState extends State<_TaskDialog> {
  late final _name = TextEditingController(text: widget.task?.name);
  late int _minutes = widget.task?.minutes ?? 15;
  late bool _daily = widget.task?.daily ?? true;
  // Boş: bilgisayarın günlük süresi.
  late String _app =
      (widget.task != null &&
              widget.limits.any((r) => r.app?.id == widget.task!.app)
          ? widget.task!.app
          : widget.limits.firstOrNull?.app?.id) ??
      '';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final label = Theme.of(context).textTheme.labelLarge;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.task == null ? l10n.taskAdd : l10n.taskEdit),
      content: SizedBox(
        width: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              maxLength: 60,
              autofocus: true,
              decoration: InputDecoration(labelText: l10n.taskName),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            Text(l10n.taskMinutes, style: label),
            const SizedBox(height: 8),
            RcChoice<int>(
              options: {
                for (final m in {10, 15, 20, 30, 60, _minutes}.toList()..sort())
                  m: l10n.breaksMinutes(m),
              },
              value: _minutes,
              onChanged: (m) => setState(() => _minutes = m),
            ),
            if (widget.limits.length > 1) ...[
              const SizedBox(height: 16),
              Text(l10n.taskWhere, style: label),
              const SizedBox(height: 8),
              RcChoice<String>(
                options: {
                  for (final r in widget.limits)
                    r.app?.id ?? '': r.app?.name ?? l10n.childComputer,
                },
                value: _app,
                onChanged: (v) => setState(() => _app = v),
              ),
            ],
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.taskDaily),
              subtitle: Text(l10n.taskDailyHint),
              value: _daily,
              onChanged: (v) => setState(() => _daily = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _name.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop(
                  BalanceTask(
                    id: widget.task?.id ?? 0,
                    name: _name.text.trim(),
                    minutes: _minutes,
                    daily: _daily,
                    app: _app.isEmpty ? null : _app,
                  ),
                ),
          child: Text(l10n.balanceSave),
        ),
      ],
    );
  }
}
