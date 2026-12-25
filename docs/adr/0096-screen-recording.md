# ADR-0096: Ekran kaydı

- **Durum:** Kabul
- **Tarih:** 2026-12-25
- **Karar veren:** Kullanıcı (özellik; izlenen tarafa gizlenmesin); ayrıntılar öneri

## Bağlam
İzlenen ekranın videoya kaydedilmesi isteniyor. Kaydı alan, izleyen cihazdır; ama izlenen tarafta oturan kişi kaydedildiğini bilmelidir. `flutter_webrtc` Windows'ta kaydedici sunmuyor; Android'dekinin de karşı tarafa haber verme yolu yok.

## Karar
1. **Kaydı izlenen cihaz besler, dosyayı izleyen yazar.** `screen.record {active: true}` gelince ajan, yayında zaten ürettiği H.264 karelerini ayrı bir `record` DataChannel'ından da yollar. Ekran ikinci kez kodlanmaz; kanal güvenilir ve sıralı olduğundan kayıtta Wi-Fi'dan gelen bozulma olmaz. İzlenen cihazda dosya oluşmaz.
2. **Önce yazı, sonra kayıt.** Bilgisayarda gösterge "Ekranınız KAYDEDİLİYOR — ad" olur, telefonda bildirim aynı şeyi yazar ve başlarken ekranda da söylenir. Yazı gösterilemezse (bilgisayarda oturum yardımcısı yok, telefonda bildirimler kapalı) kayıt reddedilir: `no_indicator`.
3. **Kayıt göstergesi gizlenemez.** "Yönetici olarak bağlan" ile göstergesiz izlenirken de (ADR-0029) kayıt başlayınca gösterge gelir, kayıt bitince eski hâline döner. Kayıt denetim günlüğüne yazılır.
4. **MP4, kendi yazıcımızla** (`rc_ui`, `Mp4Writer`): tek H.264 izi, kareler geldikçe diske, dizin sonda. Yeni bağımlılık yok, dosya her oynatıcıda açılır. Boyut ya da kodlayıcı değişince (monitör, kalite, telefonun dönmesi) yeni dosyaya geçilir.
5. **Bitiş:** **Durdur**, yayının herhangi bir nedenle bitmesi ya da kopması kaydı kapatır ve dosyayı indirme yerine taşır: bilgisayarda İndirilenler (ya da seçilen klasör), telefonda `Download/RemoteControl`.
6. **Yavaş izleyen:** bekleyen veri birikirse kareler atlanır, sonraki anahtar kareden sürülür; canlı görüntü etkilenmez.
7. **Android'de ekranın kendi WebRTC fabrikası olur:** kodlayıcı sarmalanır (`EncoderTap`) ve aynı anda süren kamera yayınının kareleri kayda karışmaz. Donanım H.264 kodlayıcısı olmayan telefonda kayıt yoktur (`unsupported`).

## Değerlendirilen Alternatifler
- **İzleyende kaydetmek, karşıya yalnız haber vermek:** Windows'ta eklenti desteği yok; çözülmüş görüntüyü yeniden kodlamak gerekir.
- **İzlenen cihazda dosya yazıp sonra indirmek:** başkasının diskini doldurur, bağlantı koparsa dosya orada kalır.
- **Parçalı MP4 (fMP4):** uygulama çökse de açılır, ama bazı oynatıcılarda süre ve sarma bozuk olur.

## Sonuçlar
- Olumlu: iki platformda aynı yol, aynı kalite; izlenen kişi her zaman bilir.
- Olumsuz: kayıtta **ses yoktur**. Kayıt sürerken ağda görüntü iki kez gider. Uygulama kayıt sırasında çökerse o kayıt açılamaz.
- **Sınır:** yazı, bu uygulamayla alınan kayıtlar içindir; izleyen kendi ekranını başka bir programla kaydederse bilinemez.
- Etkilenen projeler: `windows-agent`, `mobile-app`, `rc_ui`, `rc_core`, `protocol`.
