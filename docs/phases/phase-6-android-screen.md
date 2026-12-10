# Faz 6 — Android Ekran Yayını + Kontrol

| | |
|---|---|
| **Branch** | `phase-6-android-screen` |
| **Durum** | ⏳ Bekliyor |
| **Projeler** | `mobile-app`, `desktop-app`, `packages/rc_core`, `packages/rc_ui`, `protocol` |

## Amaç
Telefon ekranını PC'de canlı görmek ve fare/klavye ile kontrol etmek.

## Kabul Ölçütleri (faz sonu demo)
- [ ] MediaProjection → MediaCodec H.264 → WebRTC; ekran döndürmede çözünürlük güncelleniyor.
- [ ] "Telefonda onay bekleniyor" durumu kumandada gösteriliyor.
- [ ] "Ekran paylaşımını açık tut" ayarı (varsayılan kapalı) iki moda göre doğru çalışıyor.
- [ ] Erişilebilirlik `dispatchGesture` ile dokunma, uzun basma, kaydırma, sürükleme; odaktaki alana metin yazma.
- [ ] Yan çubuk: geri / ana ekran / son uygulamalar / bildirimler / kilitle.

## Faz Başında Karara Bağlanacaklar
- [ ] flutter_webrtc Windows'ta yazılım çözme maliyetini ölç; Android gelişmiş mod (Shizuku/ADB) faz sonunda değerlendirilir — bkz. [rapor §8](../reports/2026-12-11-technology-and-architecture-options.md#8-açık-konular-adr-adayları)

## Adımlar
> Ayrıntılı uygulama planı bu faz başlarken buraya yazılır (çevik: önceki fazın gözden geçirmesinden çıkanlara göre). Örnek biçim: [Faz 0](phase-0-skeleton.md).

## İlerleme Notları

## Gözden Geçirme
