# Faz 5 — PC Ekran Yayını + Kontrol

| | |
|---|---|
| **Branch** | `phase-5-pc-screen` |
| **Durum** | ⏳ Bekliyor |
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
- [ ] Yakalama/kodlama: FFmpeg alt süreci mi native mi; yüksek bütünlüklü pencerelere giriş (UIPI) — bkz. [rapor §8](../reports/2026-12-11-technology-and-architecture-options.md#8-açık-konular-adr-adayları)

## Adımlar
> Ayrıntılı uygulama planı bu faz başlarken buraya yazılır (çevik: önceki fazın gözden geçirmesinden çıkanlara göre). Örnek biçim: [Faz 0](phase-0-skeleton.md).

## İlerleme Notları

## Gözden Geçirme
