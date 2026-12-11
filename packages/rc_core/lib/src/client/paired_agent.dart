/// Eşleşmiş bir ajanın kumandada saklanan kaydı (token dahil — güvenli depoda tutulur).
class PairedAgent {
  const PairedAgent({
    required this.deviceId,
    required this.name,
    required this.host,
    required this.port,
    required this.fingerprint,
    required this.token,
  });

  final String deviceId;
  final String name;
  final String host;
  final int port;
  final String fingerprint;
  final String token;

  PairedAgent copyWith({String? name, String? host, int? port}) => PairedAgent(
    deviceId: deviceId,
    name: name ?? this.name,
    host: host ?? this.host,
    port: port ?? this.port,
    fingerprint: fingerprint,
    token: token,
  );

  Map<String, Object?> toJson() => {
    'deviceId': deviceId,
    'name': name,
    'host': host,
    'port': port,
    'fingerprint': fingerprint,
    'token': token,
  };

  factory PairedAgent.fromJson(Map<String, Object?> j) => PairedAgent(
    deviceId: j['deviceId'] as String,
    name: j['name'] as String,
    host: j['host'] as String,
    port: j['port'] as int,
    fingerprint: j['fingerprint'] as String,
    token: j['token'] as String,
  );
}
