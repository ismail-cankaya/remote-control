# ADR-0009: Kontrol kanalı TLS WebSocket + JSON, dosyalar HTTPS

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-10
- **Karar veren:** Öneri

## Bağlam
Go, Kotlin ve Dart arasında basit, hata ayıklanabilir bir protokol gerekli.

## Karar
- Ajan tek TCP portunda TLS dinler (varsayılan 47800).
- `wss://…/ws`: JSON-RPC benzeri istek/yanıt + olay mesajları; ad alanları `device.*`, `power.*`, `process.*`, `audio.*`, `fs.*`, `screen.*`, `input.*`, `pairing.*`.
- `https://…/files/…`: dosya indirme/yükleme akışı, Range desteği, `Authorization: Bearer`.
- Bağlantı başında `hello` ile protokol sürümü takası; `device.capabilities` ile yetenek bildirimi.
- Sözleşme `protocol/` altındaki şartname + örnek mesajlar (test vektörleri).

## Değerlendirilen Alternatifler
- **gRPC/Protobuf:** Tip güvenliği güçlü, ama üç dilde araç zinciri ve WebRTC sinyalleşmesiyle birlikte daha karmaşık.

## Sonuçlar
- Olumlu: Okunabilir, kolay test edilir.
- Olumsuz: Tipler üç dilde tutarlı tutulmalı (test vektörleri bunu doğrular).
