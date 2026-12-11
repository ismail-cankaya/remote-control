# ADR-0017: Elle kod girişinde kısa doğrulama kodu (SAS) ile eşleştirme

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-11
- **Karar veren:** Kullanıcı (A seçeneği) — ADR-0012'nin elle kod girişi kısmını ayrıntılandırır

## Bağlam
QR ile eşleştirmede QR, ajanın sertifika parmak izini taşıdığı için kanal araya girmeye (MITM) karşı güvenlidir. Kod elle girildiğinde kumanda parmak izini önceden bilmez; yalnız 6 haneli kodun özetiyle yapılan bir doğrulama çevrimdışı kaba kuvvetle kırılabilir ([rapor §7.3](../reports/2026-12-11-technology-and-architecture-options.md)). PAKE (SPAKE2/CPace) için Dart ve Kotlin'de olgun kütüphane yok; kriptografiyi elle yazmak gerekirdi.

## Karar
Elle kod girişinde **kısa doğrulama kodu (SAS) — sayı karşılaştırma** yöntemi kullanılır (Bluetooth Secure Simple Pairing "numeric comparison" ile aynı yapı):

1. Kumanda kodu girer ve `pairing.begin` gönderir; ajan kodu doğrular ve **taahhüt** döner: `C = SHA-256("rcontrol-commit-v1" ‖ Na)` (Na: ajanın 32 bayt rastgele sayısı).
2. Kumanda kendi rastgele sayısını (`Nc`, 32 bayt) gönderir; ajan ancak bundan sonra `Na`'yı açıklar. Kumanda `SHA-256("rcontrol-commit-v1" ‖ Na) == C` doğrular.
3. İki taraf da `SAS = HMAC-SHA256(anahtar = Na ‖ Nc, mesaj = "rcontrol-sas-v1" ‖ parmak_izi(32 bayt) ‖ clientId(UTF-8))` hesaplar; ilk 4 bayt büyük sonlu `uint32` → `mod 1 000 000` → 6 hane (baştaki sıfırlarla). Kumanda TLS'te **gördüğü** parmak izini, ajan **kendi** parmak izini kullanır.
4. Kod **her iki ekranda** gösterilir. Kullanıcı telefonda ve PC'de onaylar; ajan token'ı yalnızca PC tarafı onayından sonra verir.

QR yolunda SAS gerekmez (parmak izi QR'dan sabitlenir). Ancak QR yolu ekrandaki 6 haneli kodu **kullanmaz**: QR, yalnızca QR içinde bulunan 32 baytlık ayrı bir **QR sırrı** taşır (`pairing.claim`). 6 haneli kod yalnızca SAS yolunu (`pairing.begin`) açar. Böylece elle girilen kodu araya girerek ele geçiren biri, "QR yolundan geliyorum" diyerek SAS onayını atlayamaz. Aynı yöntem Faz 4'te (PC → telefon eşleştirmesi) kullanılır.

## Değerlendirilen Alternatifler
- **PAKE (SPAKE2/CPace):** Karşılaştırma gerektirmez, ama Dart/Kotlin uygulamasını elle yazmak gerekir — kişisel projede kriptografi uygulamak riskli.
- **Yalnız kod (HMAC):** 6 hane çevrimdışı kaba kuvvete dayanıksız — reddedildi.

## Sonuçlar
- Olumlu: Yalnız SHA-256/HMAC (üç dilde standart). MITM başarı olasılığı deneme başına 10⁻⁶; taahhüt sırası, saldırganın değerleri sonradan seçmesini engeller.
- Olumsuz: Kullanıcı iki ekrandaki kodu karşılaştırmalı; elle yol iki onay gerektirir.
- Doğrulama: `protocol/vectors/sas/` ortak vektörleri Go ve Dart'ta aynı kodu üretmeli.
