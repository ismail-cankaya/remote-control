# Faz 1 — Bağlantı + Güvenlik (PC Servisi)

| | |
|---|---|
| **Branch** | `phase-1-connection` |
| **Durum** | ⏳ Bekliyor |
| **Projeler** | `windows-agent`, `mobile-app`, `packages/rc_core`, `packages/rc_ui`, `protocol` |

## Amaç
Telefonun PC'yi güvenli şekilde bulup eşleşmesi ve bağlanması.

## Kabul Ölçütleri (faz sonu demo)
- [ ] `rc-service` TLS WebSocket dinliyor, kendinden imzalı sertifika ve cihaz ID'si üretip saklıyor.
- [ ] PC, mDNS ile `_rcontrol._tcp` olarak duyuruluyor; mobil uygulama listede görüyor.
- [ ] Eşleştirme: 6 haneli kod / QR; token üretimi; sertifika sabitleme; hatalı deneme sınırı.
- [ ] Eşleşmemiş bağlantı yalnızca `hello` ve `pairing.*` kullanabiliyor.
- [ ] Mobil uygulama eşleşmiş PC'nin `device.info` bilgisini gösteriyor; IP ile elle ekleme çalışıyor.
- [ ] Masaüstü uygulamasında "Bu cihaz" ekranı eşleştirme kodu/QR gösteriyor, eşleşmiş cihazı iptal edebiliyor.

## Faz Başında Karara Bağlanacaklar
- [ ] **JSON iç içe derinlik sınırı** (Faz 0 gözden geçirmesi, Önemli #3): Go `encoding/json` 10000 derinlikten sonra reddediyor, Dart sınırsız kabul edip 4000+ derinlikte `StackOverflowError` veriyor. `protocol/README.md`'ye azami derinlik (öneri 64) + WebSocket çerçeve boyutu sınırı yaz, iki çözücüde uygula, vektör ekle.
- [ ] **Veri klasörü izinleri** (Faz 0 gözden geçirmesi, Önemli #4): `%ProgramData%\RemoteControl` servis tarafından açık DACL ile (SYSTEM + Administrators tam) oluşturulmalı; klasör önceden varsa sahiplik denetlenmeli; log dosyası reparse point izlenmeden açılmalı. Sertifika/token bu klasöre konmadan önce zorunlu.
- [ ] Elle kod girişinde eşleştirme güvenliği (PAKE / kısa doğrulama kodu); Flutter durum yönetimi (Riverpod önerisi) — bkz. [rapor §8](../reports/2026-12-11-technology-and-architecture-options.md#8-açık-konular-adr-adayları)

## Adımlar
> Ayrıntılı uygulama planı bu faz başlarken buraya yazılır (çevik: önceki fazın gözden geçirmesinden çıkanlara göre). Örnek biçim: [Faz 0](phase-0-skeleton.md).

## İlerleme Notları

## Gözden Geçirme
