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

  test('ek adres sayısı sınırlı, tekrar yok', () {
    var b = a;
    for (var i = 0; i < 10; i++) {
      b = b.withPrimary((host: '10.0.0.$i', port: 47800));
    }
    expect(b.altAddresses, hasLength(PairedAgent.maxAltAddresses));
    expect(b.addresses.toSet(), hasLength(b.addresses.length));
    expect(b.host, '10.0.0.9');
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
