## Bağlam
Şimdiye kadar **Bilgisayarı kapat** ve **Hesap değiştir** hiçbir durumda engellenmiyordu ([ADR-0068](0068-digital-balance.md) "Sınır" 5, [ADR-0069](0069-dim-and-sleep-actions.md) 5, [ADR-0070](0070-shared-account-and-parent-password.md) 13). Kullanıcı ekran kararmışken kapatmanın da şifre istemesini istedi.

## Karar
1. **Kapatmadan önce şifre sor** ayarı eklenir ve kapalı gelir. Açılmadıkça eski kararlar geçerlidir.
2. Ayarı motor saklar ve uygular, parolayı bu program doğrular. Ayrıntısı digital-balance ADR-0015'tedir.
3. `balance.shutdownLock` Yönetici Modu istemez, kanıtını kendi taşır: ebeveyn parolası, konmamışsa Windows yöneticisininki. Parola motora gitmez, günlüğe yazılmaz.
4. Açarken doğrulanan Windows hesabı, ekranda sorulacak hesap olur. Şifresi olmayan hesapla açılamaz.
5. Ayar açıkken ebeveyn parolası kaldırılırsa, şifresi olan bir Windows yöneticisi seçilir. Yoksa parola kaldırılamaz.
6. Motor ayarı bildirmiyorsa uygulama göstermez.
7. Kapatma yine zorlanmaz. Telefondan kapatma değişmez.

## Değerlendirilen seçenekler
- **Yönetici Modu istemek:** bilgisayarın başındaki ebeveyn önce yetki açar, sonra yine parola yazardı.
- **Her zaman sormak:** ekran açıkken bilgisayarı kapatmak sıradan bir iştir.

## Sonuçlar
- **Sınır:** düğmeye basılı tutmak ve fişi çekmek engellenemez.
- Başlat menüsü, Ctrl+Alt+Del ve kasadaki düğme 7.10.1'de kapandı. Motor Windows ayarlarını karartma boyunca değiştirir, eskilerini geri koyar (digital-balance ADR-0016).
- **Sınır (7.10.1):** karartma sürerken **Ekranı kilitle** Windows'ta çalışmaz ve hata verir. Ekran zaten kapalıdır.
