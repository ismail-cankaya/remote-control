import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';

/// İstemci hatasının açıklaması: ne oldu + ne yapılmalı. Ham `toString()`
/// arayüze çıkmaz. [RcClientException] mühürlü olduğundan yeni bir hata türü
/// eklenince bu eşleme derlenmez (kapsamlı `switch`).
///
/// Eşleştirme dışı bağlamdır: `unauthorized` "eşleşme kaldırılmış", `unavailable`
/// "şu an yapılamıyor" demektir. Eşleştirme ekranları [describePairingError] kullanır.
String describeError(RcLocalizations l10n, Object e) => switch (e) {
  RcClientException() => _client(l10n, e),
  FormatException() => l10n.errInvalidQr,
  _ => l10n.errUnexpected,
};

/// Eşleştirme akışının (kod girme, QR, SAS onayı) hata metni.
String describePairingError(RcLocalizations l10n, Object e) => switch (e) {
  RcRemoteException(
    code: RcErrorCode.unauthorized,
    remainingAttempts: final int n,
  ) =>
    l10n.errWrongCode(n),
  RcRemoteException(code: RcErrorCode.unauthorized) => l10n.errRejected,
  RcRemoteException(code: RcErrorCode.unavailable) => l10n.errBusy,
  _ => describeError(l10n, e),
};

/// Ajanın kendi Türkçe açıklamasının kullanıcıya gösterilebildiği kodlar (ör. "Bu
/// konuma erişim yasak", "Bulunamadı"). Diğerleri (`invalid_params`, `unknown_method`,
/// `unsupported_version` …) teknik ayrıntı taşır; onlar için kendi metnimiz gösterilir.
const _userFacingCodes = {
  RcErrorCode.permissionDenied,
  RcErrorCode.notFound,
  RcErrorCode.conflict,
  RcErrorCode.unavailable,
  RcErrorCode.internal,
};

/// Panel eylemi hatası: ajanın kullanıcıya yönelik Türkçe açıklaması varsa o,
/// yoksa [describeError]. Ajan yalnız Türkçe yazar; başka dilde hep kendi metnimiz.
String describeActionError(RcLocalizations l10n, Object e) => switch (e) {
  RcRemoteException(:final code, :final message)
      when l10n.localeName == 'tr' &&
          message.isNotEmpty &&
          _userFacingCodes.contains(code) =>
    message,
  _ => describeError(l10n, e),
};

/// Ctrl+Alt+Del gönderme hatası: izin kapalı ya da karşı sürüm eski (0.8.0 öncesi).
String describeSasError(RcLocalizations l10n, Object e) => switch (e) {
  RcRemoteException(reason: 'sas_not_allowed') => l10n.errSasNotAllowed,
  RcRemoteException(code: RcErrorCode.unknownMethod) => l10n.errSasUnsupported,
  _ => describeActionError(l10n, e),
};

String _client(RcLocalizations l10n, RcClientException e) => switch (e) {
  RcRemoteException() => _remote(l10n, e),
  RcTimeoutException() => l10n.errTimeout,
  RcConnectionClosedException() => l10n.errClosed,
  RcUnreachableException() => l10n.errUnreachable,
  RcPinMismatchException() => l10n.errIdentityChanged,
  RcPairingException(reason: 'revoked') => l10n.errRevoked,
  RcPairingException(reason: 'commitment') => l10n.errCommitment,
  RcPairingException() => l10n.errPairingFailed,
  RcProtocolMismatchException() => l10n.errProtocol,
};

String _remote(RcLocalizations l10n, RcRemoteException e) => switch (e) {
  RcNoSessionException() => l10n.errNoSession,
  RcTransferConflict() => l10n.errConflict,
  RcRemoteException(reason: 'no_session') => l10n.errNoSession,
  RcRemoteException(reason: 'admin_required') => l10n.errAdminRequired,
  RcRemoteException(reason: 'guest') => l10n.errGuestOnly,
  RcRemoteException(reason: 'strict') => l10n.errGuestStrict,
  RcRemoteException(reason: 'already_paired') => l10n.errAlreadyPaired,
  RcRemoteException(code: RcErrorCode.unauthorized) => l10n.errNotPaired,
  RcRemoteException(code: RcErrorCode.unsupportedVersion) => l10n.errVersion,
  RcRemoteException(
    code: RcErrorCode.invalidMessage ||
        RcErrorCode.invalidParams ||
        RcErrorCode.unknownMethod,
  ) =>
    l10n.errBadRequest,
  RcRemoteException(code: RcErrorCode.permissionDenied) => l10n.errPermission,
  RcRemoteException(code: RcErrorCode.notFound) => l10n.errNotFound,
  RcRemoteException(code: RcErrorCode.conflict) => l10n.errConflict,
  RcRemoteException(code: RcErrorCode.unavailable) => l10n.errUnavailable,
  RcRemoteException(code: RcErrorCode.internal) => l10n.errInternal,
  RcRemoteException(
    code: RcErrorCode.transportUnsupported || RcErrorCode.tooLarge,
  ) =>
    l10n.errNeedsNetwork,
  // Bilinmeyen (gelecekteki) bir kod.
  RcRemoteException() => l10n.errUnexpected,
};
