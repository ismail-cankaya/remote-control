# Faz 6 — Android Ekran Yayını + Kontrol

| | |
|---|---|
| **Branch** | `phase-6-android-screen` |
| **Durum** | 🚧 Devam ediyor — tasarım önerildi (ADR-0030, ADR-0031), kullanıcı onayı bekleniyor |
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
| Konu | Öneri | Durum |
|---|---|---|
| Telefon uzakta ve kilitli (kullanıcı, 2026-12-18): "açık tut" + otomatik onay; uyandırma, PIN yayında elle; libwebrtc tek kopya (`flutter_webrtc`'nin getirdiği); `screen.consentPending`; giriş çevirisi ajanda; yan çubuk mevcut metotlarla; telefonda ilk iş deneme | [ADR-0030](../adr/0030-android-screen-streaming-and-control.md) | 👀 Önerildi |
| Onay penceresine erişilebilirlikle otomatik "Başlat": telefonda varsayılanı kapalı izin, yalnız ajanın isteğinden sonraki 10 sn | [ADR-0031](../adr/0031-android-auto-consent.md) | 👀 Önerildi |
| `flutter_webrtc` Windows'ta yazılım çözme maliyeti | Demoda ölçülür (ADR-0030 §12) | ⏳ |
| Android gelişmiş mod (Shizuku/ADB) | Faz sonunda değerlendirilir ([rapor §8](../reports/2026-12-11-technology-and-architecture-options.md#8-açık-konular-adr-adayları)) | ⏳ |

## Adımlar
> Ayrıntılı uygulama planı bu faz başlarken buraya yazılır (çevik: önceki fazın gözden geçirmesinden çıkanlara göre). Örnek biçim: [Faz 0](phase-0-skeleton.md).

## İlerleme Notları

## Gözden Geçirme
