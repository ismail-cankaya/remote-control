import '../l10n/rc_localizations.dart';

/// "1 sa 20 dk", "45 dk"; [roundUp]: kalan sürede 30 saniye "1 dk" görünür.
String durationText(RcLocalizations l10n, Duration d, {bool roundUp = false}) {
  final total = roundUp ? (d.inSeconds + 59) ~/ 60 : d.inMinutes;
  final h = total ~/ 60, m = total % 60;
  if (h == 0) return l10n.balanceMinutes(m);
  return m == 0 ? l10n.balanceHours(h) : l10n.balanceHoursMinutes(h, m);
}
