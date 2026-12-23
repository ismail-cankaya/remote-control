/// Protokol hata kodları — bkz. `protocol/README.md` §3.
abstract final class RcErrorCode {
  static const String invalidMessage = 'invalid_message';
  static const String unknownMethod = 'unknown_method';
  static const String invalidParams = 'invalid_params';
  static const String unauthorized = 'unauthorized';
  static const String permissionDenied = 'permission_denied';
  static const String unsupportedVersion = 'unsupported_version';
  static const String unavailable = 'unavailable';
  static const String internal = 'internal';
  static const String notFound = 'not_found';
  static const String conflict = 'conflict';

  /// Özellik Bluetooth bağlantısında kullanılamaz (ADR-0042).
  static const String transportUnsupported = 'transport_unsupported';
  static const String tooLarge = 'too_large';

  /// README §3'teki tüm kodlar.
  static const List<String> all = [
    invalidMessage,
    unknownMethod,
    invalidParams,
    unauthorized,
    permissionDenied,
    unsupportedVersion,
    unavailable,
    internal,
    notFound,
    conflict,
    transportUnsupported,
    tooLarge,
  ];
}
