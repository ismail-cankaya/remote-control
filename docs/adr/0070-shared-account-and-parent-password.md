# ADR-0070: Ortak hesap ve ebeveyn parolası

- **Durum:** Kabul (5.6.1)
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (süre dolunca ekran kararır ve parola sorar; ayrı parola konabilir, konmazsa yönetici parolası geçer); ayrıntılar öneridir

## Bağlam
[ADR-0068](0068-digital-balance.md) sınırı, ancak sınırsız ikinci bir Windows yöneticisi varken koyduruyordu: yoksa sınırı kimse kaldıramazdı. Evde çocuk ebeveynin tek yönetici hesabını kullanıyorsa hiçbir sınır konamıyor, uygulama da nedenini söylemiyordu.

## Karar
### Ortak hesap
1. Hesap **ortak** olarak işaretlenebilir. Ortak hesaba, tek yönetici olsa da sınır konur.
2. İşaretlerken ekranı açacak parola bir kez sorulur; doğrulanmadan hiçbir şey kaydedilmez. Aynı parola Yönetici Modu'nu da açar.
3. Ortak hesapta eylem yalnız **uyar** ya da **karart** olur; eski kilit ve uyku kuralları karartmaya döner. Kilidi hesabın Windows parolası ya da PIN'i açar ve süre orada sorulmaz.
4. Sınır varken ve başka yönetici yokken ortaklık kapatılamaz (`no_other_admin`): ADR-0068'in "kimse dışarıda kalmasın" kuralı sürer.

### Parola
5. **Ebeveyn parolası** isteğe bağlıdır (4 – 128 karakter). Konmuşsa kararan ekranı ve sınır varken Yönetici Modu'nu ortak hesapta yalnız o açar; konmamışsa seçilen Windows yönetici hesabının parolası.
6. Parola saklanmaz; rastgele tuzlu PBKDF2-HMAC-SHA256 özeti (600.000 tur) saklanır.
7. İlk parola Windows yönetici parolasıyla konur. Değiştirme ve kaldırma şu anki ebeveyn parolasını ister.
8. Unutulursa Windows yönetici parolasıyla sıfırlanır; telefona uyarı gider, günlüğe yazılır. İstenirse sıfırlama yalnız eşleşmiş telefondan yapılır (`resetRemote`). Eşleşmiş cihaz yokken bu seçilemez, hiç cihaz kalmazsa geçersiz olur: ebeveyn dışarıda kalmasın.
9. Windows hesabının parolası yoksa önce ebeveyn parolası konur; bu durumda ilk parola açık Yönetici Modu ile kabul edilir.
10. 5 yanlış denemede ekran 5 dakika bekler. Sayaç ekrana özeldir; telefonun Yönetici Modu etkilenmez.

### Kararan ekran
11. Doğru paroladan sonra seçilir: **30 dakika**, **1 saat**, **bugün serbest**, **ben kullanıyorum**. Verilen süre bilgisayarın tamamına konan kuralların hepsini kapsar.
12. **Ben kullanıyorum** kilide, uykuya ya da 30 dakika dokunulmamasına kadar sürer; süre sayılmaz.
13. **Bilgisayarı kapat** ve **Hesap değiştir** parolasız çalışır. (7.10.0: istenirse parola sorulur, [ADR-0117](0117-password-for-shutdown.md).)
14. Karartma dışarıdan kapatılırsa birkaç saniyede geri gelir ve telefona bildirilir.

### Arayüz
15. Sınır konamayan yerde satır pasif durmaz: dokununca nedeni ve çözümü (hesabı ortak yapmak) yazar.

## Değerlendirilen Alternatifler
- **ADR-0063 ayrı yönetici parolasını elemişti.** Orada parola bütün Yönetici Modu içindi ve ikinci bir sıfırlama yolu istiyordu. Buradaki yalnız dijital denge içindir: ortak hesapta Windows parolasını çocuk da bilebilir. Sıfırlama yolu yine Windows yöneticisidir.
- **Ortak hesapta kilit:** çocuk hesabın parolasını biliyorsa sınırı açar. Elendi.
- **Yalnız ebeveyn parolası (Windows parolası hiç geçmesin):** kullanıcı ayrı parolayı isteğe bağlı istedi.

## Sonuçlar
- Olumlu: tek hesaplı bilgisayarda da sınır konur ve ebeveyn dışarıda kalmaz.
- **Sınır:** çocuk yönetici hesabındaysa hizmeti durdurabilir ya da programı kaldırabilir; Windows varsayılan olarak yalnız "Evet" sorar. Bu koruma küçük çocuk içindir.
- **Sınır:** Güvenli Mod'da sınır büyük olasılıkla çalışmaz; denenmedi.
- **Sınır:** ekranı tek bir Windows hesabı açar. Onun parolası sonradan boşaltılırsa ekran açılmaz; parola yeniden konur ya da telefondan süre verilir.
- **Sınır:** `resetRemote` açıkken parola unutulur ve tek telefon da kaybolursa uygulamadan sıfırlanamaz; seçeneğin altında yazar.
- Etkilenen projeler: `windows-agent`, `rc_core`, `rc_ui`, `mobile-app`, `protocol`.
