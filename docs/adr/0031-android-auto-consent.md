# ADR-0031: Android ekran kaydı onayının otomatik verilmesi

- **Durum:** Önerildi
- **Tarih:** 2026-12-18
- **Karar veren:** Kullanıcı (yol seçimi, 2026-12-18); uygulama ayrıntıları Öneri

## Bağlam
- Telefon genelde uzakta ve kilitli ([ADR-0030](0030-android-screen-streaming-and-control.md)). "Açık tut" modu bir kez onayla yetiyor ama yeniden başlatma ya da sistemin projeksiyonu durdurması sonrası telefonda yeniden onay gerekir.
- Android'in onay penceresi bir güvenlik önlemidir: telefonun sahibinin haberi olmadan ekranın kaydedilmesini engeller. Bunu atlatmak, izleme görünürlüğü ilkesini (tasarım §5) zayıflatır; bu yüzden ADR-0029'daki gibi telefonda önceden verilen izinle açılır.

## Karar
1. **Telefonda izin:** "Bu cihaz" ekranında **"Ekran kaydı onayını otomatik ver"** ayarı, **varsayılan kapalı**. Yalnız telefondan (platform kanalı) değişir; kumanda değiştiremez. Erişilebilirlik hizmeti kapalıysa ayar etkisizdir ve ekranda bu yazılır.
2. **Dar pencere:** Erişilebilirlik hizmeti onay düğmesine **yalnız ajanın kendi başlattığı onay isteğinden sonraki 10 sn içinde** ve yalnız sistem arayüzü paketinin ekran kaydı onay penceresinde basar. Android 14+ isteği "tüm ekran" ile açılır (`MediaProjectionConfig.createConfigForDefaultDisplay`), uygulama seçimi çıkmaz. Düğme önce kimliğiyle (`android:id/button1`), bulunamazsa bilinen metinlerle ("Şimdi başlat", "Başlat", "Start now") aranır.
3. **Görünürlük korunur:** Durum çubuğundaki sistem kayıt simgesi ve ajanın "Ekran paylaşılıyor — <kumanda>" bildirimi açık kalır; bildirimden durdurulabilir.
4. **Günlük:** Her otomatik onay ajan günlüğüne yazılır (kumanda adı, saat).
5. **Başarısızlık:** Düğme bulunamazsa ya da pencere açılmazsa (örn. kilit ekranının üstünde gösterilmiyorsa) normal akış sürer: kumanda "Telefonda onay bekleniyor" görür, 60 sn'de `consent_timeout`.

## Değerlendirilen Alternatifler
- **İzin anahtarı olmadan her zaman otomatik:** eşleşmiş her kumanda telefonun sahibinden habersiz yakalama başlatabilir; reddedildi.
- **Her pencerede "Başlat"a basmak (dar pencere olmadan):** başka uygulamaların kayıt isteklerini de onaylar; reddedildi.
- **ADB/Shizuku ile onay penceresini kaldırmak:** ADR-0030'da Faz 6 sonrasına bırakıldı.

## Sonuçlar
- Olumlu: "Açık tut" koptuğunda da telefona gitmeden yayın açılabilir (pencere kilit üstünde açılıyorsa).
- Olumsuz / maliyet: Platform güvenlik onayı atlatılır; Android sürümü ya da üretici arayüzü değişince kırılabilir (metin/kimlik listesi güncellenir). Google Play politikasına uymaz; uygulama Play'de yayınlanmıyor ([ADR-0015](0015-no-paid-code-signing.md)). Erişilebilirlik hizmeti sistem arayüzü pencerelerini okur.
- Etkilenen projeler: `mobile-app` (erişilebilirlik hizmeti, ayar, platform kanalı), `packages/rc_ui` ("Bu cihaz" ayarı).
