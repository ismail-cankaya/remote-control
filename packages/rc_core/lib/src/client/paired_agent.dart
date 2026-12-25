/// `guestUntil` alanı; yoksa null. Alan var ama okunamıyorsa süresi dolmuş sayılır: misafir tam
/// eşleşmiş görünmesin.
DateTime? parseGuestUntil(Map<String, Object?> j) => switch (j['guestUntil']) {
  null => null,
  final Object v =>
    DateTime.tryParse('$v') ?? DateTime.fromMillisecondsSinceEpoch(0),
};

/// Ajanın bir ağ adresi.
typedef AgentAddress = ({String host, int port});

/// Eşleşmiş bir ajanın kumandada saklanan kaydı (token dahil — güvenli depoda tutulur).
///
/// [host]/[port] birincil (son başarılı ya da ağda son bulunan) adrestir; [altAddresses]
/// cihazın bilinen diğer adresleridir (ör. evde yerel IP, dışarıda Tailscale IP'si).
/// Bağlanırken hepsi denenir. Kullanıcının eklediği ya da adlandırdığı adresler
/// ([keptAddresses]) kendiliğinden silinmez; öğrenilenlerin son [maxLearnedAddresses]
/// tanesi tutulur (ADR-0062). Kimlik [fingerprint] ile sabitlendiği için adres listesi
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
    this.keptAddresses = const {},
    this.addressNames = const {},
    this.platform,
    this.osVersion,
    this.customName,
    this.bluetoothAddress,
    this.guestUntil,
  });

  /// Kendiliğinden öğrenilen en çok kaç adres tutulur (birincil dahil; en eskisi düşer).
  static const maxLearnedAddresses = 5;

  final String deviceId;
  final String name;
  final String host;
  final int port;
  final String fingerprint;
  final String token;
  final List<AgentAddress> altAddresses;

  /// Kullanıcının koruduğu adresler: sınıra girmez, yalnız kullanıcı siler.
  final Set<AgentAddress> keptAddresses;

  /// Kullanıcının adreslere verdiği adlar (Ev, Tailscale).
  final Map<AgentAddress, String> addressNames;

  /// Cihazın türü (`windows`, `android`) ve işletim sistemi; ilk bağlantıda öğrenilir.
  final String? platform;
  final String? osVersion;

  /// Kullanıcının verdiği görünen ad; yoksa cihazın kendi adı ([name]).
  final String? customName;

  /// Ajanın Bluetooth adresi; bağlantı sırasında ajandan öğrenilir (ADR-0042).
  final String? bluetoothAddress;

  /// Doluysa bu cihazda misafiriz: o ana dek yalnız ekranı izleyebiliriz (ADR-0097).
  final DateTime? guestUntil;
  bool get guest => guestUntil != null;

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

  /// Birincil adrese verilen ad; yoksa null.
  String? get primaryName => addressNames[(host: host, port: port)];

  /// Birincil adresin adı, yoksa kendisi.
  String get primaryLabel => primaryName ?? '$host:$port';

  PairedAgent copyWith({
    String? name,
    String? host,
    int? port,
    List<AgentAddress>? altAddresses,
    Set<AgentAddress>? keptAddresses,
    Map<AgentAddress, String>? addressNames,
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
    keptAddresses: keptAddresses ?? this.keptAddresses,
    addressNames: addressNames ?? this.addressNames,
    platform: platform ?? this.platform,
    osVersion: osVersion ?? this.osVersion,
    customName: customName == null ? this.customName : customName(),
    bluetoothAddress: bluetoothAddress ?? this.bluetoothAddress,
    guestUntil: guestUntil,
  );

  /// [address]'i birincil yapar; eski birincil ek adreslerin başına geçer.
  PairedAgent withPrimary(AgentAddress address) =>
      _withAddresses([address, ...addresses]);

  /// Öğrenilen ek adres: birincilin hemen ardına girer; sınır aşılınca önce eskiler düşer.
  PairedAgent withExtra(AgentAddress address) =>
      _withAddresses([addresses.first, address, ...addresses.skip(1)]);

  /// Kullanıcının elle eklediği adres; öğrenilmiş bir adresse yalnız korumaya alınır.
  PairedAgent withKept(AgentAddress address, {String? name}) {
    final kept = copyWith(keptAddresses: {...keptAddresses, address});
    final out = addresses.contains(address) ? kept : kept.withExtra(address);
    return name == null ? out : out.withAddressName(address, name);
  }

  /// [address]'e ad verir; null adı kaldırır. Adlandırılan adres korunur, bilinmeyen
  /// adreste değişmez.
  PairedAgent withAddressName(AgentAddress address, String? name) {
    if (!addresses.contains(address)) return this;
    return copyWith(
      keptAddresses: name == null ? null : {...keptAddresses, address},
      addressNames: {...addressNames, address: ?name}
        ..removeWhere((a, _) => a == address && name == null),
    );
  }

  /// Ek adresleri [more] ile birleştirir (birincil değişmez).
  PairedAgent mergeAddresses(Iterable<AgentAddress> more) =>
      _withAddresses([...addresses, ...more]);

  /// Yeniden eşleştirmede [old] kaydının adreslerini, korumalarını ve adlarını alır.
  PairedAgent inheritAddresses(PairedAgent old) => copyWith(
    keptAddresses: {...old.keptAddresses, ...keptAddresses},
    addressNames: {...old.addressNames, ...addressNames},
  ).mergeAddresses(old.addresses);

  /// [address]'i listeden çıkarır; tek adres kaldıysa değişmez.
  PairedAgent withoutAddress(AgentAddress address) {
    final rest = [
      for (final a in addresses)
        if (a != address) a,
    ];
    return rest.isEmpty ? this : _withAddresses(rest);
  }

  PairedAgent _withAddresses(List<AgentAddress> all) {
    final out = <AgentAddress>{};
    var learned = 0;
    for (final a in all) {
      if (out.contains(a)) continue;
      if (keptAddresses.contains(a) || learned++ < maxLearnedAddresses) {
        out.add(a);
      }
    }
    final primary = out.first;
    return copyWith(
      host: primary.host,
      port: primary.port,
      altAddresses: out.skip(1).toList(),
      keptAddresses: keptAddresses.intersection(out),
      addressNames: {
        for (final e in addressNames.entries)
          if (out.contains(e.key)) e.key: e.value,
      },
    );
  }

  static Map<String, Object?> _addressJson(AgentAddress a) => {
    'host': a.host,
    'port': a.port,
  };

  static List<AgentAddress> _addressList(Object? v) => [
    if (v case final List<Object?> list)
      for (final e in list)
        if (e case {'host': final String h, 'port': final int p})
          (host: h, port: p),
  ];

  Map<String, Object?> toJson() => {
    'deviceId': deviceId,
    'name': name,
    'host': host,
    'port': port,
    'fingerprint': fingerprint,
    'token': token,
    if (altAddresses.isNotEmpty)
      'altAddresses': [for (final a in altAddresses) _addressJson(a)],
    // Boşken de yazılır: alanın yokluğu 2.6 öncesinin kaydıdır.
    'keptAddresses': [for (final a in keptAddresses) _addressJson(a)],
    if (addressNames.isNotEmpty)
      'addressNames': [
        for (final e in addressNames.entries)
          {..._addressJson(e.key), 'name': e.value},
      ],
    'platform': ?platform,
    'osVersion': ?osVersion,
    'customName': ?customName,
    'bluetoothAddress': ?bluetoothAddress,
    'guestUntil': ?guestUntil?.toUtc().toIso8601String(),
  };

  static String? _text(Object? v) => v is String && v.isNotEmpty ? v : null;

  /// `altAddresses` ve sonraki alanları olmayan eski kayıtlar da okunur; bozuk ek adres atlanır.
  /// 2.6 öncesinin kaydında elle eklenenler işaretli değildir: hiçbiri kaybolmasın diye
  /// kayıtlı adreslerin hepsi korunur.
  factory PairedAgent.fromJson(Map<String, Object?> j) {
    final host = j['host'] as String;
    final port = j['port'] as int;
    final alt = _addressList(j['altAddresses']);
    return PairedAgent(
      deviceId: j['deviceId'] as String,
      name: j['name'] as String,
      host: host,
      port: port,
      fingerprint: j['fingerprint'] as String,
      token: j['token'] as String,
      altAddresses: alt,
      keptAddresses: j.containsKey('keptAddresses')
          ? _addressList(j['keptAddresses']).toSet()
          : {(host: host, port: port), ...alt},
      addressNames: {
        if (j['addressNames'] case final List<Object?> list)
          for (final e in list)
            if (e
                case {
                  'host': final String h,
                  'port': final int p,
                  'name': final String n,
                }
                when n.isNotEmpty)
              (host: h, port: p): n,
      },
      platform: _text(j['platform']),
      osVersion: _text(j['osVersion']),
      customName: _text(j['customName']),
      bluetoothAddress: _text(j['bluetoothAddress']),
      guestUntil: parseGuestUntil(j),
    );
  }
}
