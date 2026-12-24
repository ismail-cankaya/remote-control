import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';

/// Haftanın gününün kısa adı; 1 pazartesi, 7 pazar. (5 Ocak 2026 pazartesidir.)
String weekdayName(RcLocalizations l10n, int d) =>
    DateFormat.E(l10n.localeName).format(DateTime(2026, 1, 4 + d));

/// Gün seçimi; [onToggle] seçimi [days] üzerinde değiştirir.
class WeekdayChips extends StatelessWidget {
  const WeekdayChips({super.key, required this.days, required this.onToggle});
  final Set<int> days;
  final void Function(int day, bool on) onToggle;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (var d = 1; d <= 7; d++)
        FilterChip(
          label: Text(weekdayName(RcLocalizations.of(context), d)),
          selected: days.contains(d),
          onSelected: (on) => onToggle(d, on),
        ),
    ],
  );
}

/// 24 saatlik saat seçimi; vazgeçilirse null.
Future<TimeOfDay?> pickClock(BuildContext context, TimeOfDay initial) =>
    showTimePicker(
      context: context,
      initialTime: initial,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );

/// "09:05".
String clockText(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:'
    '${t.minute.toString().padLeft(2, '0')}';
