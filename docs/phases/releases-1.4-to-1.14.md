# 1.4.1 – 1.14 sürüm planı

Kullanıcının 2026-12-23 isteği: aşağıdaki sürümler sırayla, her biri kendi dalında ve bir öncekinin üstünde yapılır. Çalışma dallarında commit ve push serbesttir; `test` ve `main`'e birleştirme kullanıcının açık onayını bekler.

Bu dosya ilerlemenin tek kaynağıdır: yarıda kalan iş buradan sürdürülür.

## Her sürümde yapılacaklar
ADR (mimari karar varsa) → kod ve test → inceleme → sürüm adı ve kodu → Windows kurulumu + imzalı APK (`installer/dist/`, git'e girmez) → belge → commit ve push.

Yeni izin ve paylaşım özellikleri kapalı gelir. Serbest komut çalıştırma yoktur. Çözülemeyen özellik atlanır ve nedeni yazılır.

## Sürümler

| Sürüm | Konu | Dal | Durum |
|---|---|---|---|
| 1.4.1 | Pano eşitleme, kol sürücüsü, simge yenileme, Windows'ta görsel testler | `feature/auto-clipboard-and-gamepad-setup` | Hazır; `test`'e birleştirme onay bekliyor |
| 1.4.2 | Uygulamalar içinde Uygulamalar / İşlemler geçişi | `feature/processes-in-apps-page` | ✅ |
| 1.4.3 | Dosyayı indirmeden açma | `feature/open-remote-files` | ⏳ |
| 1.5 | Kısayol paneli | `feature/shortcut-panel` | ⏳ |
| 1.6 | PC sesi telefonda | `feature/pc-audio-streaming` | ⏳ |
| 1.7 | Sunum kumandası | `feature/presentation-remote` | ⏳ |
| 1.8 | Fotoğraf yedekleme | `feature/photo-backup` | ⏳ |
| 1.9 | PC uyarıları | `feature/pc-alerts` | ⏳ |
| 1.10 | Bildirime PC'den yanıt | `feature/notification-reply` | ⏳ |
| 1.11 | Paylaş menüsünden dosya gönderme | `feature/share-files-to-pc` | ⏳ |
| 1.12 | Panoda görsel | `feature/clipboard-images` | ⏳ |
| 1.13 | Telefonumu bul | `feature/find-my-phone` | ⏳ |
| 1.14 | Otomasyonlar | `feature/automations` | ⏳ |

## Cihazda denenecekler

### 1.4.1
- [ ] Kurulumu mevcut sürümün üstüne yapınca görev çubuğu ve masaüstü kısayolunda yeni logo görünüyor.
- [ ] Oyun kolu sürücüsü: kurulumdaki seçenek ve Ayarlar'daki **Kur**, UAC onayı, yeniden başlatma.
- [ ] Pano iki yönde kendiliğinden eşitleniyor; Android'de **Bilgisayara gönder** menüde.

### 1.4.2
- [ ] Uygulamalar açılınca uygulamalar görünüyor; **İşlemler** geçişi listeyi açıyor, sonlandırma çalışıyor (telefon ve PC).
