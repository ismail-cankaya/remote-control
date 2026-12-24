# ADR-0092: Bluetooth klavye arka planda bağlı kalabilir

- **Durum:** Kabul
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (özellik, "önce araştır"); ayrıntılar öneri

## Bağlam
[ADR-0041](0041-bluetooth-input-device.md) "ön plan servisi bunu aşmaz" diyordu. Android'in kaynağı yeniden okundu ve bunun yanlış olduğu görüldü:

- Kayıt, uygulamanın önemi `IMPORTANCE_VISIBLE`'dan (200) kötüleşince silinir; `registerApp` de aynı eşiği kullanır. Sınır Android 10, 15 ve 16 kaynağında aynıdır (`HidDeviceService.java`, `FOREGROUND_IMPORTANCE_CUTOFF`).
- Ön plan servisi çalışan uygulamanın önemi `IMPORTANCE_FOREGROUND_SERVICE`'tir (125). Eşikten iyidir, yani kayıt silinmez (`ActivityManager.java`, `procStateToImportance`).
- Belgedeki "ön planda değilse silinir" sözü bu ayrıntıyı anlatmaz. Kaynaklar LineageOS'un GitHub'daki kopyasından okundu (`lineage-17.1`, `22.1`, `23.0`, `23.2`). Üreticinin değiştirmiş olabileceği Bluetooth hizmeti okunamaz.

## Karar
1. **Arka planda bağlı kal** seçeneği eklenir; kapalı gelir. Yalnız bağlıyken işler: `connectedDevice` türünde ön plan servisi, uygulama öndeyken başlar, bağlantı bitince durur.
2. Uygulama arkaya geçince basılı tuşlar yine bırakılır; bağlantı ve kayıt sürer.
3. **Bildirim:** bağlı bilgisayarın adı, **Önceki sayfa** ve **Sonraki sayfa** (Page Up, Page Down), **Bağlantıyı kes**. Başka tuş arkadan gönderilemez.
4. Arkadayken bağlantı koparsa kayıt silinir ve servis biter; uygulamaya dönünce yeniden bağlanılır. Kullanıcı kestiyse bağlanılmaz.
5. Servis başlayamazsa eski davranış geçerlidir (bırakır ve kaydı siler).
6. Uygulama son kullanılanlardan silinince bağlantı biter.

## Değerlendirilen Alternatifler
- **Görünmez katman penceresi:** uygulamayı görünür saydırır; ek izin ister ve kısıtı dolanır.
- **Her zaman bağlı kalmak:** bağlantı sürerken telefonun kendi Bluetooth klavyesi ve kolu çalışmaz; bu yüzden seçime bırakıldı.

## Sonuçlar
- ADR-0041'in "yalnız uygulama görünürken çalışır" sınırı seçenek açıkken geçersizdir.
- **Gerçek telefonda denenmedi.** Samsung davranışı değiştirmişse bağlantı arkada kopar; o zaman 4. madde işler.
- Etkilenen projeler: `mobile-app`, `agent-core`, `rc_ui`.
