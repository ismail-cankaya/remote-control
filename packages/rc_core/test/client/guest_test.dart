import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

void main() {
  final until = DateTime.utc(2026, 12, 25, 18);
  PairedAgent a({DateTime? guest}) => PairedAgent(
    deviceId: 'd',
    name: 'PC',
    host: '1.2.3.4',
    port: 47800,
    fingerprint: 'ab' * 32,
    token: 't',
    guestUntil: guest,
  );

  test('misafir süresi kayıtta ve kopyada kalır', () {
    final back = PairedAgent.fromJson(
      a(guest: until).copyWith(platform: 'windows').toJson(),
    );
    expect(back.guestUntil, until);
    expect(back.guest, isTrue);
    expect(a().toJson(), isNot(contains('guestUntil')));
    expect(PairedAgent.fromJson(a().toJson()).guest, isFalse);
  });

  test('okunamayan süre misafiri tam eşleşmiş yapmaz', () {
    for (final v in ['yarın', 5]) {
      final g = parseGuestUntil({'guestUntil': v});
      expect(g, isNotNull);
      expect(g!.isBefore(DateTime.now()), isTrue);
    }
    expect(parseGuestUntil({}), isNull);
  });

  test('eşleştirme parametreleri', () {
    expect(pairingParams(null), isEmpty);
    expect(pairingParams(const Duration(hours: 1)), {'guestMinutes': 60});
  });
}
