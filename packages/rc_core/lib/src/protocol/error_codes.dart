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
}
