# ADR-0004: Yalnızca LAN + VPN; aracı sunucu yok

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-10
- **Karar veren:** Kullanıcı

## Bağlam
Kullanım çoğunlukla ev ağında. Dışarıdan erişim kullanıcının kuracağı Tailscale/OpenVPN ile.

## Karar
Cihazlar birbirine doğrudan IP ile bağlanır. Relay sunucusu, STUN/TURN, UPnP/port yönlendirme yok. WebRTC yalnızca host ICE adayları kullanır. Wake-on-LAN kapsam dışı.

## Sonuçlar
- Olumlu: Üçüncü taraf sunucuya bağımlılık yok; çok daha basit ağ katmanı.
- Olumsuz: VPN'siz dış erişim yok (bilinçli). VPN üzerinden mDNS çalışmaz → elle adres ekleme gerekli (ADR-0011).
