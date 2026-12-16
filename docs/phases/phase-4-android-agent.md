# Faz 4 — Android Ajanı (Panel + Dosya)

| | |
|---|---|
| **Branch** | `phase-4-android-agent` |
| **Durum** | 🚧 Devam ediyor — ADR önerileri kullanıcı onayı bekliyor; ayrıntılı plan onaydan sonra |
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

## Faz Başında Karara Bağlanacaklar

| Konu | Öneri | Durum |
|---|---|---|
| Ajan yapısı: saf Kotlin/JVM `agent-core` modülü + Android kabuğu; JVM test ajanıyla `rc_core` birlikte çalışma testleri; Ktor/Netty TLS sunucusu (ilk görev sivri uç denemesi); Keystore anahtarı; FGS türü `connectedDevice`; açılışta başlatma; Flutter ↔ ajan platform kanalı (`admin.*` ile aynı adlar), "Bu cihaz" ekranı `rc_ui`'ye taşınır | [ADR-0024](../adr/0024-android-agent-structure.md) | Önerildi |
| Kontrol eylemleri: `no_permission` yetenek durumu, `android.globalAction`, `power.lock` Android'de, `audio.streams` / `audio.ringerMode`, Android `system.info` (`cpu.percent: null`, `model`), kumandada Kontroller bölümü, telefonda izin ekranı | [ADR-0025](../adr/0025-android-control-actions.md) | Önerildi |
| Dosya kapsamı: "Tüm dosyalara erişim", kökler (dahili, SD, İndirilenler/Belgeler/DCIM), uygulamanın kendi klasörleri yasak, **Geri Dönüşüm yok → yalnız iki adımlı onaylı kalıcı silme** (alternatif: uygulamaya ait 30 günlük çöp klasörü), medya taraması | [ADR-0026](../adr/0026-android-file-access-scope.md) | Önerildi — silme davranışı kullanıcı kararı |
| Faz 3 ertelenen küçük bulgular: yüklemede boşta kalma süresi (PC → telefon yüklemelerinde de geçerli), kaldırılan indirmenin sahipsiz yarım dosyası | Bu fazda küçük görevler olarak | Öneri |

## Adımlar
> Ayrıntılı uygulama planı bu faz başlarken buraya yazılır (çevik: önceki fazın gözden geçirmesinden çıkanlara göre). Örnek biçim: [Faz 0](phase-0-skeleton.md).

## İlerleme Notları

## Gözden Geçirme
