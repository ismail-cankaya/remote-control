# Faz 5 — PC Ekran Yayını + Kontrol

| | |
|---|---|
| **Branch** | `phase-5-pc-screen` |
| **Durum** | 🚧 Devam ediyor — ADR'ler kabul edildi; uygulama planı yazılıyor |
| **Projeler** | `windows-agent` (`rc-session`), `mobile-app`, `packages/rc_core`, `packages/rc_ui`, `protocol` |

## Amaç
PC ekranını telefonda canlı görmek ve fare/klavye ile kontrol etmek.

## Kabul Ölçütleri (faz sonu demo)
- [ ] `rc-session`: ekran yakalama → H.264 (donanım, yazılım yedeği) → WebRTC; sinyalleşme servis üzerinden.
- [ ] Monitör seçimi; kalite seçimi; FPS/gecikme göstergesi.
- [ ] DataChannel üzerinden fare (doğrudan + touchpad modları) ve klavye (özel tuş çubuğu dahil).
- [ ] Yayın sırasında PC'de "ekran izleniyor" göstergesi.
- [ ] LAN'da ~30 fps, < 150 ms gecikme hedefi ölçüldü ve not edildi.
- [ ] Giriş eşleme katmanı `rc_ui`'de kontrol eden × kontrol edilen çiftine göre (Faz 8'e hazır).

## Faz Başında Karara Bağlanacaklar
| Konu | Öneri | Durum |
|---|---|---|
| Yakalama/kodlama: FFmpeg alt süreci (`ddagrab` + NVENC/QSV/AMF/MF, LGPL) mi native mi; WebRTC (pion) servis tarafında, kodlanmış akış medya pipe'ıyla; `screen.*` sinyalleşme, giriş DataChannel'ı | [ADR-0027](../adr/0027-pc-screen-capture-and-encoding.md) | ✅ Kabul |
| Yüksek bütünlüklü pencereler (UIPI), UAC ve kilit ekranı: yayın sırasında SYSTEM belirteçli ekran yardımcısı kullanıcı oturumunda; yönetici kontrolü gerektiğinde Windows parolası veya PC'de onayla (yöntem önceden seçilir) | [ADR-0028](../adr/0028-secure-desktop-and-uipi.md) | ✅ Kabul |

## Adımlar
> Ayrıntılı uygulama planı bu faz başlarken buraya yazılır (çevik: önceki fazın gözden geçirmesinden çıkanlara göre). Örnek biçim: [Faz 0](phase-0-skeleton.md).

## İlerleme Notları

## Gözden Geçirme
