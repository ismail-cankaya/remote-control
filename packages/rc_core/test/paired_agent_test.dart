import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

void main() {
  const a = PairedAgent(
    deviceId: 'd',
    name: 'PC',
    host: '192.168.1.5',
    port: 47800,
    fingerprint: 'fp',
    token: 't',
  );

  test('eski kayıt (altAddresses yok) okunur ve aynı yazılır', () {
    final j = a.toJson();
    expect(j.containsKey('altAddresses'), isFalse);
    final b = PairedAgent.fromJson(j);
    expect(b.addresses, [(host: '192.168.1.5', port: 47800)]);
  });

  test('withPrimary eski birincili ek adres yapar; JSON gidiş-dönüş', () {
    final b = a.withPrimary((host: '100.64.0.7', port: 47800));
    expect(b.host, '100.64.0.7');
    expect(b.altAddresses, [(host: '192.168.1.5', port: 47800)]);
    // Evde yeniden bulununca sıra değişir, adres kaybolmaz.
    final c = b.withPrimary((host: '192.168.1.5', port: 47800));
    expect(c.addresses, [
      (host: '192.168.1.5', port: 47800),
      (host: '100.64.0.7', port: 47800),
    ]);
    expect(PairedAgent.fromJson(c.toJson()).addresses, c.addresses);
  });

  AgentAddress ip(int i) => (host: '10.0.0.$i', port: 47800);

  test('öğrenilen adreslerin son 5 tanesi tutulur, tekrar yok', () {
    var b = a;
    for (var i = 0; i < 10; i++) {
      b = b.withPrimary(ip(i));
    }
    expect(b.addresses, [for (var i = 9; i > 4; i--) ip(i)]);
  });

  test('elle eklenenler sınırsız ve öğrenilenler gelince düşmez', () {
    var b = a;
    for (var i = 0; i < 12; i++) {
      b = b.withKept(ip(i));
    }
    expect(b.addresses, hasLength(13));
    for (var i = 100; i < 110; i++) {
      b = b.withPrimary(ip(i)).withExtra(ip(i + 50));
    }
    b = PairedAgent.fromJson(b.toJson());
    expect(b.addresses, containsAll([for (var i = 0; i < 12; i++) ip(i)]));
    expect(b.addresses, hasLength(12 + PairedAgent.maxLearnedAddresses));
    // Silinen elle eklenmiş adres yeniden öğrenilirse artık korunmaz.
    b = b.withoutAddress(ip(3));
    expect(b.addresses, isNot(contains(ip(3))));
    expect(b.keptAddresses, isNot(contains(ip(3))));
  });

  test('öğrenilmiş adres elle eklenince ya da adlandırılınca korunur', () {
    var b = a.withExtra(ip(1)).withExtra(ip(2)).withKept(ip(1));
    b = b.withAddressName(ip(2), 'Ev');
    for (var i = 10; i < 20; i++) {
      b = b.withPrimary(ip(i));
    }
    expect(b.addresses, containsAll([ip(1), ip(2)]));
    expect(PairedAgent.fromJson(b.toJson()).addressNames, {ip(2): 'Ev'});
    expect(b.withAddressName(ip(2), null).addressNames, isEmpty);
    expect(b.withoutAddress(ip(2)).addressNames, isEmpty);
    expect(a.withAddressName(ip(9), 'x').addressNames, isEmpty);
  });

  test('2.6 öncesinin kaydındaki bütün adresler korunur', () {
    final j = a.mergeAddresses([for (var i = 0; i < 4; i++) ip(i)]).toJson()
      ..remove('keptAddresses');
    var b = PairedAgent.fromJson(j);
    final before = b.addresses;
    expect(before, hasLength(5));
    for (var i = 10; i < 20; i++) {
      b = PairedAgent.fromJson(b.withPrimary(ip(i)).toJson());
    }
    expect(b.addresses, containsAll(before));
    expect(b.addresses, hasLength(10));
  });

  test('yeniden eşleştirme adres, koruma ve adları taşır', () {
    final old = a.withKept(ip(1), name: 'Tailscale').withExtra(ip(2));
    final b = a.withPrimary(ip(3)).inheritAddresses(old);
    expect(b.addresses.first, ip(3));
    expect(b.addresses, containsAll([ip(1), ip(2)]));
    expect(b.keptAddresses, {ip(1)});
    expect(b.addressNames, {ip(1): 'Tailscale'});
  });

  test('mergeAddresses birincili korur', () {
    final b = a.mergeAddresses([
      (host: '100.64.0.7', port: 47800),
      (host: '192.168.1.5', port: 47800),
    ]);
    expect(b.host, '192.168.1.5');
    expect(b.altAddresses, [(host: '100.64.0.7', port: 47800)]);
  });

  test('bozuk ek adres atlanır', () {
    final j = a.toJson()
      ..['altAddresses'] = [
        {'host': '100.64.0.7', 'port': 47800},
        {'host': 5},
        'x',
      ];
    expect(PairedAgent.fromJson(j).altAddresses, [
      (host: '100.64.0.7', port: 47800),
    ]);
  });

  test(
    'tür, sürüm ve görünen ad: eski kayıtta yok, değişikliklerde korunur',
    () {
      final old = PairedAgent.fromJson(a.toJson());
      expect((old.platform, old.osVersion, old.customName), (null, null, null));
      expect(old.displayName, 'PC');
      final b = a.copyWith(
        platform: 'windows',
        osVersion: 'Windows 11',
        customName: () => 'Salon',
      );
      for (final x in [
        b.withPrimary((host: '100.64.0.7', port: 47800)),
        b.mergeAddresses([(host: '100.64.0.7', port: 47800)]),
        PairedAgent.fromJson(b.toJson()),
      ]) {
        expect(
          (x.platform, x.osVersion, x.displayName),
          ('windows', 'Windows 11', 'Salon'),
        );
      }
      expect(b.copyWith(customName: () => null).displayName, 'PC');
    },
  );

  test(
    'withoutAddress son adresi silmez, birincil silinince sıradaki geçer',
    () {
      const lan = (host: '192.168.1.5', port: 47800);
      const vpn = (host: '100.64.0.7', port: 47800);
      expect(a.withoutAddress(lan).addresses, [lan]);
      expect(a.mergeAddresses([vpn]).withoutAddress(lan).addresses, [vpn]);
    },
  );

  test('Bluetooth adresi saklanır, eski kayıtta yoktur', () {
    const a = PairedAgent(
      deviceId: 'd',
      name: 'PC',
      host: '192.168.1.5',
      port: 47800,
      fingerprint: 'f',
      token: 't',
    );
    expect(PairedAgent.fromJson(a.toJson()).bluetoothAddress, isNull);
    final b = a.copyWith(bluetoothAddress: 'C0:FF:EE:00:00:01');
    expect(
      PairedAgent.fromJson(b.toJson()).copyWith(name: 'x').bluetoothAddress,
      'C0:FF:EE:00:00:01',
    );
  });

  test('Bluetooth yetenekleri', () {
    final c = Capabilities.fromJson({
      'capabilities': {'fs.read': 'transport_unsupported'},
      'session': {'active': true, 'user': null},
      'transport': 'bluetooth',
    });
    expect(c.bluetooth, isTrue);
    expect(c.of('fs.read'), CapabilityState.needsNetwork);
  });
}
