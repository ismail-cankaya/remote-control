# 1.4.1 – 1.14 sürüm planı

Kullanıcının 2026-12-23'te onayladığı plan. Sürümler sırayla yapılır: her x.y kendi dalında ve bir öncekinin üstünde, ara sürümler (x.y.z) aynı dalda ayrı commit'lerle. Her ara sürüm ayrı derlenir ve ayrı denenebilir. 1.4.1 onayla `test`'e alındı; 1.4.2 ve sonrası `test`'e, hiçbiri `main`'e onaysız alınmaz.

Bu dosya ilerlemenin tek kaynağıdır: yarıda kalan iş buradan sürdürülür.

## Her sürümde yapılacaklar
ADR (mimari karar varsa) → kod ve test → inceleme → sürüm adı ve kodu → Windows kurulumu + imzalı APK (`installer/dist/`, git'e girmez) → belge → commit ve push.

Yeni izin ve paylaşım özellikleri kapalı gelir. Serbest komut çalıştırma yoktur. Çözülemeyen özellik atlanır ve nedeni yazılır.

## Sürümler

| Sürüm | Konu | Dal | Durum |
|---|---|---|---|
| 1.4.1 | Pano eşitleme, kol sürücüsü, simge yenileme, Windows'ta görsel testler | `feature/auto-clipboard-and-gamepad-setup` | ✅ `test`'te |
| 1.4.2 | Uygulamalar içinde İşlemler | `feature/processes-in-apps-page` | ✅ |
| 1.4.3 | Dosyaya dokununca açma, 1 günlük önbellek | `feature/open-remote-files` | ✅ |
| 1.5.0 | Kısayol paneli: hazır düğmeler (uygulama aç, medya, kilitle) | `feature/shortcut-panel` | ✅ |
| 1.5.1 | Kendi tuş birleşimlerin | aynı | ✅ |
| 1.5.2 | Sıralama, simge, birden çok sayfa | aynı | ✅ |
| 1.6.0 | PC sesi telefonda | `feature/pc-audio-streaming` | ✅ |
| 1.6.1 | Ekran kapalıyken de çalar, bildirimden durdurulur | aynı | ✅ |
| 1.6.2 | Gecikme ve kalite ayarı | aynı | ✅ |
| 1.7.0 | Sunum kumandası: slayt geçişi, süre sayacı | `feature/presentation-remote` | ✅ |
| 1.7.1 | Ekranda işaretçi | aynı | ✅ |
| 1.8.0 | Fotoğraf yedekleme: seçilenleri elle | `feature/photo-backup` | ✅ |
| 1.8.1 | Yenileri ev ağında otomatik | aynı | ✅ |
| 1.8.2 | Videolar, yarım kalanı sürdürme, geçmiş | aynı | ✅ |
| 1.9.0 | PC uyarıları: disk ve pil | `feature/pc-alerts` | ✅ |
| 1.9.1 | Biten iş bildirimi | aynı | ✅ |
| 1.10.0 | Bildirime PC'den yanıt | `feature/notification-reply` | ✅ |
| 1.10.1 | Bildirimin diğer düğmeleri | aynı | ✅ |
| 1.11.0 | Paylaş menüsünden tek dosya | `feature/share-files-to-pc` | ✅ |
| 1.11.1 | Çoklu dosya, hedef cihaz seçimi | aynı | ✅ |
| 1.12.0 | Panoda görsel: PC → telefon | `feature/clipboard-images` | ✅ |
| 1.12.1 | Panoda görsel: telefon → PC | aynı | ✅ |
| 1.13.0 | Telefonumu bul (sessizde de çalar) | `feature/find-my-phone` | ✅ |
| 1.14.0 | Otomasyonlar: bağlantı kuralları | `feature/automations` | ✅ |
| 1.14.1 | Saat ve pil kuralları | aynı | ✅ |
| 1.14.2 | Kural geçmişi, bildirimler | aynı | ✅ |
| 1.14.3 | Bluetooth ile kumanda: yanlış eşlemeyi anlama, düzeltilen adımlar | `feature/bluetooth-pairing-fix` | ✅ |
| 1.15.0 | Tek liste; fare ve klavye bilgisayarın özelliği, Wi-Fi'de de | `feature/bluetooth-transport` | ✅ |
| 1.15.1 | Ağ yoksa kendiliğinden Bluetooth, Bluetooth'tan ilk eşleştirme | aynı | ✅ |
| 1.15.2 | Bluetooth'ta pano, bildirim, uyarı; elle bağlantı seçimi | aynı | ✅ |
| 1.15.3 | Uyuyan ekranı uyandırma, yedek ekran yakalama | [0027](../adr/0027-pc-screen-capture-and-encoding.md) | ✅ |

Paketler `installer/dist/` klasöründedir (`RemoteControl-Setup-<sürüm>.exe`, `RemoteControl-<sürüm>.apk`). 1.8.0 ve 1.8.1 paketleri, sonradan bulunan iki hatanın (yedekleme başlarken çökme, taşan yazı) düzeltmesini de içerir; daldaki commit'lerinde bu düzeltme 1.8.2'dedir.

Her sürüm bir öncekini içerir: yalnız en son sürüm kurularak hepsi denenebilir.

## Cihazda denenecekler

1.15.3 ile kalan denemeleri (Telefonumu bul, Bluetooth'tan kaydırma ve sürükleme, telefondan bilgisayara pano, uyarılar, ilk eşleşme, güç, kısayol, sunum) İsmail deneyecek (2026-12-23).

### 1.4.1
- [ ] Kurulumu mevcut sürümün üstüne yapınca görev çubuğu ve masaüstü kısayolunda yeni logo görünüyor.
- [ ] Oyun kolu sürücüsü: kurulumdaki seçenek ve Ayarlar'daki **Kur**, UAC onayı, yeniden başlatma.
- [ ] Pano iki yönde kendiliğinden eşitleniyor; Android'de **Bilgisayara gönder** menüde.

### 1.4.2
- [ ] Uygulamalar açılınca uygulamalar görünüyor; **İşlemler** geçişi listeyi açıyor, sonlandırma çalışıyor (telefon ve PC).

### 1.4.3
- [ ] Fotoğraf ve video dokununca uygulamada açılıyor (telefondan PC'ye ve PC'den telefona); video ileri sarılıyor.
- [ ] Word, PDF ve metin dosyası cihazın varsayılan uygulamasında açılıyor; İndirilenler'de kopya kalmıyor.
- [ ] Büyük dosyada ilerleme ve İptal; aynı dosya ikinci kez beklemeden açılıyor.
- [ ] `.exe` dokununca açılmıyor, İndir çalışıyor.

### 1.5.0
- [ ] Kısayollar bölümünde medya, ses ve kilit düğmeleri çalışıyor (telefon ve PC).
- [ ] Düzenle → Ekle → Uygulama ile eklenen uygulama açılıyor; uygulamayı kapatıp açınca düğme duruyor.

### 1.5.1
- [ ] Düzenle → Ekle → Tuşlar ile Ctrl+C, Alt+Tab, Win+D, Win+Shift+S birleşimleri çalışıyor; basılı kalan tuş yok.

### 1.5.2
- [ ] Düzenle'de düğme sürükleyip sıralama (telefonda ve PC'de), simge seçme, sayfa ekleme, adlandırma ve kaldırma; uygulamayı kapatıp açınca düzen korunuyor.

### 1.6.0
- [ ] Telefonda Genel bakış → **Bilgisayarın sesi** açılınca PC'de soru çıkıyor; Evet deyince PC'de çalan ses telefondan duyuluyor, Hayır deyince duyulmuyor.
- [ ] Dinlerken PC ekranının üstünde gösterge var; kapatınca kayboluyor.
- [ ] PC'de Ayarlar → Erişim → **Sesi sormadan dinleme** açıkken soru çıkmıyor.
- [ ] PC'nin ses çıkışı (hoparlör ↔ kulaklık) değişince ses sürüyor.

### 1.6.1
- [ ] Dinlerken ekranı kapatınca ve başka uygulamaya geçince ses sürüyor; bildirimdeki **Durdur** bitiriyor.
- [ ] Telefon çalınca ya da başka müzik uygulaması açılınca dinleme bitiyor; kulaklık çıkınca hoparlörden çalmıyor.
- [ ] Uygulamayı kapatıp açınca anahtar süren dinlemeyi doğru gösteriyor.

### 1.6.2
- [ ] Ses bölümünde Gecikme (Az, Dengeli, Kesintisiz) ve **Az veri kullan** dinlerken değişiyor; PC yeniden sormuyor, ses kısa bir aradan sonra sürüyor.

### 1.7.0
- [ ] Telefonda **Sunum**: PowerPoint açıkken Baştan başlat, Sonraki, Önceki, Ekranı karart, Bitir çalışıyor.
- [ ] Süre sayacı: planlanan süre dolunca telefon titriyor; sayfadan çıkıp dönünce sayaç sürüyor; ekran kendiliğinden kapanmıyor.

### 1.7.1
- [ ] Sunum'da işaretçi alanına basılı tutunca bilgisayarda kırmızı nokta parmağı izliyor, bırakınca kayboluyor; iki ekranlı PowerPoint sunucu görünümünde izleyici ekranında görünüyor.

### 1.8.0
- [ ] Fotoğraf yedeği: izin verince fotoğraflar ızgarada görünüyor; birkaçını seçip yedekleyince bilgisayarda `Resimler\Telefon yedeği\yıl-ay` içinde, çekim tarihi ve konum bilgisiyle duruyor.
- [ ] Yedek sürerken uygulamayı kapatınca bildirimden ilerleme görünüyor ve sürüyor; ikinci kez yedekleyince aynı fotoğraf tekrar kopyalanmıyor.

### 1.8.1
- [ ] Evdeyken **Ev ağında kendiliğinden yedekle** açılıyor; yeni bir fotoğraf çekip uygulamayı kapatınca en geç yarım saat içinde bilgisayara geliyor.
- [ ] Mobil veride ya da başka Wi-Fi'da hiçbir şey gönderilmiyor.

### 1.8.2
- [ ] **Videolar da yedeklensin** açılınca videolar listeye giriyor; büyük bir video giderken Wi-Fi'ı kapatıp açınca ya da **sürdür** deyince baştan başlamıyor.
- [ ] **Yedekleme geçmişi** kopyalananları günüyle ve bilgisayardaki yoluyla gösteriyor.

### 1.9.0
- [ ] Ayarlar → Cihazlar → bilgisayar → **Telefona gelen uyarılar**: açınca sessiz bildirim çıkıyor, hepsi kapanınca gidiyor.
- [ ] Dizüstü şarjdan çekiliyken %20'ye inince (uygulama kapalıyken de) telefona bildirim geliyor.

### 1.9.1
- [ ] Uygulamalar → İşlemler'de bir programın ziline dokunup programı kapatınca telefona "… bitti" bildirimi geliyor.

### 1.10.0
- [ ] Telefonda **Bilgisayardan yanıt** açıkken bir WhatsApp ya da SMS bildirimine bilgisayardan yanıt gidiyor; ayar kapalıyken düğme görünmüyor.

### 1.10.1
- [ ] Bir e-posta ya da mesaj bildirimindeki "Okundu" ya da "Arşivle" düğmesi bilgisayardan basınca telefonda da işliyor.

### 1.11.0
- [ ] Galeriden bir fotoğraf ve dosya yöneticisinden bir PDF paylaş menüsündeki **Bilgisayara gönder** ile İndirilenler'e gidiyor; pencere kapatılınca büyük bir video da tamamlanıyor.

### 1.11.1
- [ ] Galeride birkaç fotoğraf seçip hepsi birden gönderiliyor; birden çok bilgisayar eşleşmişse son seçilen başta.

### 1.12.0
- [ ] Görsel anahtarı açıkken bilgisayarda Win+Shift+S ile alınan ekran alıntısı telefonda bir mesajlaşma uygulamasına yapıştırılıyor; tarayıcıdan "Resmi kopyala" da geliyor.

### 1.12.1
- [ ] Telefonda (örneğin tarayıcıda) "Resmi kopyala" deyip uygulamayı açınca görsel bilgisayarda Paint'e ve Word'e yapıştırılıyor.

### 1.13.0
- [ ] Anahtar açık ve telefon sessizdeyken **Çaldır** telefonu çaldırıyor; kilit açılınca susuyor ve alarm düzeyi eskisine dönüyor.
- [ ] Ekranı uzun süredir kapalı telefon da çalıyor.

### 1.14.0
- [ ] Kilitleme kuralı 2 dakikayla eklenip telefonun Wi-Fi'si kapatılınca bilgisayar 2-3 dakika sonra kilitleniyor.
- [ ] Telefon ekranı kapalı, evde ve Wi-Fi'ye bağlıyken en az bir saat yanlışlıkla kilitlenmiyor.

### 1.14.1
- [ ] Birkaç dakika sonrasına kurulan "bilgisayarı kapat" kuralı uyarı veriyor ve **İptal et** ile duruyor.
- [ ] Dizüstünde pil kuralı prizden çekiliyken çalışıyor.

### 1.14.2
- [ ] Kural çalışınca geçmişte görünüyor; telefonda anahtar açıksa bildirim geliyor (telefon ağdan çıkmışsa dönünce).

### 1.14.3
- [x] Eski eşlemeyle bağlanınca "Bilgisayar telefonu klavye olarak tanımıyor" yazıyor.
- [x] Eşleme iki tarafta silinip Bluetooth ile kumanda sayfası açıkken yeniden yapılınca bağlanıyor; fare, klavye (Türkçe harfler) ve kol (`joy.cpl`) çalışıyor.
- [x] Kol kapanınca ekran dik konuma dönüyor (1.14.3'te düzelmemişti; 1.15.0'da düzeldi, Galaxy A34'te denendi).
- [ ] Bluetooth ile kumandada iki parmakla kaydırma ve bir oyunda kol.

### 1.15.0
- [ ] Uygulama açılınca bilgisayar listede ve yanında Wi-Fi yazıyor; bilgisayar kapanınca en geç yarım dakikada Ulaşılamıyor ya da Bluetooth'la eşli oluyor.
- [ ] Wi-Fi'den **Fare ve klavye**: imleç, tıklama, iki parmakla kaydırma, sürükleme, Türkçe yazı, Ctrl+C. _(2026-12-23: imleç, sol ve sağ tık, Türkçe yazı, Enter, Sil ve Ctrl kısayolu çalıştı; kaydırma ve sürükleme denenmedi.)_
- [ ] Telefonun Wi-Fi'si kapalıyken listeden **Fare ve klavye** ve **Oyun kolu** Bluetooth'tan açılıyor.

### 1.15.1
- [ ] Telefonun Wi-Fi'si kapatılınca bilgisayar kendiliğinden **Bluetooth ile bağlı** oluyor; güç, ses, uygulamalar, işlemler, kısayollar ve sunum çalışıyor. _(2026-12-23: kendiliğinden bağlandı; özelliklerin hepsi tek tek denenmedi.)_
- [x] Wi-Fi açılınca bir dakika içinde **Wi-Fi ile bağlı** oluyor.
- [ ] Bluetooth'tayken ekran, dosyalar, fotoğraf yedekleme ve bilgisayarın sesi soluk ve **Wi-Fi gerekir** yazıyor. _(2026-12-23: ekran, dosyalar ve fotoğraf yedeğinde görüldü; bilgisayarın sesine bakılmadı.)_
- [ ] Yalnız Bluetooth'la eşli bilgisayara dokununca kodla eşleşiliyor; Wi-Fi'de yeniden eşleşmek gerekmiyor.
- [ ] Bilgisayarda Ayarlar → Erişim → **Bluetooth'tan bağlantı** kapatılınca Bluetooth bağlantısı kesiliyor.
- [ ] Bilgisayarda Bluetooth kapatılıp açılınca ve uykudan sonra yeniden bağlanılıyor.
- [ ] Windows'ta oturum açılmamışken Bluetooth'tan bağlanılıyor.

### 1.15.2
- [ ] Telefonun Wi-Fi'si kapalıyken telefonun bildirimleri bilgisayarda görünüyor (yansıtma açıkken). _(2026-12-23: Wi-Fi açıkken elle seçilen Bluetooth'ta çalıştı; bildirim 1 saniyede geldi, bilgisayardan kapatıldı. Wi-Fi kapalıyken denenmedi.)_
- [ ] Wi-Fi yokken bilgisayardan **Telefonumu bul** telefonu çaldırıyor. _(2026-12-23: telefonda izni kapalıydı, denenmedi.)_
- [ ] Wi-Fi yokken kopyalanan metin iki yönde de geçiyor. _(2026-12-23: elle seçilen Bluetooth'ta bilgisayardan telefona gönderildi; telefondan bilgisayara denenmedi.)_
- [ ] Wi-Fi yokken bilgisayarın uyarısı (ör. izlenen işlem bitti) telefona geliyor. _(2026-12-23: uyarı Wi-Fi'den geldi; elle seçim uyarı bağlantısını etkilemez, Bluetooth yolu denenmedi.)_
- [x] Bilgisayarın sayfasındaki Wi-Fi simgesinden **Bluetooth** seçilince geçiyor ve Wi-Fi varken de orada kalıyor; **Otomatik** seçilince Wi-Fi'ye dönüyor.
- [ ] Seçilen yol kopunca bağlantı Otomatik'e dönüyor ve bu söyleniyor.
- [ ] Telefonun ekranı uzun süre kapalıyken bilgisayar Bluetooth'tan bağlanabiliyor.

### 1.15.3
- [x] Bilgisayarın ekranı uyuduktan sonra telefondan **Ekran** açılınca bilgisayar ekranı uyanıyor ve görüntü geliyor. _(2026-12-23: ekran 4 saniyede uyandı, 30 fps, 72–80 ms.)_
- [ ] Windows hızlı yakalamayı reddetmeyi sürdürürse görüntü yedek yakalamayla, daha yavaş da olsa geliyor. _(2026-12-23: gerçek ekranda, yayın olmadan denendi: ekran uykudayken yedek 5. saniyede görüntü verdi, ekran uyanınca yarım saniyede hızlı yakalamaya döndü.)_
