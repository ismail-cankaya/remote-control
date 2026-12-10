# ADR-0010: Ekran için WebRTC, giriş için DataChannel

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-10
- **Karar veren:** Öneri

## Bağlam
Canlı ekran düşük gecikmeli (LAN'da < 150 ms) ve akıcı (~30 fps) olmalı.

## Karar
Video H.264 olarak WebRTC medya akışında gönderilir; sinyalleşme kontrol kanalı üzerinden (`screen.*`). Fare/dokunma/klavye olayları WebRTC DataChannel'dan, normalize (0–1) koordinatlarla gider. Alıcı: `flutter_webrtc`.

## Sonuçlar
- Olumlu: Uyarlamalı bit hızı, donanım çözme, düşük gecikme hazır.
- Olumsuz: Üç platformda WebRTC entegrasyonu; ajan tarafında donanım kodlayıcı çeşitliliği.
