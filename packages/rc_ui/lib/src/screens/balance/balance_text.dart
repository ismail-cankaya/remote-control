import 'package:intl/intl.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../settings/automation_settings.dart' show automationDays;

/// "1 sa 20 dk", "45 dk"; [roundUp]: kalan sürede 30 saniye "1 dk" görünür.
String balanceTime(RcLocalizations l10n, Duration d, {bool roundUp = false}) {
  final total = roundUp ? (d.inSeconds + 59) ~/ 60 : d.inMinutes;
  final h = total ~/ 60, m = total % 60;
  if (h == 0) return l10n.balanceMinutes(m);
  return m == 0 ? l10n.balanceHours(h) : l10n.balanceHoursMinutes(h, m);
}

/// Eylemin seçim ekranındaki açıklaması; [app]: sınır bir uygulamaya.
String? balanceActionHint(
  RcLocalizations l10n,
  BalanceAction a, {
  required bool app,
}) => switch (a) {
  BalanceAction.warn => null,
  BalanceAction.lock => app ? l10n.balanceAppLockHint : null,
  BalanceAction.dim => app ? l10n.balanceAppDimHint : l10n.balanceDimHint,
  BalanceAction.sleep => l10n.balanceSleepHint,
};

String balanceActionText(RcLocalizations l10n, BalanceAction a) => switch (a) {
  BalanceAction.warn => l10n.balanceActionWarn,
  BalanceAction.lock => l10n.balanceActionLock,
  BalanceAction.dim => l10n.balanceActionDim,
  BalanceAction.sleep => l10n.balanceActionSleep,
};

/// Bilgisayarın saatiyle bir an: bugünse "21:00", değilse "Çar 09:00". [day] sayılan gün.
String balanceWhen(RcLocalizations l10n, DateTime t, String day) => DateFormat(
  DateFormat('yyyy-MM-dd').format(t) == day ? 'HH:mm' : 'E HH:mm',
  l10n.localeName,
).format(t);

/// "Hafta içi 09:00–21:00".
String balanceWindowText(RcLocalizations l10n, BalanceWindow w) =>
    '${automationDays(l10n, w.days)} ${w.from}–${w.to}';

String _hoursState(
  RcLocalizations l10n,
  bool over,
  DateTime? until,
  String day,
) => until == null
    ? l10n.balanceNowNone
    : over
    ? l10n.balanceHoursClosed(balanceWhen(l10n, until, day))
    : l10n.balanceHoursOpen(balanceWhen(l10n, until, day));

/// Ödev saatleri ve şimdiki durum.
String balanceHomeworkText(
  RcLocalizations l10n,
  BalanceHomework h,
  String day,
) => [
  for (final w in h.windows) balanceWindowText(l10n, w),
  if (h.skipped)
    l10n.balanceSkipped
  else if (h.until case final t?)
    l10n.homeworkOn(balanceWhen(l10n, t, day)),
].join('\n');

/// Şu an geçerli kural; bilgisayarda uygulananla aynıdır.
String balanceNowText(RcLocalizations l10n, BalanceNow n, String day) {
  final state = n.over
      ? l10n.balanceOver
      : l10n.balanceLeft(balanceTime(l10n, n.remaining, roundUp: true));
  return switch (n.reason) {
    BalanceReason.none => l10n.balanceNowNone,
    BalanceReason.exempt => l10n.balanceNowExempt(n.app ?? ''),
    BalanceReason.dayOff => l10n.balanceNowDayOff,
    BalanceReason.skipped => l10n.balanceNowSkipped,
    BalanceReason.parent => l10n.balanceNowParent,
    BalanceReason.paused => l10n.balanceNowPaused,
    BalanceReason.blocked => l10n.balanceNowBlocked(n.app ?? ''),
    BalanceReason.homework => l10n.balanceNowHomework(n.app ?? ''),
    BalanceReason.rest => l10n.balanceNowRest,
    BalanceReason.hours => _hoursState(l10n, n.over, n.until, day),
    BalanceReason.limit =>
      n.app == null
          ? l10n.balanceNowLimit(state)
          : l10n.balanceNowAppLimit(n.app!, state),
  };
}

/// Kuralın bugünkü durumu; [day] sayılan gün.
String balanceRuleState(
  RcLocalizations l10n,
  BalanceRule r, [
  String day = '',
]) => [
  r.exempt
      ? l10n.balanceNotCounted
      : r.skipped || r.off
      ? l10n.balanceSkipped
      : r.isHours
      ? _hoursState(l10n, r.over, r.until, day)
      : r.over
      ? l10n.balanceOver
      : l10n.balanceLeft(balanceTime(l10n, r.remaining, roundUp: true)),
  if (r.extra > Duration.zero) l10n.balanceExtra(balanceTime(l10n, r.extra)),
].join(' · ');

/// Tepsi satırı. Bilgisayarın sınırı yoksa en az kalan uygulama sınırı, adıyla.
String balanceTrayText(
  RcLocalizations l10n,
  BalanceRule r, [
  String day = '',
]) => r.app != null
    ? '${r.app!.name}: ${balanceRuleState(l10n, r)}'
    : r.skipped || r.off
    ? l10n.balanceTraySkipped
    : r.isHours
    ? _hoursState(l10n, r.over, r.until, day)
    : r.over
    ? l10n.balanceTrayOver
    : l10n.balanceTrayLeft(balanceTime(l10n, r.remaining, roundUp: true));
