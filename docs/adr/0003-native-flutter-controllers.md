# ADR-0003: Kumanda arayüzü Flutter ile native uygulama

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-10
- **Karar veren:** Kullanıcı

## Bağlam
Kontrol eden tarafın arayüzü hem Windows'ta hem Android'de gerekli. Kullanıcı web arayüzü istemiyor.

## Karar
Kumanda arayüzü Flutter ile yazılır: `desktop-app` (Windows) ve `mobile-app` (Android). Ajanlar (kontrol edilen taraf) native kalır.

## Değerlendirilen Alternatifler
- **Ajanların sunduğu web arayüzü:** En az kod, ama kullanıcı istemedi.
- **Python PC ajanı:** Akıcı ekran yayını ve tek dosya dağıtım zor.
- **RustDesk çatallama:** Çok büyük kod tabanı; "kendi sistemim" hedefiyle çelişir.

## Sonuçlar
- Olumlu: Native uygulama hissi; arayüz kodu ortak paketlerle paylaşılır.
- Olumsuz: Ekran yakalama, giriş enjeksiyonu gibi zor kısımlar yine native kodda; Flutter + Go + Kotlin üç dil.
