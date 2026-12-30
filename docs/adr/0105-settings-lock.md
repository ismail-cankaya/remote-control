# ADR-0105: Ayar kilidi

- **Durum:** Kabul (7.4.0)
- **Tarih:** 2026-12-31
- **Karar veren:** Kullanıcı (kilit, tek onay, ebeveyn parolası); yöntem öneri

## Bağlam
Bilgisayar birine verilince o kişi uzaktan kontrolü kapatabiliyor, eşleşmeleri silebiliyordu. Bu işler Yönetici Modu ister ([ADR-0063](0063-admin-elevation-and-audit.md)), ama ekrandaki kişinin kendi Windows parolası onu açar. Süre sınırı olan hesapta yönetici hesabı istenir ([ADR-0068](0068-digital-balance.md)), sınırı olmayan hesapta istenmez.

## Karar
1. Kilidi eşleşmiş bir cihaz ister, bilgisayarda **bir kez** onaylanır. Sonraki değişiklikleri o cihaz onaysız yapar.
2. Onay **ebeveyn parolası** ister. Yoksa aynı pencerede Windows yöneticisiyle konur. Parolasız onay olsaydı ekranın başındaki herhangi biri başkasını yönetici yapabilirdi.
3. Hesaplar tek tek seçilir, 7.4.0'da yalnız **standart** hesaplar. Yönetici hesabındaki kişi servisi kaldırabilir, o yüzden orada kilit söz vermek yanlış olur. Kendi hesabını vermek 7.4.1'in işidir.
4. Kilitli hesap ekrandayken Yönetici Modu'nu, kilidi yöneten cihaz dışında **yalnız ebeveyn parolası** açar. Ekranda kimse yoksa ya da hesap bulunamazsa kilit geçerlidir.
5. Ebeveyn parolası kilidi kaldırmaz, ayarları Yönetici Modu süresi kadar açar. **Kilidi kaldır** o sırada ayrıca seçilir.
6. Kural serviste, Yönetici Modu kapısında uygulanır. Kilit gelince ebeveyn parolasıyla açılmamış yetkiler ve açık eşleştirme kodu kapanır.
7. Yöneten cihazın eşleşmesi kaldırılınca kilit **kalır**. Yoksa eşleşmeyi silmek kilidi açmanın yolu olurdu.

## Değerlendirilen Alternatifler
- **Her ayarı ayrı ayrı kapatmak:** yeni eklenen ayar unutulabilirdi. Korunan işlerin hepsi zaten Yönetici Modu'ndan geçiyor.
- **Kilidi uygulamanın ekranında tutmak:** başka bir istemci yerel kanaldan geçebilirdi.
- **Süre sınırı olan hesapları kendiliğinden kilitlemek:** kimin kilitli olduğu görünmezdi, sınır kalkınca kilit de kalkardı.

## Sonuçlar
- Ebeveyn parolası unutulursa kilitli olmayan bir yönetici hesabına geçilir, orada ayarlar Windows parolasıyla açılır. Kurtarma kodu 7.4.2'de gelir.
- Kilit açıkken ebeveyn parolası kaldırılamaz.
- **Sınır:** bilgisayarı güvenli kipte ya da başka diskle açan kişiyi durdurmaz.
