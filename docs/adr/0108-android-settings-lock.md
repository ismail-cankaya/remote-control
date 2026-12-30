# ADR-0108: Telefonda ayar kilidi

- **Durum:** Kabul (7.4.3)
- **Tarih:** 2026-12-31
- **Karar veren:** Kullanıcı (telefonda da kilit, sınırlar açık yazılsın); yöntem öneri

## Bağlam
[Ayar kilidi](0105-settings-lock.md) bilgisayarda ebeveyn parolasına ve Windows hesaplarına dayanıyor. Android'de standart hesap ayrımı yok ve uygulama her zaman kaldırılabilir.

## Karar
1. Telefon aynı `lock.*` metotlarını sunar. Hesap seçilmez, kilit bütün telefon içindir.
2. **Ebeveyn parolası sorulmaz.** Telefonu izin ya da kurtarma kodu açar. Onay da parolasızdır, çünkü kilidi istemeyen zaten uygulamayı kaldırabilir.
3. Kilitliyken uzaktan kontrolü kapatma, paylaşım ayarları, eşleştirme ve eşleşme kaldırma reddedilir. Reddi Kotlin tarafı verir, bildirimdeki **Durdur** da kalkar. Uzaktan kontrol kapalıyken de kilit geçerlidir.
4. Ekran paylaşımını durdurmak her zaman serbesttir. Telefondaki kişi ekranının izlenmesini kesebilmelidir.
5. Kurtarma kodu 5 yanlış denemeden sonra 5 dakika bekletir.
6. Kilitli telefona 24 saat ulaşılamazsa yöneten telefon bir kez bildirim gösterir. Bilgisayarda bu yapılmaz, bilgisayar günlerce kapalı durabilir.

## Değerlendirilen Alternatifler
- **Cihaz yöneticisi (Device Admin):** kaldırmayı zorlaştırırdı ama kullanıcı onu da ayarlardan kapatabilir, Android bu yolu ebeveyn denetimi için önermiyor.
- **Telefona ayrı bir ebeveyn parolası:** izin ve kurtarma kodu varken üçüncü bir sırrı akılda tutturur, kaldırmaya karşı koruma da eklemezdi.

## Sonuçlar
- **Sınır:** uygulamayı kaldırmak, verilerini silmek ve güvenli mod engellenemez. Bu, kilit sayfasında yazar.
- **Sınır:** yöneten telefon 24 saat aynı ağda değilse kilit sağlam olsa da bildirim gelir.
- **Sınır:** bildirimler yalnız Android telefona gider.
