# ADR-0069: Süre dolunca karartma ve uyku

- **Durum:** Kabul (5.2.0)
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (plan); ayrıntılar öneridir

## Bağlam
[ADR-0068](0068-digital-balance.md) süre dolunca uyarır ya da kilitler. Ekranı karartmak ve bilgisayarı uyutmak da istendi. Kullanıcı yetkisiyle açılan bir pencereyi, sınırlanan kişi Görev Yöneticisi'nden kapatabilir.

## Karar
### Karartma
1. Pencereyi `rc-session --shade` açar. Servis onu ekran yardımcısı gibi ([ADR-0028](0028-secure-desktop-and-uipi.md)) kullanıcının oturumunda **SYSTEM yetkisiyle** başlatır. Standart kullanıcı süreci sonlandıramaz, penceresine ileti gönderemez; `process.kill` de ajanın programlarını reddeder.
2. Süreç yalnız gerektiğinde açılır, işi bitince bir dakika sonra kapanır. Borusuna yalnız SYSTEM bağlanır ve yalnız üç isteği vardır: karart, aç, öndeki uygulamayı söyle.
3. Tek pencere bütün monitörleri kaplar. Yeri ve üstte oluşu saniyede dört kez denetlenir; monitör takılıp çıkarılınca kendini uydurur. Tam ekran oyun pencerenin üstünde kalacaksa önce küçültülür.
4. Üzerinde neyin süresinin dolduğu, sınır ve yeni sürenin gece yarısı başlayacağı yazar.
5. **Bilgisayar her zaman kapatılabilir.** (7.10.0: istenirse şifre sorulur, [ADR-0117](0117-password-for-shutdown.md).) Pencerede iki kez basılan **Bilgisayarı kapat** düğmesi vardır; Başlat menüsü ve Ctrl+Alt+Del de çalışır. Kapatma zorlanmaz: kaydedilmemiş iş varsa Windows sorar. **Hesap değiştir** oturum açma ekranını getirir, programlar açık kalır.
6. Uygulama sınırında ekran yalnız o uygulama öndeyken kararır. Odak uygulamada kalır; Alt+Tab, Alt+F4 ve **Uygulamayı küçült** düğmesi işler.
7. Ekran karartılmışken süre sayılmaz.

### Uyku
8. Var olan uyku komutu kullanılır, hazırda bekletme değil. Uyandırılırsa 60 saniye sonra yeniden uyur.

### Ortak
9. Uyarılar ve 60 saniye kilitteki gibidir. Karartma kilit açılınca 60 saniye sonra döner.
10. **Karartılamayan ya da uyutulamayan bilgisayar kilitlenir.** Uyku 15 saniyede gelmezse de kilitlenir.
11. Aynı anda birkaç sınır dolmuşsa en güçlü eylem yapılır: kilit, sonra uyku.
12. Uygulama sınırı olan hesapta oturum yardımcısı yanıt vermezse öndeki uygulamayı bu süreç söyler. 5.1.0'daki "yardımcıyı sürekli kapatma" açığı böyle kapanır.

## Değerlendirilen Alternatifler
- **Pencereyi oturum yardımcısında açmak:** kullanıcı Görev Yöneticisi'nden kapatır. Elendi.
- **Ayrı bir Windows masaüstü:** pencereler hiç görünmez, ama Başlat menüsü ve kapatma yolları da gider; süreç çökerse kişi boş ekranda kalır. Elendi.
- **Ekranı yarı saydam karartmak:** oyun ve film görünmeye devam eder. Elendi.
- **Uygulamayı kapatmak:** kaydedilmemiş iş gider. Plan yasaklıyor.

## Sonuçlar
- Servis durursa boru kapanır ve ekran açılır. Servisi durdurmak yönetici ister.
- **Sınır:** sınırlanan kişi Windows yöneticisiyse karartma sürecini sonlandırabilir; en geç 5 saniyede yeniden açılır.
- **Sınır:** Başlat menüsü, bildirim merkezi ve Alt+Tab önizlemesi Windows'un kendi katmanındadır, karartmanın üstünde görünür.
- **Sınır:** karartma sesi kesmez.
- **Sınır:** uyku, sürmekte olan dosya aktarımını ve ekran yayınını keser.
- Pencere geliştirme sırasında görünmeyen bir masaüstünde denendi. SYSTEM yetkisiyle gerçek oturumda denenmesi "Elle denenecekler" listesindedir.
