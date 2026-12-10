# ADR-0008: Ortak Dart paketleri (rc_core, rc_ui)

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-10
- **Karar veren:** Öneri

## Bağlam
`desktop-app` ve `mobile-app` ayrı projeler (ADR-0002) ama aynı protokol istemcisini ve çoğu ekranı paylaşıyor.

## Karar
- `packages/rc_core`: protokol istemcisi, modeller, eşleştirme/sertifika sabitleme, keşif, dosya aktarımı, WebRTC oturum yönetimi. Arayüz içermez.
- `packages/rc_ui`: paylaşılan ekranlar ve **kontrol eden × kontrol edilen** platform çiftine göre giriş eşlemeleri (dokunmatik→fare, fare→dokunma, fare→fare).
Uygulamalar bunları `path:` bağımlılığıyla kullanır.

## Sonuçlar
- Olumlu: Kod bir kez yazılır; Faz 8 (PC↔PC) yeni bir giriş eşlemesi eklemekten ibaret.
- Olumsuz: Paket sınırlarına dikkat; uygulamaya özel kod pakete sızmamalı.
