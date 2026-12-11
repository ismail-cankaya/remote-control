import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

final fp = 'ab' * 32;
final secret = 'A' * 43;

String uri({
  String scheme = 'rcontrol',
  String v = '1',
  String port = '47800',
  String? fpv,
  String? s,
  String name = '%C3%87al%C4%B1%C5%9Fma%20Masas%C4%B1',
}) =>
    '$scheme://pair?v=$v&host=192.168.1.20&port=$port&id=dev-1&fp=${fpv ?? fp}${s ?? '&s=$secret'}&name=$name';

void main() {
  test('geçerli URI', () {
    final u = PairingUri.parse(uri());
    expect(u.host, '192.168.1.20');
    expect(u.port, 47800);
    expect(u.deviceId, 'dev-1');
    expect(u.fingerprint, fp);
    expect(u.secret, secret);
    expect(u.name, 'Çalışma Masası');
  });

  for (final (name, raw) in [
    ('yanlış şema', uri(scheme: 'http')),
    ('sürüm 2', uri(v: '2')),
    ('kısa fp', uri(fpv: 'ab' * 10)),
    ('büyük harfli fp', uri(fpv: 'AB' * 32)),
    ('eksik s', uri(s: '')),
    ('port aralık dışı', uri(port: '70000')),
    ('port sayı değil', uri(port: 'x')),
    ('boş metin', ''),
  ]) {
    test('reddedilir: $name', () {
      expect(() => PairingUri.parse(raw), throwsFormatException);
    });
  }
}
