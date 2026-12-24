import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';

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

/// Kuralın bugünkü durumu.
String balanceRuleState(RcLocalizations l10n, BalanceRule r) => [
  r.skipped
      ? l10n.balanceSkipped
      : r.over
      ? l10n.balanceOver
      : l10n.balanceLeft(balanceTime(l10n, r.remaining, roundUp: true)),
  if (r.extra > Duration.zero) l10n.balanceExtra(balanceTime(l10n, r.extra)),
].join(' · ');

/// Tepsi satırı. Bilgisayarın sınırı yoksa en az kalan uygulama sınırı, adıyla.
String balanceTrayText(RcLocalizations l10n, BalanceRule r) => r.app != null
    ? '${r.app!.name}: ${balanceRuleState(l10n, r)}'
    : r.skipped
    ? l10n.balanceTraySkipped
    : r.over
    ? l10n.balanceTrayOver
    : l10n.balanceTrayLeft(balanceTime(l10n, r.remaining, roundUp: true));
