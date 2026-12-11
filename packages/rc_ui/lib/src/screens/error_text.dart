import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';

/// İstemci hatasının Türkçe açıklaması.
String describeError(RcLocalizations l10n, Object e) => switch (e) {
  RcPinMismatchException() => l10n.errIdentityChanged,
  RcUnreachableException() => l10n.errUnreachable,
  RcPairingException(reason: 'revoked') => l10n.errRevoked,
  RcPairingException(reason: 'commitment') => l10n.errCommitment,
  RcRemoteException(code: 'unauthorized', remainingAttempts: final int n) =>
    l10n.errWrongCode(n),
  RcRemoteException(code: 'unauthorized') => l10n.errRejected,
  RcRemoteException(code: 'unavailable') => l10n.errBusy,
  RcTimeoutException() => l10n.errTimeout,
  RcConnectionClosedException() => l10n.errClosed,
  FormatException() => l10n.errInvalidQr,
  _ => l10n.errUnexpected,
};
