# ADR-0001: Mimari kararları ADR olarak kaydetmek

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-10
- **Karar veren:** Kullanıcı

## Bağlam
Proje birden fazla projeden ve uzun bir faz dizisinden oluşuyor. Kararların neden alındığı zamanla unutulur; gidişat `docs/` klasöründen takip edilecek.

## Karar
Her mimari karar `docs/adr/NNNN-kisa-baslik.md` dosyasında, [şablona](template.md) göre kaydedilir. Kabul edilmiş bir ADR değiştirilmez; karar değişirse yeni ADR yazılır ve eskisi "Yerine geçildi" olarak işaretlenir. Dizin: [README](README.md).

## Sonuçlar
- Olumlu: Kararların gerekçesi kalıcı; yeni fazlarda geriye dönük tartışma azalır.
- Olumsuz: Her kararda küçük bir yazma maliyeti.
