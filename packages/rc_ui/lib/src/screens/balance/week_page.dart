import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/balance.dart';
import '../../widgets/settings_group.dart';
import '../error_text.dart';
import 'balance_text.dart';
import 'categories.dart';

/// Haftalık özet (5.6.12, ADR-0081).
class WeekPage extends ConsumerStatefulWidget {
  const WeekPage({
    super.key,
    required this.deviceId,
    required this.sid,
    required this.name,
  });
  final String? deviceId;
  final String sid, name;

  @override
  ConsumerState<WeekPage> createState() => _WeekPageState();
}

class _WeekPageState extends ConsumerState<WeekPage> {
  int _back = 0;
  BalanceWeek? _week;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load(0);
  }

  Future<void> _load(int back) async {
    setState(() {
      _back = back;
      _week = null;
      _error = null;
    });
    try {
      final w = await ref
          .read(balanceProvider(widget.deviceId).notifier)
          .week(widget.sid, back);
      if (mounted && back == _back) setState(() => _week = w);
    } catch (e) {
      if (mounted && back == _back) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Sağlayıcı sayfa açıkken yaşasın; bağlantı ondadır.
    ref.watch(balanceProvider(widget.deviceId).select((v) => v.hasValue));
    final l10n = RcLocalizations.of(context);
    final w = _week;
    final loc = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.weekTitle(widget.name))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Align(
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(
              width: 760,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left),
                        tooltip: l10n.weekOlder,
                        onPressed: _back >= (w?.weeksBack ?? 0)
                            ? null
                            : () => _load(_back + 1),
                      ),
                      Expanded(
                        child: Text(
                          w == null || w.days.isEmpty
                              ? ''
                              : '${loc.formatShortMonthDay(w.days.first.day)} – ${loc.formatShortMonthDay(w.days.last.day)}',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right),
                        tooltip: l10n.weekNewer,
                        onPressed: _back == 0 ? null : () => _load(_back - 1),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_error case final e?)
                    SettingsGroup(
                      children: [
                        ActionRow(
                          title: describeActionError(l10n, e),
                          label: l10n.retry,
                          onPressed: () => _load(_back),
                        ),
                      ],
                    )
                  else if (w == null)
                    const LinearProgressIndicator()
                  else
                    ..._body(l10n, w),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _body(RcLocalizations l10n, BalanceWeek w) {
    final most = w.days.fold(Duration.zero, (m, d) => d.used > m ? d.used : m);
    final categories = [
      for (final c in BalanceCategory.values)
        if (w.categories[c] case final d?) (c, d),
    ];
    return [
      SettingsGroup(
        children: [
          ValueRow(title: l10n.weekTotal, value: balanceTime(l10n, w.total)),
          ValueRow(
            title: l10n.weekAverage,
            value: balanceTime(l10n, w.total ~/ w.days.length),
          ),
          ValueRow(
            title: l10n.weekPrevious,
            value: balanceTime(l10n, w.previous),
          ),
          if (w.extra > Duration.zero)
            ValueRow(title: l10n.weekExtra, value: balanceTime(l10n, w.extra)),
        ],
      ),
      if (w.off > Duration.zero)
        SettingsGroup(
          children: [
            SettingRow(
              leading: const Icon(Icons.warning_amber_outlined),
              title: l10n.weekOff(balanceTime(l10n, w.off)),
              subtitle: l10n.weekOffHint,
            ),
          ],
        ),
      SettingsGroup(
        title: l10n.weekDays,
        children: [for (final d in w.days) _DayRow(day: d, most: most)],
      ),
      if (categories.isNotEmpty)
        SettingsGroup(
          title: l10n.weekCategories,
          children: [
            for (final (c, d) in categories)
              ValueRow(
                title: balanceCategoryName(l10n, c),
                value: balanceTime(l10n, d),
              ),
          ],
        ),
      if (w.apps.isNotEmpty)
        SettingsGroup(
          title: l10n.weekApps,
          children: [
            for (final x in w.apps)
              ValueRow(
                title: x.name,
                value: x.used.inMinutes == 0
                    ? l10n.balanceUnderMinute
                    : balanceTime(l10n, x.used),
              ),
          ],
        ),
    ];
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({required this.day, required this.most});
  final BalanceDay day;
  final Duration most;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final notes = [
      if (day.extra > Duration.zero)
        l10n.weekDayExtra(balanceTime(l10n, day.extra)),
      if (day.off > Duration.zero) l10n.weekDayOff(balanceTime(l10n, day.off)),
    ];
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    MaterialLocalizations.of(context).formatMediumDate(day.day),
                  ),
                ),
                Text(balanceTime(l10n, day.used), style: text.labelLarge),
              ],
            ),
            const SizedBox(height: 6),
            ExcludeSemantics(
              child: LinearProgressIndicator(
                value: most == Duration.zero
                    ? 0
                    : day.used.inSeconds / most.inSeconds,
                minHeight: 6,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(notes.join(' · '), style: text.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}
