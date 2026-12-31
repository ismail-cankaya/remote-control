# ADR-0112: İki bilgisayarda ortak süre

- **Durum:** Kabul (7.5.1)
- **Tarih:** 2026-12-31
- **Karar veren:** Kullanıcı (iki bilgisayarda geçen süre tek günlük süreden düşsün); yöntem öneri

## Bağlam
Sayma ve uygulama kararları [digital-balance ADR-0011](https://github.com/ismail-cankaya/digital-balance/blob/feature/1.6.0-shared-time/docs/adr/0011-shared-time.md)'dedir. Burada bilgisayarların birbirini nasıl bulduğu ve güvendiği yazar.

## Karar
1. Süreyi **ajanlar doğrudan** birbirine bildirir. Kumanda yalnız ilk tanıştırmayı yapar, sonra kapalı olabilir.
2. Kumanda rastgele bir anahtar üretir ve iki bilgisayara da verir. İki tarafta da Yönetici Modu gerekir.
3. Her bilgisayar öbürünün sertifikasının parmak izini bilir. Tutmazsa anahtar ve süre gitmez.
4. Anahtar yalnız o kişinin süresini bildirmeye yarar, eşleşme değildir: bilgisayar öbürünü yönetemez.
5. Adres değişirse bilgisayar yerel ağda kimliğiyle aranır.
6. Günlük süreyi kumanda iki bilgisayara da yazar. Birine ulaşılamazsa söylenir.

## Değerlendirilen Alternatifler
- **Kumandanın süreyi taşıması:** telefon kapalıyken iki bilgisayar ayrı sayardı.
- **Bilgisayarları birbiriyle eşlemek:** bir bilgisayara öbürünü yönetme yetkisi de verirdi.
- **Bulut sunucusu:** çocuğun kullanımı evden çıkardı.

## Sonuçlar
- Olumlu: çocuk öbür bilgisayara geçince süresi yenilenmez.
- **Sınır:** aynı ağda değillerse yalnız son bildirilen süre sayılır.
- **Sınır:** günlük süreyi kaldırmak öbür bilgisayara geçmez.
- **Sınır:** iki bilgisayarda da motor 1.6.0 gerekir.
