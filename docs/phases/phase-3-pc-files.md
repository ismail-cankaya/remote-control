# Faz 3 — PC Dosya Yönetimi

| | |
|---|---|
| **Branch** | `phase-3-pc-files` |
| **Durum** | 🚧 Devam ediyor — ADR önerileri kullanıcı onayı bekliyor |
| **Projeler** | `windows-agent`, `mobile-app`, `packages/rc_core`, `packages/rc_ui`, `protocol` |

## Amaç
Telefondan PC dosyalarında gezinme ve dosya aktarımı.

## Kabul Ölçütleri (faz sonu demo)
- [ ] Sürücü listesi, klasörde gezinme, sıralama.
- [ ] İndirme (HTTPS, Range ile kaldığı yerden devam) ve yükleme; ilerleme listesi.
- [ ] Silme (Geri Dönüşüm Kutusu), yeniden adlandırma, klasör oluşturma; silmede onay.
- [ ] Büyük dosya (≥ 2 GB) aktarımı kesilip devam ettirilebiliyor.

## Faz Başında Karara Bağlanacaklar

| Konu | Öneri | Durum |
|---|---|---|
| `fs.*` metotları, yol biçimi, indirme (Range/`If-Range`), devam ettirilebilir yükleme (`.rcpart` + `HEAD`), çakışma, kimlik doğrulama | [ADR-0022](../adr/0022-file-transfer-protocol.md) | Öneri |
| Erişim kapsamı (SYSTEM, tüm yerel sürücüler; ajanın veri klasörü yasak), Geri Dönüşüm Kutusu (oturumda `rc-session` üzerinden, yoksa kalıcı silme onayı), bağlar, gizli dosyalar | [ADR-0023](../adr/0023-file-system-access-scope.md) | Öneri |
| Faz 2 demo önerisi: kabuk süreçleri (`explorer.exe`, `dwm.exe`) sonlandırılmadan önce ek uyarı | Bu fazda küçük görev olarak (`rc_ui` İşlemler sekmesi) | Öneri |
| Faz 1 (11) ve Faz 2 (10) ertelenen küçük bulgular | Liste depoda yok; kullanıcı paylaşınca dosya ile ilgili olanlar bu faza alınır | Bekliyor |

## Adımlar
> Ayrıntılı uygulama planı bu faz başlarken buraya yazılır (çevik: önceki fazın gözden geçirmesinden çıkanlara göre). Örnek biçim: [Faz 0](phase-0-skeleton.md).

## İlerleme Notları

## Gözden Geçirme
