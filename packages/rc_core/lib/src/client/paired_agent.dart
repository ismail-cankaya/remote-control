/// Ajanın bir ağ adresi.
typedef AgentAddress = ({String host, int port});

/// Eşleşmiş bir ajanın kumandada saklanan kaydı (token dahil — güvenli depoda tutulur).
///
/// [host]/[port] birincil (son başarılı ya da ağda son bulunan) adrestir; [altAddresses]
/// cihazın bilinen diğer adresleridir (ör. evde yerel IP, dışarıda Tailscale IP'si).
/// Bağlanırken hepsi denenir. Kimlik [fingerprint] ile sabitlendiği için adres listesi
/// güvenliği değiştirmez.
class PairedAgent {
  const PairedAgent({
    required this.deviceId,
    required this.name,
    required this.host,
    required this.port,
    required this.fingerprint,
    required this.token,
    this.altAddresses = const [],
  });

  /// En çok kaç ek adres tutulur (en eskisi düşer).
  static const maxAltAddresses = 4;

  final String deviceId;
  final String name;
  final String host;
  final int port;
  final String fingerprint;
  final String token;
  final List<AgentAddress> altAddresses;

  /// Birincil adres önde, tekrarsız bütün adresler.
  List<AgentAddress> get addresses {
    final out = <AgentAddress>[(host: host, port: port)];
    for (final a in altAddresses) {
      if (!out.contains(a)) out.add(a);
    }
    return out;
  }

  PairedAgent copyWith({String? name, String? host, int? port}) => PairedAgent(
    deviceId: deviceId,
    name: name ?? this.name,
    host: host ?? this.host,
    port: port ?? this.port,
    fingerprint: fingerprint,
    token: token,
    altAddresses: altAddresses,
  );

  /// [address]'i birincil yapar; eski birincil ek adreslerin başına geçer.
  PairedAgent withPrimary(AgentAddress address) =>
      _withAddresses([address, ...addresses]);

  /// Ek adresleri [more] ile birleştirir (birincil değişmez); ör. yeniden eşleştirmede
  /// eski kaydın adresleri korunur.
  PairedAgent mergeAddresses(Iterable<AgentAddress> more) =>
      _withAddresses([...addresses, ...more]);

  PairedAgent _withAddresses(List<AgentAddress> all) {
    final unique = <AgentAddress>[];
    for (final a in all) {
      if (!unique.contains(a)) unique.add(a);
    }
    final primary = unique.first;
    return PairedAgent(
      deviceId: deviceId,
      name: name,
      host: primary.host,
      port: primary.port,
      fingerprint: fingerprint,
      token: token,
      altAddresses: unique.skip(1).take(maxAltAddresses).toList(),
    );
  }

  Map<String, Object?> toJson() => {
    'deviceId': deviceId,
    'name': name,
    'host': host,
    'port': port,
    'fingerprint': fingerprint,
    'token': token,
    if (altAddresses.isNotEmpty)
      'altAddresses': [
        for (final a in altAddresses) {'host': a.host, 'port': a.port},
      ],
  };

  /// `altAddresses` olmayan eski kayıtlar da okunur; bozuk ek adres atlanır.
  factory PairedAgent.fromJson(Map<String, Object?> j) => PairedAgent(
    deviceId: j['deviceId'] as String,
    name: j['name'] as String,
    host: j['host'] as String,
    port: j['port'] as int,
    fingerprint: j['fingerprint'] as String,
    token: j['token'] as String,
    altAddresses: [
      if (j['altAddresses'] case final List<Object?> list)
        for (final e in list)
          if (e case {'host': final String h, 'port': final int p})
            (host: h, port: p),
    ],
  );
}
