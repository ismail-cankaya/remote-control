# 3.0 – 5.4 sürümleri

İsmail 2026-12-24'te onayladı: soru sormadan geliştirilir; `test` ve `main` dallarına birleştirme ve cihaza kurulum yapılmaz.

## Kalınan yer

- **Sürüm:** 3.0.0 · **Dal:** `feature/3.0-admin-elevation`
- **Biten:** plan, ADR-0063, ADR-0064, `internal/db`, `internal/audit`, `internal/authz`, iki kanalın tek kapısı, uygulama
- **Sıradaki:** adım 8: sürüm numarası, tam test, kod incelemesi, `release/3`

## Çalışma kuralları

- Büyük sürüm dalları: `release/3` (`release/2.6.0`'dan), `release/4` ve `release/5` (3.0 girdikten sonra `release/3`'ten). Her sürüm kendi `feature/<sürüm>-<ad>` dalında; testler geçince `--no-ff` ile release dalına.
- Bir büyük sürüm bitmeden önce bir önceki release dalının son hâlini alır ve bütün testler yeniden çalışır. Sonunda `release/5` her şeyi içerir.
- Sık commit ve push. Bu bölümdeki "Kalınan yer" her adımda güncellenir.
- Testler düşük paralellikte; bellek azsa sırayla.
- **Güvenlik duvarı:** çıkan pencereye tıklanmaz, yanıtı beklenmez; ayar, kural ve profil değişmez. Yeni testler `127.0.0.1` üzerinde dinler. Ürünün dinleme davranışı pencere çıkmasın diye değişmez.
- Yalnız cihazda ya da elle yapılabilen deneme atlanır ve sürümün "Elle denenecekler" listesine yazılır.
- Açık duran Gradle süreci kapatılmaz; 2.1 – 2.4 klasörleri taşınmaz.
- Güvenlik kuralı ya da kabul adımı gevşetilerek sorun çözülmez.

## Sürümler

| Sürüm | Ne bitirir | Dal | Derleme | ADR | Durum |
|---|---|---|---|---|---|
| 3.0 | Yönetici Modu, veritabanı, günlük kaydı | `feature/3.0-admin-elevation` | 66 | 0063, 0064 | 🚧 |
| 3.1 | Denetim günlüğü sayfası | `feature/3.1-audit-log-viewer` | 67 | 0063 | ⬜ |
| 3.2 | Uzaktan cihaz ayarları, sıkı mod | `feature/3.2-remote-device-settings` | 68 | 0065 | ⬜ |
| 3.3 | Ekran kutusunda son kare | `feature/3.3-screen-last-frame` | 69 | – | ⬜ |
| 3.4 | Canlı ekranın yanında uygulamalar | `feature/3.4-live-view-apps-panel` | 70 | – | ⬜ |
| 3.5 | Mesajlaşma | `feature/3.5-messaging` | 71 | 0066 | ⬜ |
| 3.6 | Mesaj bildirimleri | `feature/3.6-message-notifications` | 72 | 0066 | ⬜ |
| 4.0 | Sesli görüşme | `feature/4.0-voice-calls` | 75 | 0067 | ⬜ |
| 4.1 | Görüntülü görüşme | `feature/4.1-video-calls` | 76 | 0067 | ⬜ |
| 4.2 | Ekran paylaşımı sırasında görüşme | `feature/4.2-calls-during-screen-sharing` | 77 | 0067 | ⬜ |
| 5.0 | Kullanım sayacı, günlük sınır | `feature/5.0-daily-usage-limit` | 80 | 0068 | ⬜ |
| 5.1 | Uygulamaya özel sınır | `feature/5.1-app-usage-limits` | 81 | 0068 | ⬜ |
| 5.2 | Karartma ve uyku | `feature/5.2-dim-and-sleep-actions` | 82 | 0069 | ⬜ |
| 5.3 | Ek süre | `feature/5.3-extra-time-requests` | 83 | 0068 | ⬜ |
| 5.4 | Zaman dilimleri, istisnalar | `feature/5.4-time-windows-and-exceptions` | 84 | 0068 | ⬜ |

## 3.0.0 — Yönetici Modu

- [x] **1.** Plan ve karar kayıtları
- [x] **2.** `internal/db`: SQLite, modül başına şema numarası; boyut ölçümü
- [x] **3.** `internal/audit` yazma tarafı: kayıt ve özet zinciri
- [x] **4.** `internal/authz`: yetki listesi, Yönetici Modu oturumu, boşta kalma, kalıcı kilit
- [x] **5.** Kontrol ve yönetim kanalları tek kapıdan geçer; `elevation.*`
- [x] **6.** Ekran yayını Yönetici Modu'na bağlanır
- [x] **7.** `rc_core` ve arayüz: anahtar, kalan süre, parola penceresi, süre ayarı
- [ ] **8.** Protokol, kılavuz, sürüm, tam test, kod incelemesi, `release/3`

### Elle denenecekler
- [ ] Doğru ve yanlış parola; 5 yanlıştan sonra kilit; kilitliyken hizmeti yeniden başlatma
- [ ] Süre, uygulama açıkken, arka plandayken ve bilgisayar uykudan dönünce doluyor
- [ ] Yönetici Modu açıkken saati ileri ve geri alma
- [ ] 2.x telefon ile 3.0 bilgisayar, 3.0 telefon ile 2.x bilgisayar
- [ ] Yalnız PIN kullanan ya da parolasız Windows hesabı
