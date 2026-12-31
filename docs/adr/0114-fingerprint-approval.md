# ADR-0114: Parola yerine telefonun parmak izi

- **Durum:** Kabul (7.6.0)
- **Tarih:** 2026-12-31
- **Karar veren:** Kullanıcı (parola yerine parmak izi ya da telefon şifresi); yöntem öneri

## Bağlam
Telefondan yapılan yönetici işleri her seferinde kullanıcı adı ve parola soruyor. [ADR-0076](0076-parent-quick-actions.md) yalnız hızlı işlemler için imzalı bir onay getirmişti. Orada bilgisayar, anahtarı hangi parolanın tanıttığını bilmiyordu: sıradan bir hesabın parolasıyla tanıtılan anahtar, sonradan konan süre sınırında da geçiyordu.

## Karar
1. Telefonda **Ayarlar > Uygulama > Parmak iziyle onay** açılınca Yönetici Modu parola yerine telefonun imzasıyla açılır. Başta kapalıdır.
2. Her bilgisayar parolayı bir kez sorar. O parola telefonun anahtarını tanıtır ve hiçbir yerde saklanmaz. Açık Yönetici Modu anahtar tanıtmaya yetmez.
3. Bilgisayar anahtarla birlikte onu tanıtan parolanın derecesini saklar: ekrandaki hesap, Windows yöneticisi ya da ebeveyn. **Anahtar yalnız o parolanın bugün geçeceği yerde geçer.** Sınır ya da kilit sonradan konursa yeten parola bir kez daha sorulur.
4. Ebeveyn parolası değişince eskisiyle tanıtılmış anahtarlar düşer. Parolayı değiştiren telefonunki sürer.
5. İmza bilgisayarın kimliğini, 2 dakika yaşayan ve bir kez geçen sayıyı ve telefonda görünen işin adını kapsar.
6. İki yol vardır: **Parmak izi veya telefon şifresi** (varsayılan) ve **Yalnız parmak izi**. İkincisinde telefona yeni parmak izi eklenince Android anahtarı geçersiz kılar. Yol değişince bilgisayarlar parolayı yeniden sorar. Süre sınırı olan bir bilgisayar varsa sayfa ikincisini önerir.
7. Bilgisayarda **PC'de onay** seçiliyse soru yine orada çıkar. Süre sınırı varken o yol zaten geçmez, parmak izi geçer.
8. Ebeveyn parolasını koymak, değiştirmek ve sıfırlamak, hesabı ortak yapmak ve kurtarma kodu parola istemeye devam eder. Bilgisayarın başındaki de parola yazar.

9. (7.6.1) Hızlı işlem ya da Güvenlik ağı parolayla onaylanınca aynı parola telefonu da tanıtır. Sayfaların kendi anahtarları kalır ve ayarı açar.

## Değerlendirilen Alternatifler
- **Parolayı telefonda saklayıp parmak iziyle açmak:** parolanın kopyası çoğalır.
- **Her işe ayrı imza:** art arda yapılan ayarlarda her dokunuşta parmak izi sorulurdu. Yönetici Modu bugünkü gibi 10 dakika açık kalır. Süre vermek ve karartmak ayrıca sorar.

## Sonuçlar
- Eşleşme kaldırılınca anahtar silinir. 7.6.0'a kadar kayıt yanlış adla arandığı için silinmiyordu. O telefon yine de bağlanamıyordu.
- 7.5.2 ve öncesinde açılmış parmak izi anahtarlarının derecesi bilinmez, parola bir kez daha sorulur.
- **Sınır:** Windows hesabının parolası değişince bilgisayar bunu bilemez, o hesapla tanıtılmış anahtar sürer. Hesap yönetici olmaktan çıkarsa ya da ona sınır konursa anahtar geçmez.
- **Sınır:** telefon şifresini bilen kişi ilk yolda onay verebilir. Parmak izi telefonda kayıtlı olan kişi iki yolda da verebilir.
- **Sınır:** Android 10'da yalnız parmak izi çalışır. Keystore ve onay penceresi gerçek telefonda denenmedi.
