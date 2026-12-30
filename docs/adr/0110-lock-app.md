# ADR-0110: Uygulamanın tamamını kilitleme

- **Durum:** Kabul (7.4.5)
- **Tarih:** 2026-12-31
- **Karar veren:** Kullanıcı (yalnız kilit ekranı kalsın, yönetim sürsün); yöntem öneri

## Bağlam
[İşlev kilidi](0109-lock-functions.md) altı işlevi kapatıyor. Ebeveyn bazen kilitli cihazda uygulamanın hiç açılmamasını istiyor.

## Karar
1. Uygulamanın tamamı, işlev listesindeki yedinci seçenektir (`app`). Onay, izin, parola ve kod kuralları aynıdır.
2. Kilit ekranı uygulamanın kökünde, bütün sayfaların ve pencerelerin üstünde durur. Sayfalar altta yaşar ve kilit açılınca kaldığı yerden sürer.
3. Süren ekran yayını kapanır. **Kabul edilen görüşme kilit ekranında görünür**, yoksa kullanan kişi mikrofonu kapatamazdı.
4. Telefonda ana ekran kısayolları, **Bilgisayarı ver** ve paylaşma menüsü de kapanır.
5. Servis çalışmaya devam eder. Yöneten cihaz bağlanır, ekranı görür, ayarları değiştirir. Dijital denge ve Güvenlik ağı da işler.

## Değerlendirilen Alternatifler
- **Uygulamayı hiç açtırmamak:** izin isteyecek ve kodu yazacak yer kalmazdı.

## Sonuçlar
- **Sınır:** bilgisayarda saat yanındaki **Ek süre iste** çalışır ama kalan süre sayfası kilit ekranının altında kalır.
- **Sınır:** eşleşmiş telefondan gelen bildirimler bilgisayarda çıkmaya devam eder.
- **Sınır:** telefonda uygulamayı kaldırmak engellenemez ([ADR-0108](0108-android-settings-lock.md)).
