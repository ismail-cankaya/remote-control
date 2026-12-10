# ADR-0011: mDNS ile keşif, elle adres ekleme yedeği

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-10
- **Karar veren:** Öneri

## Karar
Ajanlar `_rcontrol._tcp` olarak mDNS/DNS-SD ile duyurulur (TXT: cihaz adı, ID, platform, protokol sürümü). VPN gibi mDNS'in çalışmadığı yerler için IP/host + port ile elle ekleme. Eşleşmiş cihazların son bilinen adresi saklanır.

## Sonuçlar
- Olumlu: Ev ağında sıfır yapılandırma.
- Olumsuz: Bazı yönlendiriciler multicast'i engelleyebilir → elle ekleme her zaman mevcut.
