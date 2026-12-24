import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/balance.dart';
import '../../widgets/admin_mode.dart';
import '../../widgets/settings_group.dart';

/// Tatiller (5.6.3, ADR-0072); bilgisayardaki bütün hesaplara ortaktır.
class HolidayGroup extends ConsumerStatefulWidget {
  const HolidayGroup({
    super.key,
    required this.deviceId,
    required this.holidays,
  });
  final String? deviceId;
  final List<BalanceHoliday> holidays;

  @override
  ConsumerState<HolidayGroup> createState() => _HolidayGroupState();
}

class _HolidayGroupState extends ConsumerState<HolidayGroup> {
  bool _busy = false;

  Future<void> _save(List<BalanceHoliday> list) async {
    setState(() => _busy = true);
    final n = ref.read(balanceProvider(widget.deviceId).notifier);
    await saveSetting(
      context,
      () => withAdminMode(
        context,
        widget.deviceId,
        () => n.change((api) => api.holidays(list)),
      ),
    );
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _add() async {
    final l10n = RcLocalizations.of(context);
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 1, now.month, now.day),
      helpText: l10n.balanceHolidayPick,
    );
    if (r == null || !mounted) return;
    final h = BalanceHoliday(r.start, r.end);
    final error = h.days > BalanceHoliday.maxDays
        ? l10n.balanceHolidayLong(BalanceHoliday.maxDays)
        : widget.holidays.any(h.overlaps)
        ? l10n.balanceHolidayOverlap
        : null;
    if (error != null) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    await _save([...widget.holidays, h]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final f = DateFormat('d MMMM', l10n.localeName);
    return SettingsGroup(
      title: l10n.balanceHolidays,
      children: [
        for (final h in widget.holidays)
          ActionRow(
            title: h.days == 1
                ? f.format(h.first)
                : '${f.format(h.first)} – ${f.format(h.last)}',
            label: l10n.balanceRemove,
            danger: true,
            onPressed: _busy
                ? null
                : () => _save([
                    for (final x in widget.holidays)
                      if (!identical(x, h)) x,
                  ]),
          ),
        ActionRow(
          title: l10n.balanceHolidayAdd,
          subtitle: l10n.balanceHolidayHint,
          label: l10n.balancePick,
          onPressed: _busy ? null : _add,
        ),
      ],
    );
  }
}
