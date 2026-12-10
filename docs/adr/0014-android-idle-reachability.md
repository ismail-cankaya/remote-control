# ADR-0014: Android ajanı uykudayken de erişilebilir

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-10
- **Karar veren:** Öneri

## Karar
Foreground service bir Wi-Fi kilidi (düşük gecikme) ve mDNS için multicast kilidi tutar. CPU wake lock yalnızca aktif bağlantı/aktarım/yayın sırasında alınır. Açılışta başlar, pil optimizasyonu muafiyeti istenir.

## Sonuçlar
- Olumlu: Ekran kapalıyken bağlantılar gecikmesiz kabul edilir.
- Olumsuz: Küçük pil maliyeti; Faz 4'te ölçülür (8 saat boşta belirgin ek tüketim olmamalı). Üreticiye özel arka plan kısıtları için kullanıcı yönlendirmesi gerekebilir.
