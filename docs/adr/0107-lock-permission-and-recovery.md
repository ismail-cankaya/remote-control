# ADR-0107: Kilitte izin ve kurtarma

- **Durum:** Kabul (7.4.2)
- **Tarih:** 2026-12-31
- **Karar veren:** Kullanıcı (10 dakika izin, kurtarma kodu, yedek yönetici); yöntem öneri

## Bağlam
[Ayar kilidini](0105-settings-lock.md) bilgisayarda yalnız ebeveyn parolası açıyor. Ebeveyn yanında değilse parolayı söylemesi gerekirdi. Telefon kaybolur ve parola unutulursa kilit kalırdı.

## Karar
1. İzin 10 dakikadır, yalnız bilgisayarın başındaki uygulamaya ve o an ekrandaki hesaba verilir. Bellekte durur, servis yeniden başlarsa biter.
2. İzin Yönetici Modu'nu parolasız açar. **Kilidi kaldırmaya ve yönetenin eşleşmesini silmeye yetmez**, yoksa 10 dakikalık izin kalıcı olurdu.
3. Reddedilen istek 1 dakika yinelenemez.
4. Kurtarma kodu 12 rakamdır, yöneten cihazda istenince bir kez gösterilir. Bilgisayarda yalnız yavaş özeti durur. Yanlış kod, yanlış parola gibi sayılır ve 5 denemeden sonra 5 dakika beklenir.
5. Kod kilidi bütünüyle kaldırır. Telefon kayıpsa yeniden kilitleyecek kimse yoktur.
6. Yedekler kuran cihazla aynı yetkidedir. Yalnız böyle, kayıp cihazın yetkisi yedekten silinebilir. En çok 4 yedek olur, son yönetici çıkarılamaz.
7. Kilit bilgisayarda kaldırılınca bütün yönetenlere bildirim gider.

## Değerlendirilen Alternatifler
- **Kodu ilk onayda kendiliğinden göstermek:** telefon o sırada kapalıysa kod görülmeden kaybolurdu.
- **Yedeğe az yetki vermek:** kayıp telefonun yetkisini silemezdi.
- **İzni kumandalara da vermek:** kilitli hesaptaki kişinin kendi telefonu da ayarlara girerdi.

## Sonuçlar
- Ebeveyn parolası unutulsa da kilit açılabilir.
- **Sınır:** kodu gören kişi kilidi kaldırabilir. Yenileyince eskisi çalışmaz.
- **Sınır:** bildirim yalnız Android telefona gider. Yöneten bilgisayarda istek **Ayar kilidi** sayfasında görünür.
