/// Kumanda istemcisinin hataları. Arayüz bunlara göre Türkçe mesaj seçer.
sealed class RcClientException implements Exception {
  const RcClientException();
}

/// Ajan protokol hatası döndü (`code`: `RcErrorCode`).
final class RcRemoteException extends RcClientException {
  const RcRemoteException(this.code, this.message, [this.data]);
  final String code;
  final String message;
  final Object? data;

  /// `data.reason` (ör. `accessibility`, `notification_policy`, `all_files`, `no_recycle`, `no_session`).
  String? get reason => switch (data) {
    {'reason': final String r} => r,
    _ => null,
  };

  /// Yanlış kod/sır hatasında kalan deneme hakkı (yoksa null).
  int? get remainingAttempts => switch (data) {
    {'remainingAttempts': final int n} => n,
    _ => null,
  };

  /// `locked_out` hatasında yeniden denemeye kalan saniye (yoksa null).
  int? get retryAfter => switch (data) {
    {'retryAfter': final int n} => n,
    _ => null,
  };

  @override
  String toString() => 'RcRemoteException($code: $message)';
}

/// Ajan isteği kullanıcı oturumu olmadığı için yapamadı (`unavailable` +
/// `data.reason: "no_session"`); ör. Geri Dönüşüm Kutusu'na silme.
final class RcNoSessionException extends RcRemoteException {
  const RcNoSessionException(String message, [Object? data])
    : super('unavailable', message, data);

  @override
  String toString() => 'RcNoSessionException($message)';
}

/// Yükleme hedefi var (`overwrite` kapalı) veya aynı hedefe başka yükleme
/// sürüyor (HTTP 409).
final class RcTransferConflict extends RcRemoteException {
  const RcTransferConflict(String message) : super('conflict', message);

  @override
  String toString() => 'RcTransferConflict($message)';
}

/// İstek süresinde yanıt gelmedi.
final class RcTimeoutException extends RcClientException {
  const RcTimeoutException(this.method);
  final String method;
  @override
  String toString() => 'RcTimeoutException($method)';
}

/// Bağlantı kapandı; bekleyen istekler bununla biter.
final class RcConnectionClosedException extends RcClientException {
  const RcConnectionClosedException();
  @override
  String toString() => 'RcConnectionClosedException';
}

/// Ajana ulaşılamadı (kapalı, ağ yok, zaman aşımı, yetkisiz yönetim kanalı).
final class RcUnreachableException extends RcClientException {
  const RcUnreachableException(this.host, this.port, [this.cause]);
  final String host;
  final int port;
  final Object? cause;
  @override
  String toString() => 'RcUnreachableException($host:$port, $cause)';
}

/// Ajanın sertifika parmak izi sabitlenenle uyuşmuyor (kimlik değişti veya araya giren var).
final class RcPinMismatchException extends RcClientException {
  const RcPinMismatchException(this.expected, this.actual);
  final String expected;
  final String actual;
  @override
  String toString() =>
      'RcPinMismatchException(beklenen $expected, gelen $actual)';
}

/// Eşleştirme protokolü hatası: `commitment` (taahhüt uyuşmadı), `revoked` (token iptal),
/// `protocol` (beklenmeyen yanıt).
final class RcPairingException extends RcClientException {
  const RcPairingException(this.reason);
  final String reason;
  @override
  String toString() => 'RcPairingException($reason)';
}

/// Ajanın yanıtı beklenen biçimde değil (eksik veya yanlış tipli alan).
final class RcProtocolMismatchException extends RcClientException {
  const RcProtocolMismatchException(this.detail);
  final String detail;
  @override
  String toString() => 'RcProtocolMismatchException($detail)';
}
