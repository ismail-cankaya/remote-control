# Faz 4 — Android Ajanı (Panel + Dosya)

| | |
|---|---|
| **Branch** | `phase-4-android-agent` |
| **Durum** | ⏳ Bekliyor |
| **Projeler** | `mobile-app` (Kotlin ajan), `desktop-app`, `packages/rc_core`, `packages/rc_ui`, `protocol` |

## Amaç
Telefonun kontrol edilen taraf olması: PC'deki masaüstü uygulamasından telefona bağlanma, bilgi, sistem eylemleri ve dosyalar.

## Kabul Ölçütleri (faz sonu demo)
- [ ] Kotlin foreground service; açılışta başlıyor; pil optimizasyonu muafiyeti isteniyor.
- [ ] mDNS (`NsdManager`) duyurusu, TLS sunucu, eşleştirme (telefonda kod gösterilir, PC'de girilir).
- [ ] Cihaz bilgisi (pil, depolama, ağ, model).
- [ ] Erişilebilirlik ile: kilitle, güç menüsü, geri, ana ekran, son uygulamalar, bildirimler, hızlı ayarlar.
- [ ] Ses seviyesi, sessiz/titreşim.
- [ ] Dosyalar (tüm dosyalara erişim): gezinme, indir, yükle, sil, yeniden adlandır, klasör oluştur.
- [ ] İzin durum ekranı (her izin için "ver" butonu).
- [ ] Ekran kapalıyken bağlantı gecikmesiz kabul ediliyor; boşta 8 saatte belirgin ek pil tüketimi yok.

## Adımlar
> Ayrıntılı uygulama planı bu faz başlarken buraya yazılır (çevik: önceki fazın gözden geçirmesinden çıkanlara göre). Örnek biçim: [Faz 0](phase-0-skeleton.md).

## İlerleme Notları

## Gözden Geçirme
