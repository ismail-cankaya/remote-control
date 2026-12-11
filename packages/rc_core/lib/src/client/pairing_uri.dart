/// QR kodundaki eşleştirme URI'si (protocol/README.md §7).
class PairingUri {
  const PairingUri({
    required this.host,
    required this.port,
    required this.deviceId,
    required this.fingerprint,
    required this.secret,
    required this.name,
  });

  final String host;
  final int port;
  final String deviceId;
  final String fingerprint;
  final String secret;
  final String name;

  static final _fp = RegExp(r'^[0-9a-f]{64}$');
  static final _secret = RegExp(r'^[A-Za-z0-9_-]{43}$');

  /// Geçersiz URI'de [FormatException].
  factory PairingUri.parse(String raw) {
    final Uri u;
    try {
      u = Uri.parse(raw.trim());
    } on FormatException {
      throw const FormatException('Geçersiz eşleştirme kodu');
    }
    final q = u.queryParameters;
    final port = int.tryParse(q['port'] ?? '');
    final host = q['host'] ?? '';
    final id = q['id'] ?? '';
    final fp = q['fp'] ?? '';
    final s = q['s'] ?? '';
    if (u.scheme != 'rcontrol' ||
        u.host != 'pair' ||
        q['v'] != '1' ||
        host.isEmpty ||
        id.isEmpty ||
        port == null ||
        port < 1 ||
        port > 65535 ||
        !_fp.hasMatch(fp) ||
        !_secret.hasMatch(s)) {
      throw const FormatException('Geçersiz eşleştirme kodu');
    }
    final name = q['name'] ?? '';
    return PairingUri(
      host: host,
      port: port,
      deviceId: id,
      fingerprint: fp,
      secret: s,
      name: name.isEmpty ? host : name,
    );
  }
}
