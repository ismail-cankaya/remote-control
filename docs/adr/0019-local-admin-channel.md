# ADR-0019: Masaüstü uygulaması ↔ yerel servis yönetim kanalı

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-11
- **Karar veren:** Öneri (kullanıcı itiraz etmedi)

## Bağlam
`desktop-app` ("Bu cihaz" ekranı) yerel `rc-service`'ten eşleştirme kodu almalı, SAS onayı vermeli, eşleşmiş cihazları listeleyip iptal etmeli. Servis SYSTEM, uygulama kullanıcı olarak çalışır. Dart'ın Windows named pipe desteği zayıf.

## Karar
- Servis ayrı bir **yönetim dinleyicisi** açar: yalnız `127.0.0.1`, varsayılan port `47801`, düz WebSocket (`ws://127.0.0.1:47801/admin`), aynı mesaj zarfı, `admin.*` metotları.
- Kimlik: `Authorization: Bearer <admin token>`. Token `%ProgramData%\RemoteControl\admin.token` dosyasında; DACL: SYSTEM + Administrators tam, **INTERACTIVE** (yerel oturum açmış kullanıcılar) okuma.
- Ağdan erişilemez (loopback'e bağlı); dış dinleyiciyle (47800) kod paylaşır ama yönetim metotları dış dinleyicide yoktur.

## Değerlendirilen Alternatifler
- **Named pipe:** Windows'un doğal yolu, ama Dart'ta güvenilir istemci yok.
- **Yalnız Administrators okuma:** Masaüstü uygulamasının yönetici olarak çalışmasını gerektirir — kullanışsız.

## Sonuçlar
- Olumsuz: Bilgisayarda yerel oturum açabilen her kullanıcı cihaz eşleştirebilir (kişisel PC için kabul).
