import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../widgets/settings_group.dart';
import '../../widgets/weekdays.dart';
import '../settings/automation_settings.dart' show automationDays;
import 'balance_text.dart';

enum _Mode { same, week, each }

/// Sınırın günlere göre süresi (5.6.3): her gün aynı, hafta içi ve hafta sonu ya da her güne ayrı.
/// 0: o gün sınır yok.
class DayLimits {
  DayLimits.of(BalanceRule? rule, int fallback)
    : days = [
        for (var d = 1; d <= 7; d++)
          rule == null
              ? fallback
              : rule.offDays.contains(d)
              ? 0
              : rule.minutesOn(d),
      ] {
    _mode = _equal(0, 7) && days.first > 0
        ? _Mode.same
        : _equal(0, 5) && _equal(5, 7)
        ? _Mode.week
        : _Mode.each;
  }
  final List<int> days;
  late _Mode _mode;

  bool _equal(int from, int to) =>
      days.sublist(from, to).every((m) => m == days[from]);
  bool get same => _mode == _Mode.same;

  /// Hiçbir gün sınır yoksa kaydedilecek bir şey yoktur.
  bool get valid => same || days.any((m) => m > 0);

  /// Bütün günlere [all] konmuşken geçerli süre odur; değilse kendi süresi olmayan günün süresi.
  int minutes(int all) => same ? all : days.firstWhere((m) => m > 0);
  List<int> get offDays => [
    if (!same)
      for (var d = 1; d <= 7; d++)
        if (days[d - 1] == 0) d,
  ];
  List<int> get dayMinutes => same ? List.filled(7, 0) : [...days];
}

/// [DayLimits] seçimi. [minutes] bütün günlere konan süre; [child] onun seçicisi.
class DayLimitsPicker extends StatelessWidget {
  const DayLimitsPicker({
    super.key,
    required this.value,
    required this.minutes,
    required this.onChanged,
    required this.child,
  });
  final DayLimits value;
  final int minutes;
  final VoidCallback onChanged;
  final Widget child;

  static const _steps = [
    0, 15, 30, 45, 60, 75, 90, 105, 120, 150, 180, 210, 240, 300, 360, 480,
    600, 720, 960, 1440, //
  ];

  void _setMode(_Mode m) {
    final days = value.days;
    if (value.same) days.fillRange(0, 7, minutes);
    if (m == _Mode.week) {
      days
        ..fillRange(1, 5, days[0])
        ..fillRange(6, 7, days[5]);
    }
    value._mode = m;
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    Widget row(String label, int from, int to) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: DropdownButtonFormField<int>(
        key: ValueKey(('balanceDay', from, value.days[from])),
        initialValue: value.days[from],
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final m in {..._steps, value.days[from]}.toList()..sort())
            DropdownMenuItem(
              value: m,
              child: Text(
                m == 0
                    ? l10n.balanceDayFree
                    : balanceTime(l10n, Duration(minutes: m)),
              ),
            ),
        ],
        onChanged: (m) {
          value.days.fillRange(from, to, m!);
          onChanged();
        },
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RcChoice<_Mode>(
          options: {
            _Mode.same: l10n.balanceDaysSame,
            _Mode.week: l10n.balanceDaysWeek,
            _Mode.each: l10n.balanceDaysEach,
          },
          value: value._mode,
          onChanged: _setMode,
        ),
        const SizedBox(height: 12),
        ...switch (value._mode) {
          _Mode.same => [child],
          _Mode.week => [
            row(l10n.balanceDaysSchool, 0, 5),
            row(l10n.balanceDaysWeekend, 5, 7),
          ],
          _Mode.each => [
            for (var d = 1; d <= 7; d++) row(weekdayName(l10n, d), d - 1, d),
          ],
        },
        if (!value.valid) ...[
          const SizedBox(height: 8),
          Text(l10n.balanceDaysNone),
        ],
      ],
    );
  }
}

/// "Hafta içi 1 sa, Cmt, Paz 2 sa"; bütün günler aynıysa null.
String? balanceDaysText(RcLocalizations l10n, BalanceRule r) {
  if (r.dayMinutes.every((m) => m == 0)) return null;
  final groups = <int, List<int>>{};
  for (var d = 1; d <= 7; d++) {
    if (!r.offDays.contains(d)) (groups[r.minutesOn(d)] ??= []).add(d);
  }
  return [
    for (final MapEntry(key: m, value: days) in groups.entries)
      '${automationDays(l10n, days)}: ${balanceTime(l10n, Duration(minutes: m))}',
  ].join(' · ');
}
