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
    this.platform,
    this.osVersion,
    this.customName,
    this.bluetoothAddress,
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

  /// Cihazın türü (`windows`, `android`) ve işletim sistemi; ilk bağlantıda öğrenilir.
  final String? platform;
  final String? osVersion;

  /// Kullanıcının verdiği görünen ad; yoksa cihazın kendi adı ([name]).
  final String? customName;

  /// Ajanın Bluetooth adresi; bağlantı sırasında ajandan öğrenilir (ADR-0042).
  final String? bluetoothAddress;

  /// Arayüzde gösterilen ad.
  String get displayName => customName ?? name;

  /// Birincil adres önde, tekrarsız bütün adresler.
  List<AgentAddress> get addresses {
    final out = <AgentAddress>[(host: host, port: port)];
    for (final a in altAddresses) {
      if (!out.contains(a)) out.add(a);
    }
    return out;
  }

  PairedAgent copyWith({
    String? name,
    String? host,
    int? port,
    List<AgentAddress>? altAddresses,
    String? platform,
    String? osVersion,
    String? Function()? customName,
    String? bluetoothAddress,
  }) => PairedAgent(
    deviceId: deviceId,
    name: name ?? this.name,
    host: host ?? this.host,
    port: port ?? this.port,
    fingerprint: fingerprint,
    token: token,
    altAddresses: altAddresses ?? this.altAddresses,
    platform: platform ?? this.platform,
    osVersion: osVersion ?? this.osVersion,
    customName: customName == null ? this.customName : customName(),
    bluetoothAddress: bluetoothAddress ?? this.bluetoothAddress,
  );

  /// [address]'i birincil yapar; eski birincil ek adreslerin başına geçer.
  PairedAgent withPrimary(AgentAddress address) =>
      _withAddresses([address, ...addresses]);

  /// Kullanıcının elle eklediği adres: birincilin hemen ardına girer; sonradan öğrenilen
  /// adresler sınırı aşınca önce eskiler düşer.
  PairedAgent withExtra(AgentAddress address) =>
      _withAddresses([addresses.first, address, ...addresses.skip(1)]);

  /// Ek adresleri [more] ile birleştirir (birincil değişmez); ör. yeniden eşleştirmede
  /// eski kaydın adresleri korunur.
  PairedAgent mergeAddresses(Iterable<AgentAddress> more) =>
      _withAddresses([...addresses, ...more]);

  /// [address]'i listeden çıkarır; tek adres kaldıysa değişmez.
  PairedAgent withoutAddress(AgentAddress address) {
    final rest = [
      for (final a in addresses)
        if (a != address) a,
    ];
    return rest.isEmpty ? this : _withAddresses(rest);
  }

  PairedAgent _withAddresses(List<AgentAddress> all) {
    final unique = <AgentAddress>[];
    for (final a in all) {
      if (!unique.contains(a)) unique.add(a);
    }
    final primary = unique.first;
    return copyWith(
      host: primary.host,
      port: primary.port,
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
    'platform': ?platform,
    'osVersion': ?osVersion,
    'customName': ?customName,
    'bluetoothAddress': ?bluetoothAddress,
  };

  static String? _text(Object? v) => v is String && v.isNotEmpty ? v : null;

  /// `altAddresses` ve sonraki alanları olmayan eski kayıtlar da okunur; bozuk ek adres atlanır.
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
    platform: _text(j['platform']),
    osVersion: _text(j['osVersion']),
    customName: _text(j['customName']),
    bluetoothAddress: _text(j['bluetoothAddress']),
  );
}
