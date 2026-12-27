# Kullanım Kılavuzu

Remote Control ile telefondan Windows PC'yi (güç, dosyalar, işlemler, canlı ekran ve fare/klavye), PC'den Android telefonu (dosyalar, ses, ekran) ya da başka bir Windows PC'yi yönetirsiniz. Cihazlar birbirine **doğrudan** bağlanır: aracı sunucu yoktur. Evde aynı ağda, dışarıdan ise kendi VPN'inizle (Tailscale önerilir) çalışır.

İçindekiler: [PC kurulumu](#1-pc-kurulumu) · [Telefon kurulumu](#2-telefon-kurulumu) · [Eşleştirme](#3-eşleştirme) · [Evde ve dışarıda kullanım](#4-evde-ve-dışarıda-kullanım) · [Bir PC'den başka PC'yi kontrol](#5-bir-pcden-başka-pcyi-kontrol) · [Güncelleme](#6-güncelleme) · [Kaldırma](#7-kaldırma) · [Sorun giderme](#8-sorun-giderme) · [APK imza anahtarı](#9-apk-imza-anahtarı-geliştirici) · [Arayüz ve Ayarlar](#10-arayüz-ve-ayarlar) · [Oyun kolu](#14-oyun-kolu-telefondan) · [Fare, klavye ve Bluetooth](#15-fare-klavye-ve-bluetooth-telefondan)

---

## 1. PC kurulumu

1. `RemoteControl-Setup-<sürüm>.exe` dosyasını çalıştırın.
2. **SmartScreen uyarısı:** Kurulum paketi ticari bir sertifikayla imzalı olmadığı için Windows "Windows kişisel bilgisayarınızı korudu" diyebilir. **Ek bilgi → Yine de çalıştır** ile devam edin. Dosyayı yalnız kendi derlediğiniz ya da güvendiğiniz kaynaktan aldıysanız yapın.
3. Yönetici onayı (UAC) isteyecektir: servis kurulacağı için gereklidir.
4. Kurulum seçenekleri:
   - **Masaüstü kısayolu** (isteğe bağlı).
   - **Windows Defender istisnası** (varsayılan kapalı). Defender ekran yakalama ve giriş bileşenlerini yanlışlıkla şüpheli görüp silerse işaretleyin; yalnız kurulum klasörünü (`C:\Program Files\RemoteControl`) istisnaya ekler. Sorun yaşamıyorsanız işaretlemeyin.
   - **Oyun kolu sürücüsünü indir ve kur** (varsayılan kapalı). Telefonu [oyun kolu](#14-oyun-kolu-telefondan) olarak kullanacaksanız işaretleyin; internet ve sonunda yeniden başlatma ister. Sonradan Ayarlar'dan da kurulur.
5. Kurulum bitince arka plan servisi (**Remote Control Agent**) çalışır durumdadır ve PC açılışında kendiliğinden başlar. Masaüstü uygulaması (**Remote Control**) Başlat menüsündedir.

Kurulum Windows güvenlik duvarına gelen bağlantı kuralını **yalnız Özel (Private) ağ profili** için ekler. Ortak ağlarda (kafe, otel) PC'ye dışarıdan bağlanılamaz; bu bilinçlidir.

> Ev ağınızın profili "Ortak" görünüyorsa telefon bağlanamaz: **Ayarlar → Ağ ve İnternet → Wi-Fi (ya da Ethernet) → ağınız → Ağ profili türü → Özel**.

## 2. Telefon kurulumu

1. `app-release.apk` dosyasını telefona kopyalayın ve açın.
2. Android "bilinmeyen uygulamaları yükleme" izni isteyecektir: dosyayı açtığınız uygulamaya (ör. Dosyalar) bu izni verin.
3. Uygulamayı açın. **Ayarlar → Bu telefona erişim → İzinler** ekranında izinler listelenir; her birinin yanındaki **Ver** düğmesi ilgili Android ayarını açar:

| İzin | Ne için | Gerekli mi |
|---|---|---|
| Bildirimler | Ajan açıkken kalıcı bildirim ve **Durdur** düğmesi | Önerilir |
| Pil kısıtlamasından muaf | Ekran kapalıyken bağlantı kopmasın | Önerilir |
| Tüm dosyalara erişim | PC'den telefondaki dosyaları gezme, indirme, yükleme | Dosya özelliği için |
| Rahatsız Etmeyin erişimi | Zil kipini PC'den sessize alma | Yalnız o özellik için |
| Erişilebilirlik hizmeti | Geri, Ana ekran, Son uygulamalar, kilitleme; ekran kaydı onayını otomatik verme | Yalnız o özellikler için |
| Yakındaki cihazlar (Bluetooth) | Telefonu Bluetooth klavye, fare ve kol yapma ([bölüm 15](#15-fare-klavye-ve-bluetooth-telefondan)); sayfa ilk açılınca sorulur, bu listede yoktur | Yalnız o özellik için |

Erişilebilirlik hizmeti ekran içeriğini okumaz; yalnız sistem tuşlarına basar.

4. Telefonu PC'den yönetmek istiyorsanız **Ayarlar → Bu telefona erişim → "Bu telefonu uzaktan kontrole aç"** anahtarını açın. Ajan açıkken bildirim çubuğunda "Uzaktan kontrol açık" görünür; bildirimdeki **Durdur** ile kapatabilirsiniz.

**Ekran paylaşımı (PC'den telefon ekranı):** Android her yayında ekran kaydı onayı ister. **Ayarlar → Bu telefona erişim** altında:
- **Ekran paylaşımını açık tut:** bir kez onaylarsınız; ekran kaydı simgesi açık kalır, pil biraz daha harcanır.
- **Ekran kaydı onayını otomatik ver:** onay penceresine otomatik basılır (erişilebilirlik izni gerekir).

## 3. Eşleştirme

Bir cihazı yönetebilmek için önce bir kez eşleştirirsiniz. Eşleştirme **yönetilecek cihazda** başlatılır:

1. Yönetilecek cihazda **Bu cihaz → Yeni cihaz eşleştir**. Ekranda bir QR kodu ve 6 haneli kod çıkar (süreli).
2. Kumanda olacak cihazda **Cihazlar → Cihaz ekle**:
   - telefondan **QR kodu tara**, ya da
   - **Adres (IP)**, **Port** (varsayılan `47800`) ve 6 haneli kodu elle girin.
3. Her iki ekranda bir **doğrulama kodu** çıkar. **Kodlar aynıysa** ikisinde de onaylayın. Kodlar farklıysa iptal edin: bağlantıda araya giren biri olabilir.
4. Cihaz kumandanın **Cihazlar** sayfasına eklenir; bundan sonra kod gerekmez.

Kumandaları yönetilen cihazda **Ayarlar → Bu PC'ye erişim** (telefonda **Bu telefona erişim**) bölümünde görür, **İptal et** ile erişimlerini kaldırabilirsiniz. Kaldırılan kumanda yeniden bağlanmak için baştan eşleştirilmelidir.

Kumanda cihazın adını **Ayarlar → Uygulama** bölümünde değiştirebilirsiniz; bu ad karşı taraftaki eşleşmiş cihazlar listesinde görünür.

### Misafir

Birine yalnız ekranı, sınırlı bir süre göstermek için gösterilecek cihazda **Bu cihaz → Misafir kodu** deyip süreyi seçin (15 dakika – 24 saat). Misafir kendi uygulamasında kodu her zamanki gibi girer; süre o bağlanınca başlar.

- Misafir yalnız izler: dokunamaz, yazamaz, dosyalara ve bildirimlere erişemez, uygulamadan kayıt alamaz. Ama **ekranda ne görünüyorsa onu görür**.
- Telefon izlenecekse her yayını telefonda sizin onaylamanız gerekir.
- Süre dolunca görüntü kapanır ve misafir listeden silinir. Daha önce bitirmek için **Ayarlar → Bu PC'ye erişim** (telefonda **Bu telefona erişim**) içinde **İptal et** deyin.
- Aynı anda tek kişi izleyebilir: misafir izlerken siz kendi kumandanızdan izleyemezsiniz.
- Bilgisayarda sıkı mod açıkken misafir alınamaz.

## 4. Evde ve dışarıda kullanım

### Evde (aynı ağ)

Aynı Wi-Fi'deki cihazlar **Cihazlar** ekranında kendiliğinden bulunur. Eşleşmiş cihaza dokunun: Genel bakış açılır ve özellikler kutularda görünür.

### Dışarıdan (VPN ile — Tailscale önerilir)

1. [Tailscale](https://tailscale.com)'i hem PC'ye hem telefona kurun ve **aynı hesapla** giriş yapın.
2. PC'nin Tailscale adresini (`100.x.y.z`) Tailscale uygulamasından öğrenin.
3. Cihazı bir kez Tailscale adresiyle de eşleştirin: PC'de **Bu cihaz → Yeni cihaz eşleştir**, telefonda **Cihaz ekle → Adres (IP)** alanına bu adres, port `47800` ve 6 haneli kod (VPN üzerinden otomatik bulma çalışmaz). Cihaz evde eşleşmişse yeni kayıt açılmaz; uygulama evdeki ve Tailscale adresini birlikte saklar. Bağlanırken bilinen bütün adresler aynı anda denenir ve hangisi açılırsa o kullanılır: evde yerel ağdan, dışarıda Tailscale'den bağlanır. Eşleşmiş bir cihaza adresi yeniden eşleştirmeden de ekleyebilirsiniz: **Ayarlar → Cihazlar → cihaz → Adresler**. İstediğiniz kadar adres ekleyip ad verebilirsiniz (Ev, Tailscale); bunlar kendiliğinden silinmez.
4. **Tailscale ağ bağdaştırıcısının profili Özel olmalı**, yoksa güvenlik duvarı bağlantıyı engeller. PC'de yönetici PowerShell'de:
   ```powershell
   Set-NetConnectionProfile -InterfaceAlias Tailscale -NetworkCategory Private
   ```

> ⚠️ **Portu internete açmayın.** Modemde 47800 (ya da başka bir port) için port yönlendirme yapmayın, PC'yi doğrudan internete açmayın. Remote Control yalnız ev ağında ve VPN içinde kullanılmak üzere tasarlandı. Dışarıdan erişim için her zaman VPN kullanın.

### Bağlantı koparsa

Wi-Fi değişimi, telefonun uykuya girmesi ya da VPN'in yeniden bağlanması bağlantıyı koparabilir. Uygulama kendiliğinden yeniden bağlanmayı dener (1, 2, 4… en fazla 30 sn arayla) ve **"Yeniden bağlanıyor… (n. deneme)"** gösterir; **Şimdi dene** ile beklemeden deneyebilirsiniz. Ekran yayını ve kopma yüzünden duran dosya aktarımları yeniden bağlanınca bir kez kendiliğinden sürer.

## 5. Bir PC'den başka PC'yi kontrol

1. Kurulum paketini **iki PC'ye de** kurun (aynı sürüm). Kontrol yetkisi tek yönlüdür: B'nin de A'yı yönetmesini istiyorsanız ters yönde ayrıca eşleştirin.
2. Yönetilecek PC'de **Bu cihaz → Yeni cihaz eşleştir**, yönetecek PC'de **Cihazlar → Cihaz ekle** ile [eşleştirin](#3-eşleştirme). PC kendini bulunan cihazlar arasında göstermez.
3. Cihaza tıklayın → **Ekran → Yayını başlat**.

**Klavye ve fare, sanal makinedeki gibi çalışır:**

| İşlem | Nasıl |
|---|---|
| Klavyeyi karşıya vermek | Görüntüye tıklayın ya da tam ekrana geçin. Artık Win, Alt+Tab, Alt+F4, Ctrl+Esc, Ctrl+Shift+Esc de karşı PC'de çalışır; yalnız karşı PC'nin imleci görünür. |
| Klavyeyi geri almak | **Sağ Ctrl**'ye tek başına basıp bırakın. Sağ Ctrl'si olmayan klavyelerde **Ctrl+Alt+Shift+K**. Üst çubuktaki klavye düğmesi de aynı işi yapar. |
| Tam ekran | Üst çubuktaki düğme. Çubuk gizlenir; imleci ekranın üst kenarına götürünce açılır. |
| Karşı PC'yi kilitlemek | Üst çubuktaki kilit düğmesi. |
| Karşı PC'ye Ctrl+Alt+Del | Üst çubuktaki **Ctrl+Alt+Del gönder**. Önce karşı PC'de **Ayarlar → Bu PC'ye erişim → Uzaktan Ctrl+Alt+Del** açılmalıdır (varsayılan kapalı). |

**Win+L ve Ctrl+Alt+Del her zaman önünüzdeki PC'de çalışır:** Windows bu ikisini hiçbir uygulamaya bırakmaz. Karşı PC için üst çubuktaki düğmeleri kullanın.

Başka bir pencereye geçince, bağlantı kopunca ya da parola penceresi açılınca klavye kendiliğinden size döner; sürdürmek için görüntüye yeniden tıklayın.

## 6. Güncelleme

### Uygulamanın içinden (6.0.0'dan beri)
Yeni bir sürüm yayımlanınca **Cihazlar** sayfasının başında **Yeni sürüm hazır** kartı çıkar. **Kur**'a dokunun:
- **PC:** Windows yönetici onayı sorar. Uygulama kapanır, bitince yeniden açılır; bağlantılar bir dakika kadar kesilir.
- **Telefon:** ilk seferde yükleme izni istenir, sonra Android kurma onayını sorar.

Dosya, imzası ve özeti tutmazsa kurulmaz. Her cihaz kendini günceller; başka bir cihazı uzaktan güncelleyemezsiniz. Elle bakmak ya da günlük denetimi kapatmak için: **Ayarlar → Hakkında → Güncelleme**. "Henüz yayımlanmış bir sürüm yok" yazısı hata değildir: GitHub'da sürüm açılmamıştır.

### Elle
- **PC:** Yeni `RemoteControl-Setup-<sürüm>.exe`'yi eskisinin üzerine kurun. Servis durdurulup yenisi kurulur; eşleşmeler ve ayarlar korunur. Açık masaüstü uygulaması kurulum sırasında kapatılır.
- **Telefon:** Yeni APK'yı eskisinin üzerine kurun. Aynı imza anahtarıyla imzalı olduğu sürece eşleşmeler korunur.
- İki tarafı **aynı sürümde** tutun. "Uygulamaları aynı sürüme güncelleyin" uyarısı görürseniz bir taraf eski kalmıştır.

## 7. Kaldırma

- **PC:** **Ayarlar → Uygulamalar → Yüklü uygulamalar → Remote Control → Kaldır.** Servis ve güvenlik duvarı kuralı kaldırılır; Defender istisnası eklendiyse o da silinir. Oyun kolu sürücüsünü kurduysanız **USBip** listede ayrıca durur, oradan kaldırın. Kaldırıcı, eşleşmeleri ve PC kimliğini tutan `C:\ProgramData\RemoteControl` klasörünün silinip silinmeyeceğini sorar (varsayılan: **koru**). Korursanız yeniden kurduğunuzda eşleşmeler geri gelir; silerseniz tüm cihazları yeniden eşleştirmeniz gerekir.
- **Telefon:** Uygulamayı Android'den kaldırın. Telefonun eşleşmeleri ve kimliği silinir; PC'deki eşleşmeyi de **Ayarlar → Bu PC'ye erişim** bölümünden **İptal et** ile kaldırın.

## 8. Sorun giderme

| Belirti | Ne yapılmalı |
|---|---|
| "Cihaza ulaşılamadı" | Cihaz açık mı, aynı ağda ya da VPN'de mi? PC'de servis çalışıyor mu (aşağıya bakın)? Ağ profili **Özel** mi? Telefonda ajan açık mı? |
| Evde cihaz listede görünmüyor | Otomatik bulma bazı modemlerde çalışmaz: **Cihaz ekle**'de IP ve `47800` portuyla ekleyin. |
| "Cihazın kimliği değişti" | PC ya da telefon yeniden kuruldu ve veriler silindi (ya da ağda araya giren biri var). Güvendiğiniz bir ağdaysanız cihazı listeden kaldırıp yeniden eşleştirin. |
| "Cihaz bu kumandayı artık tanımıyor" | Karşı taraf eşleşmeyi iptal etmiş: yeniden eşleştirin. |
| PC'de "Arka plan servisine bağlanılamadı" | PC'yi yeniden başlatın; düzelmezse kurulum paketini yeniden çalıştırın. |
| PC ekranı siyah / yayın başlamıyor | PC kilit ekranındaysa ya da yönetici penceresi açıksa **Yönetici olarak bağlan** gerekir (Windows parolası ya da PC'de onay). Bilgisayarın ekranı uyuduysa yayın onu kendiliğinden uyandırır (1.15.3); görüntü birkaç saniye sonra gelir. |
| "PC göstergeyi gizlemeye izin vermiyor" | **Göstergeyle başlat**'a basın. Göstergesiz bağlanmak için bilgisayarda **Ayarlar → Bu PC'ye erişim → Yönetici bağlantısında göstergeyi gizleme**'yi açın. |
| Yönetici Modu açıkken bilgisayarda "Ekranınız uzaktan izleniyor — telefon" yazıyor | Yazıyı Yönetici Modu tek başına kapatmaz; yukarıdaki izin de gerekir. İzin açıkken **Yönetici olarak bağlan** seçili gelir (5.4.1). Sesli ve görüntülü görüşmede yazı hep görünür. |
| Karşı PC'de "Ctrl+Alt+Del gönder" çalışmıyor | Karşı PC'de **Ayarlar → Bu PC'ye erişim → Uzaktan Ctrl+Alt+Del** açık mı, sürümü 0.8.0 ya da üstü mü? |
| Telefon ekranı yayını başlamıyor | Telefonda ekran kaydı onayını verin ya da **Ekran paylaşımını açık tut** seçeneğini açın. |
| Ekran kapanınca telefona bağlanılamıyor | **İzinler**'de **Pil kısıtlamasından muaf** iznini verin. |

**Servis çalışıyor mu?** Yönetici olmayan bir komut isteminde:
```
sc query RemoteControlAgent
```
`STATE : 4 RUNNING` görmelisiniz. Değilse: `services.msc` → **Remote Control Agent** → Başlat.

**Loglar (PC):**

| Dosya | İçerik |
|---|---|
| `C:\ProgramData\RemoteControl\logs\service.log` | Arka plan servisi: bağlantılar, eşleştirme, dosya işlemleri |
| `C:\ProgramData\RemoteControl\logs\screen.log` | Ekran yayını ve fare/klavye girişi |
| `%LOCALAPPDATA%\RemoteControl\session.log` | Oturum yardımcısı (kullanıcı oturumundaki işler) |

İlk iki dosyayı tek zip'te toplamak için: **Ayarlar → Hakkında → Dışa aktar** (Windows yönetici onayı ister; bu PC'deki bir klasör seçin). `session.log` zip'e girmez, gerekirse ayrıca ekleyin. Paylaşmadan önce göz atın (cihaz adları, IP adresleri, Windows kullanıcı adı ve aktarılan, silinen ya da adı değişen dosyaların tam yollarını içerir).

## 9. APK imza anahtarı (geliştirici)

Sürüm APK'sı repo dışında tutulan kendi anahtarınızla imzalanır (ADR-0033). Android, bir uygulamanın güncellemesini **yalnız aynı anahtarla** imzalıysa kabul eder.

1. Anahtarı bir kez oluşturun (şifreleri siz belirlersiniz):
   ```
   mkdir %USERPROFILE%\.rc-keys
   "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -genkeypair -keystore %USERPROFILE%\.rc-keys\rc-release.jks -alias rc-release -keyalg RSA -keysize 4096 -validity 10000
   ```
2. `mobile-app\android\key.properties.example` dosyasını `mobile-app\android\key.properties` adıyla kopyalayıp şifreleri yazın. Bu dosya git'e girmez.
3. Derleme: `mobile-app` klasöründe `flutter build apk --release`. `key.properties` yoksa derleme "Sürüm APK'sı imzalanamıyor" hatasıyla durur.
4. **Yedek:** `rc-release.jks` dosyasını ve şifreleri ikinci bir yerde saklayın (parola yöneticisi + harici disk). Anahtar kaybolursa telefondaki uygulama güncellenemez: kaldırıp yeniden kurmak ve tüm eşleşmeleri baştan yapmak gerekir.

### Sürüm yayımlama
Uygulamaların kendini güncelleyebilmesi için iki dosya da aynı `key.properties` ile derlenmiş olmalıdır.

1. `installer\release-notes.tr.txt` ve `release-notes.en.txt` dosyalarına yenilikleri yazın.
2. Kök klasörde `.\installer\release.ps1` çalıştırın. `installer\dist\release-<sürüm>\` klasöründe kurulum paketi, APK ve imzalı `update.json` oluşur. Betik hiçbir şey yüklemez.
3. GitHub'da `v<sürüm>` etiketli bir sürüm açıp **üç dosyayı da** ekleyin. Sürümü taslak ya da ön sürüm bırakırsanız uygulamalar görmez.

## 10. Arayüz ve Ayarlar

Uygulama **Cihazlar** ile açılır. Bir cihaz seçince **Genel bakış** gelir: Ekran, Uygulamalar, Dosyalar, Ses ve Güç kutulardadır; kutuya dokununca o bölüm açılır. **Uygulamalar**'ın üstündeki geçiş çalışan **İşlemler**'i gösterir. Telefon yönetirken Uygulamalar ve Güç yerine **Telefon tuşları** görünür.

**Dosyalar**'da bir dosyaya dokununca dosya önbelleğe iner ve açılır: fotoğraf ve video uygulamanın içinde, diğerleri cihazınızın varsayılan uygulamasında. Önbellekteki dosya son açılıştan 1 gün sonra silinir; saklamak için **İndir**'i kullanın. Yaptığınız değişiklikler karşı cihaza yazılmaz. Program ve betik dosyaları dokununca açılmaz, yalnız indirilebilir.

**Çalan medya:** Bilgisayarda bir şey çalarken **Ses** bölümünde ve Genel bakışta adı, sanatçısı ve kapağı görünür; çubuğu sürükleyerek ileri sararsınız. Bazı oynatıcılar süre ya da kapak bildirmez, o zaman o bölüm görünmez. Bluetooth'ta kapak gösterilmez.

**Kısayollar** bölümünde uygulama açma, medya, ses ve kilit düğmeleri tek dokunuşla çalışır. **Düzenle** ile düğme ekler ya da kaldırırsınız; düğmeler bu kumandada, cihaz başına saklanır.

- **Bilgisayarın sesi** (telefonda, Genel bakış ve Ses): bilgisayarda çalan sesi telefondan dinlersiniz. Her seferinde bilgisayarda izin sorulur; sorulmasını istemiyorsanız bilgisayarda **Ayarlar → Erişim → Sesi sormadan dinleme** seçeneğini açın. Dinleme sürdükçe bilgisayar ekranının üstünde gösterge görünür. Ses ekran kapalıyken de çalar; bildirimdeki **Durdur** ile kapatırsınız. **Ses** bölümünde gecikmeyi ve kaliteyi seçersiniz.


- **Sunum** (telefonda): slaytları telefondan geçirirsiniz. **Baştan başlat** ve **Buradan başlat** gösteriyi açar, **Ekranı karart** ve **Bitir** aynı adlı işi yapar. Üstteki sayaçta planlanan süreyi seçerseniz kalan süre yazar, süre dolunca telefon titrer. Ortadaki alana basılı tutup sürüklerseniz bilgisayarın ekranında kırmızı bir işaretçi görünür. Sunum penceresi bilgisayarda önde olmalıdır.


### Ekran kutusunda son görüntü
Yayını kapatınca cihazın **Ekran** kutusunda son görüntü silik ve saatiyle kalır (3.3.0). Canlı değildir; yayın başlatmaz. Yalnız bellekte durur: uygulama kapanınca, eşleşme kaldırılınca ve ayar kapatılınca silinir.

- Yönetici penceresi, onay ekranı ya da kilit ekranı görünen yayından ve Yönetici Modu açıkken yapılan yayından görüntü alınmaz.
- Kapatma: **Ayarlar → Ekran ve kontrol → Ekran kutusunda son görüntü**.

### Dosya arama ve klasör indirme

**Dosyalar**'daki büyüteç, açık olan klasörün içinde arar; klasör seçmeden basarsanız bütün bilgisayarda arar. Adın bir parçasını yazmanız yeterlidir: `rapor 2026` iki sözcüğü de içeren adları, `*.pdf` PDF'leri bulur. Dosyaların içindeki yazılar aranmaz. Arama en çok 20 saniye sürer ve en çok 500 sonuç gösterir; sınıra ulaşırsa bunu yazar, o zaman bir klasöre girip orada arayın. Arama yalnız Windows bilgisayarlarda ve karşı tarafta 2.0.0 ya da sonrası varsa görünür.

Bir klasörü indirmek için yanındaki menüden **Klasörü indir**'i seçin. Alt klasörleriyle birlikte indirme yerinizde yeni bir klasöre iner (telefonda `İndirilenler/RemoteControl`). Aktarımlar'da tek satırdır; bağlantı koparsa ya da duraklatırsanız kaldığı yerden sürer. Uygulamayı tamamen kapatırsanız satır kaybolur ve yeniden indirmek gerekir. Okunamayan dosyalar ve kısayol klasörleri atlanır, sayısı satırda yazar. Boş klasörler oluşturulmaz. Gizli dosyalar yalnız **Gizli dosyaları göster** açıksa iner. Bir seferde en çok 10.000 dosya iner; tek bir klasörün içinde binlerce öğe varsa (yaklaşık 6.500'den fazla) o klasör indirilemez ve nedeni yazar.

### Fotoğraf yedeği

Telefonda bilgisayarı açıp **Fotoğraf yedeği** bölümüne girin ve fotoğraflara izin verin. **Yedeklenmeyenleri yedekle** hepsini, fotoğraflara dokunup seçerseniz yalnız seçtiklerinizi kopyalar. Fotoğraflar bilgisayarda `Resimler\Telefon yedeği` içinde aylara ayrılır; klasörü **Değiştir** ile seçebilirsiniz. Hiçbir fotoğraf silinmez.

Aynı bölümdeki **Ev ağında kendiliğinden yedekle**, evdeyken açıldığında bundan sonra çekilen fotoğrafları siz bir şey yapmadan kopyalar. Evden uzaktayken ve mobil veriyle çalışmaz.

**Videolar da yedeklensin** videoları da ekler. Yedek yarım kaldıysa **sürdür** düğmesi kaldığı yerden devam eder. **Yedekleme geçmişi** neyin ne zaman, hangi klasöre kopyalandığını gösterir.

### Klasör eşitleme
Telefonda bilgisayarı açıp **Klasör eşitleme** → **Klasör ekle** deyin; önce telefondaki, sonra bilgisayardaki klasörü seçin. Bundan sonra birinde eklenen, değişen ya da silinen dosya ötekine de geçer.

- **Şimdi eşitle** hemen çalışır. **Ev ağında kendiliğinden eşitle** açıkken telefon evdeki Wi-Fi'dayken kendisi yapar.
- Silinen dosyalar ve değişenlerin eski hâli, klasörün içindeki **Silinenler (Remote Control)** klasöründe 30 gün durur. Geri almak için dosyayı oradan eski yerine taşıyın.
- Bir dosya iki yanda da değişmişse ikisi de kalır; telefondakinin adında "telefondaki" yazar.
- Çok sayıda dosya birden silinmiş görünürse eşitleme durur ve sorar.
- **Eşitlemeyi kaldır** dosyalara dokunmaz.

### Ekran kaydı
Bir cihazın ekranını izlerken üst çubuktaki **Ekranı kaydet** düğmesine basın; kırmızı süre göründüğü sürece kayıt alınır. Yeniden basınca video kaydedilir: bilgisayarda İndirilenler'e, telefonda `Download/RemoteControl` klasörüne.

- Kaydedilen cihazda "Ekranınız KAYDEDİLİYOR" yazar; bu yazı gizlenemez.
- Kayıtta ses yoktur.
- Yayın kapanır ya da bağlantı koparsa o ana kadarki kayıt saklanır.
- Kayıt sırasında monitör ya da kalite değişir, telefon dönerse video birden çok dosya olur.

### Bilgisayar uyarıları

Telefonda **Ayarlar → Cihazlar** altında bilgisayarı seçip **Telefona gelen uyarılar** bölümünden **Disk dolunca** ve **Pil azalınca** seçeneklerini ayrı ayrı açabilirsiniz. Açıkken telefonda sessiz bir **Bilgisayar uyarıları açık** bildirimi durur; uygulama kapalı olsa da uyarılar gelir.

Uzun süren bir iş için **Uygulamalar → İşlemler** listesinde işlemin yanındaki zile dokunun; bitince telefonunuza bildirim gelir.

### Bildirime bilgisayardan yanıt

Telefonda **Ayarlar → Erişim → Bilgisayardan yanıt** açıkken, bilgisayardaki **Bildirimler** sayfasında mesaj bildirimlerinin altında yanıt düğmesi çıkar. Yazdığınızı telefondaki mesaj uygulaması gönderir.

Aynı ayar açıkken "Okundu olarak işaretle", "Arşivle" gibi diğer bildirim düğmelerine de bilgisayardan basabilirsiniz.

### Paylaş menüsünden dosya gönderme

Telefonda bir dosyayı ya da fotoğrafı paylaşırken **Bilgisayara gönder**'i, sonra bilgisayarı seçin. Dosya bilgisayarın İndirilenler klasörüne gider; pencereyi kapatsanız da gönderme sürer.

Birden çok dosyayı birlikte de gönderebilirsiniz. Son gönderdiğiniz bilgisayar listenin başında durur.

### Panoda görsel

Cihazın **Pano** kutusundaki görsel anahtarını açınca bilgisayarda kopyaladığınız görsel ve ekran alıntıları telefonun panosuna da gelir. Telefondaki uygulama kapalıyken de gelmesi için aynı anahtarı bilgisayardaki uygulamada telefonunuz için açın.

Telefonda kopyaladığınız görsel de uygulama açıkken ya da açtığınız anda bilgisayarın panosuna gider.

### Ana ekran kısayolları

Uygulamayı açmadan bilgisayarı kilitleyebilir, sesini kapatıp açabilir ve fare ekranına geçebilirsiniz.

1. Telefonda **Ayarlar → Cihazlar** altında bilgisayarı seçip **Kısayollar bu bilgisayarı yönetsin** anahtarını açın.
2. Ana ekranda boş bir yere basılı tutup **Widget'lar**dan **Bilgisayar kısayolları**nı ekleyin.
3. Hızlı ayarlar panelini düzenleyip **PC'yi kilitle**, **PC sesi**, **PC faresi** ve **Çocuk kullanıyor** (5.6.2) düğmelerinden istediklerinizi ekleyin.

Telefon kilitliyken düğmeler önce kilidi açtırır. Bilgisayara ulaşılamazsa en çok 8 saniye içinde yazar. Telefon Wi-Fi'de değilken Bluetooth'la eşli bilgisayar da denenir. Bilgisayardaki uygulamanın eski sürümüyle de çalışır.

### Sesli komut

Telefonda **Cihazlar** sayfasının ya da bir cihazın üstündeki mikrofona dokunup söyleyin. İlk seferde mikrofon izni sorulur.

| Söyleyin | Ne olur |
|---|---|
| "Bilgisayarı kilitle" | Kilitler |
| "Bilgisayarı kapat", "yeniden başlat", "uyut", "oturumu kapat" | Önce sorar; kapatma ve yeniden başlatma 30 saniye bekler |
| "Kapatmayı iptal et" | Bekleyen kapatmayı durdurur |
| "Sesi aç", "sesi kıs", "sesi yüzde 30 yap", "sessize al" | Sesi ayarlar |
| "Müziği durdur", "müzik çal", "sonraki şarkı", "önceki şarkı" | Çalanı yönetir |
| "Spotify'ı aç" | Bilgisayardaki uygulamayı açar |
| "Telefonumu bul" | Eşleşmiş telefonu çaldırır |
| "Ekranı göster" | Ekran bölümünü açar |

- İngilizce karşılıkları da çalışır ("Lock the computer"). Dinleme dili, uygulamanın dilidir.
- Birden çok cihazınız varsa adını söyleyin: "Salon PC'yi kilitle". Söylemezseniz açık olan, yoksa son kullandığınız cihaz seçilir; belli değilse sorulur.
- Uygulama kendiliğinden dinlemez; yalnız mikrofona dokununca, bir cümle boyunca dinler.
- Sesi yazıya telefonunuzun konuşma tanıması çevirir. Telefonda çevrimdışı dil paketi yoksa ses, telefonun konuşma hizmetine (çoğunlukla Google) gidebilir. Paketi telefonun ayarlarında konuşma tanıma dillerinden indirebilirsiniz.

### Telefonumu bul

Telefondaki uygulamada **Ayarlar → Bu telefona erişim → Telefonumu bul** anahtarını bir kez açın. Sonra bilgisayarda telefonun Genel bakış sayfasındaki **Çaldır** düğmesi, telefon sessizdeyken de onu yüksek sesle çaldırır. Kilidi açınca susar. Telefon ağda ve uzaktan kontrol açık olmalıdır.

### Otomasyonlar

Bilgisayardaki uygulamada **Ayarlar → Bu PC'ye erişim → Otomasyonlar → Ekle** ile hazır kural seçilir; örneğin "telefon 5 dakikadır ağda yoksa bilgisayarı kilitle". Telefonun bu bilgisayara evdeki Wi-Fi'den bir kez bağlanmış olması yeterlidir. Telefonun Wi-Fi'si kapanırsa da ağdan çıkmış sayılır.

Saat ve pil kuralları da vardır: "her gün 23.30'da bilgisayarı kapat", "pil %20'ye inince uyut". Kapatma iki dakika önceden haber verir; aynı yerden ya da telefondan iptal edilir.

**Kural geçmişi** son çalışan kuralları ve yapılamayanların nedenini gösterir. Telefona da haber gelsin isterseniz telefonda bilgisayarın ayarlarındaki uyarılardan **Otomasyon çalışınca** anahtarını açın.

- **Cihazlar listesinde** her bilgisayarın altında ona şu an nasıl ulaşıldığı yazar: **Wi-Fi ile bağlı**, **Wi-Fi** (ulaşılıyor), **Wi-Fi'de yok, Bluetooth'la eşli** ya da **Ulaşılamıyor**.
- **Telefonda:** sol üstteki menü düğmesi cihazın bölümlerini ve diğer cihazları tam ekran açar. Yeniden düğmeye basmak, sola kaydırmak ya da geri tuşu menüyü kapatır.
- **Telefonda ekran yayınında:** tam ekrandayken geri hareketi yalnız tam ekrandan çıkar, sonraki geri yayını kapatır. Alttaki kısayol tuşlarını (Ctrl, Esc, F1…) üst çubuktaki düğmeyle gizleyebilirsiniz; seçiminiz hatırlanır.
- **PC'de:** yan menü, üstündeki düğmeyle ya da **Ctrl+B** ile kapanıp açılır; durumu hatırlanır.

**Ayarlar** bölümleri:

| Bölüm | Neler var |
|---|---|
| Görünüm | Dil: Türkçe ya da English (telefonun ve Windows'un dilinden bağımsız, her cihazda ayrı; Windows'ta karartma ve onay pencereleri de bu dili kullanır); Sistem, Aydınlık ya da Karanlık mod; beş tema: Klasik, Grafit, Gece, Orman, Kehribar |
| Uygulama | Bu kumandanın adı, açılış sayfası, dosya sıralaması; PC'de indirme klasörü |
| Bağlantı | Otomatik yeniden bağlanma, ağda cihaz arama, bu cihazın adresi ve portu; telefonda mobil veri uyarısı |
| Ekran ve kontrol | Varsayılan kalite, telefonda dokunma şekli ve kısayol tuşları, tam ekran başlatma, yayın bilgisi |
| Cihazlar | Eşleşmiş her cihaz için ad, adresler, kalite, gizli dosyalar ve cihazı kaldırma |
| Bu PC'ye erişim / Bu telefona erişim | Bu cihazı yönetebilen kumandalar ve izinleri. Yalnız cihazın kendisinden değiştirilir |
| Hakkında | Sürüm, yardım, lisanslar; PC'de hizmet durumu ve günlükleri dışa aktarma |

**Mobil veri:** telefon ölçülü bir ağdayken aktarım başlatırsanız önce sorulur. Aktarım sürerken Wi-Fi'den mobil veriye geçilirse aktarım birkaç saniye içinde bekletilir; Wi-Fi'ye dönünce sürer.

### Telefonu kamera olarak kullanma

1. Bilgisayarda telefonu açıp **Kamera** sayfasına geçin.
2. Telefonda **Bu cihaz → Telefonu kamera yap**'ı açın, bilgisayarı seçip **Kamerayı başlat**'a basın. İlk seferde kamera izni istenir.
3. Görüntü bilgisayardaki sayfada açılır. Ön/arka kamerayı ve çözünürlüğü oradan değiştirebilirsiniz.

Kamerayı yalnız telefondan başlatabilirsiniz; bilgisayar kendi başına açamaz. Açıkken telefonda bildirim durur. Bildirimden, telefondan ya da bilgisayardan durdurabilirsiniz; bağlantı kopunca da kapanır. Ses gönderilmez.

**Zoom, Teams ve tarayıcıda kullanmak için** (Windows 11) aynı sayfada **Bütün uygulamalarda kullan**'ı açın, görüşme uygulamasında **Remote Control Kamera**'yı seçin. Kamera, telefonun görüntüsü açık olduğu sürece listede kalır. Windows 10'da görüntü yalnız Remote Control'ün içinde açılır.

### Yönetici Modu
Bilgisayarın korunan işlemleri Yönetici Modu ister (3.0.0): **Bu PC'ye erişim** ayarları, eşleşme ekleme ve kaldırma, otomasyonlar ve canlı ekranda yönetici pencereleri. Ses, dosya, uygulama ve güç işlemleri istemez.

- **Açma:** korunan bir işleme basınca parola penceresi kendiliğinden açılır. Önceden açmak için **Ayarlar → Cihazlar → bilgisayar → Yönetici Modu** (cihaz sayfasının sağ üstündeki ayar simgesi de oraya götürür), bilgisayarın kendi uygulamasında **Ayarlar → Bu PC'ye erişim → Yönetici Modu** (5.5.0).
- **Açık olduğunu görme:** cihaz sayfasının üstünde yalnız açıkken bir kalkan simgesi görünür; dokununca kalan süreye ve kapatma anahtarına gider. Sıkı modda, kapalıyken aynı yerde parolayı açan kilit simgesi durur.
- **Parola:** bilgisayarda oturumu açık kullanıcının Windows parolası. Saklanmaz. 5 yanlıştan sonra o cihaz 5 dakika kilitlenir.
- **Süre sınırı varsa** bir Windows yönetici hesabının adı da sorulur ([Dijital denge](#dijital-denge)).
- **Süre:** 10 dakika işlem yapmazsanız kapanır. **Yönetici Modu süresi** ile 5 – 60 dakika seçilir. Süre canlı ekranda dolarsa yayın sürer, yönetici pencereleri kapanır.
- **PIN ya da parolasız hesap:** PIN parola yerine geçmez. Yönetici komut isteminde aşağıdakileri çalıştırın; onay bilgisayarın ekranında sorulur:

```
"C:\Program Files\RemoteControl\rc-service.exe" approval prompt
sc stop RemoteControlAgent
sc start RemoteControlAgent
```

Hizmet yeniden başlayınca, uygulama kapanınca ya da telefon 60 saniyeden uzun kopunca Yönetici Modu kapanır.

### Bilgisayarın ayarlarını uzaktan değiştirme
**Ayarlar → Cihazlar → bilgisayar → Bilgisayarın ayarları** (3.2.0). Pano paylaşımı, Bluetooth ve Yönetici Modu süresi değişir. Yönetici Modu açıkken eşleşmiş cihazlar ve otomasyonlar da görünür.

- Bluetooth ile bağlıyken Bluetooth'u kapatırsanız bağlantı kesilir.
- Kendi telefonunuzun eşleşmesini kaldırırsanız bilgisayar telefondan da silinir.
- Yeni eşleştirme, göstergeyi gizleme, sesi sormadan dinleme, Ctrl+Alt+Del, onay yöntemi ve sıkı mod yalnız bilgisayardan değişir.

### Sıkı mod
**Ayarlar → Bu PC'ye erişim → Gelişmiş izinler → Sıkı mod** (3.2.0, kapalı gelir). Açıkken uzaktan yapılan her işlem Yönetici Modu ister. Parolasız yalnız durum görüntüleme ve yayını bitirme çalışır. Yönetici Modu kapanınca canlı ekran, oyun kolu ve dosya aktarımı da biter. Ana ekran kısayolları ve otomatik fotoğraf yedekleme de bu sürede çalışmaz.

### Mesajlar
Telefon ile bilgisayar başındaki kişi, ekran yayını açmadan yazışır (3.5.0).

- **Telefonda:** bilgisayarı açıp **Mesajlar**.
- **Bilgisayarda:** **Bu cihaz → Mesajlar**, sonra cihazı seçin. Enter gönderir, Shift+Enter satır açar.
- Yalnız düz metin gider, en çok 4000 karakter. Mesajlar bilgisayarda 30 gün durur. Eşleşme kaldırılınca silinir.
- Karşıdaki uygulama kapalıysa mesaj bilgisayarda bekler ve uygulama açılınca görünür. Bağlantı yokken yazdığınız "Gönderilmeyi bekliyor" yazar ve bağlanınca kendiliğinden gider.
- **Bildirim (3.6.0):** bilgisayarda mesaj gelince saat yanında bildirim çıkar; tıklayınca konuşma açılır, sağ tık bildirimi kaldırır. Telefonda konuşma sayfasındaki **Bildirimleri aç**'a ya da bilgisayarın ayarlarındaki **Mesaj gelince** anahtarına basın. Mesaj okununca bildirim kalkar.
- Bilgisayar kilitliyken bildirimde metin görünmez. Sıkı mod açıkken telefondaki bildirimde de görünmez.
- **Ekran** sayfasındaki **Önce mesaj gönder** konuşmayı yayından önce açar. Yayın sürerken üst çubuktaki **Mesajlar** düğmesi konuşmayı görüntünün yanında gösterir.
- Bir telefon başka telefonun konuşmasını göremez. Bilgisayardaki uygulamayı açabilen herkes ise bütün konuşmaları görür.

### Görüşme
Telefondan, bilgisayar başındaki kişiyle sesli (4.0.0) ve görüntülü (4.1.0) konuşursunuz. Yönetici Modu ve aynı Wi-Fi ağı gerekir.

1. Telefonda bilgisayarı açıp **Görüşme**'ye girin.
2. **Ses al** bilgisayarın mikrofonunu açar, **Ses gönder** sizinkini. **Görüntü al** ve **Görüntü gönder** aynısını kameralar için yapar; kapalı gelirler.
3. **Görüşme iste**'ye basın. Bilgisayardaki kişi 60 saniye içinde kabul etmezse görüşme başlamaz.

- **Bilgisayarda** pencere kimin ne istediğini yazar; ses ve görüntü ayrı sorulur, biri reddedilebilir. Kabul edince ekranın üstünde **Mikrofon açık** ya da **Kamera açık** göstergesi ve **Bitir** düğmesi çıkar; gizlenemez. Uygulama kapalıysa kendiliğinden açılır.
- İki taraf da mikrofonları ve kameraları tek tek kapatabilir. Kapatılan kendiliğinden açılmaz; yeniden eklenir.
- **Görüşme sırasında ekleme (4.2.0):** telefonda **Ses al**, **Görüntü al** gibi düğmelere basın. Bilgisayardaki kişiye yeniden sorulur; reddederse görüşme olduğu gibi sürer.
- **Ekranla birlikte (4.2.0):** görüşürken **Ekran**'ı açabilir, canlı ekrandayken üst çubuktaki **Görüşme** düğmesinden görüşme başlatabilirsiniz. Süren görüşme küçük bir kutuda durur, sürüklenir. Biri kapanınca öteki sürer. Kabul penceresi canlı ekranda görünür ama yalnız bilgisayardan yanıtlanır.
- Telefonda **Ön / arka kamera** kamerayı çevirir. Bilgisayarda birden çok kamera varsa **Kamera seç** görünür.
- Kamera açılamazsa ses sürer ve nedeni yazılır. **Telefonu kamera yap** açıkken görüntü gönderilemez; önce onu durdurun.
- Ses ve görüntü kaydedilmez. Bilgisayar kilitliyken görüşme başlamaz, kilitlenince biter.
- Reddedilen istekten sonra 30 saniye beklenir.
- Bilgisayarın sesini dinliyorsanız görüşme boyunca susar.
- Telefonda ekran kapalıyken görüşme sürer; bildirimden bitirebilirsiniz.

### Dijital denge
Bilgisayarda her Windows hesabının bugün ne kadar kullanıldığını gösterir ve günlük sınır koyar (5.0.0). Telefonda ve başka bilgisayarda cihazın **Dijital denge** bölümünde, bilgisayarın kendisinde **Ayarlar → Bu PC'ye erişim → Dijital denge**'dedir.

- **Ne sayılır:** oturum açık ve kilitsizken geçen süre. 5 dakika dokunulmaz ve ses çalmazsa sayaç durur; film izlerken durmaz. Önde duran uygulamaların adı ve süresi de kaydedilir; pencere başlıkları kaydedilmez.
- **Sınır koyma:** hesabın altında **Sınır koy**'a basın, süreyi ve süre dolunca ne olacağını seçin: **Yalnız uyar**, **Kilitle**, **Karart** ya da **Uyut** (son ikisi 5.2.0). Yönetici Modu gerekir.
- **Uygulamaya sınır** (5.1.0): hesabın **uygulamalar** kutusunda bugün kullanılanlar süreleriyle görünür. Birine dokunun ya da **Seç** ile listeden alın. Süre yalnız uygulama öndeyken sayılır, ekran da yalnız o öndeyken kilitlenir. Kilidi açtıktan sonra uygulamayı kapatmak için 60 saniye vardır.
- **Uyarılar:** 10 dakika ve 1 dakika kala, bir de süre dolunca bilgisayarda küçük bir pencere çıkar. **Kilitle** seçiliyse 60 saniye sonra ekran kilitlenir. Kilit açılırsa 60 saniye sonra yine kilitlenir. Açık programlar kapanmaz, bilgisayar her zaman kapatılabilir.
- **Kullanım saatleri** (5.4.0): **Kullanım saati yok** satırındaki **Ekle** ile günleri ve saatleri seçin; bilgisayar o günlerde yalnız bu saatlerde kullanılır. Seçmediğiniz gün serbesttir. Bitiş başlangıçtan erkense ertesi gündür (22:00–01:00). Günlük sınır bu saatlerin içinde de geçerlidir.
- **Uygulanmayan günler** (5.4.0): günlük sınırı düzenlerken seçtiğiniz günlerde (ör. hafta sonu) sınır uygulanmaz, kullanım yine sayılır.
- **Sınıra sayılmayan uygulama** (5.4.0): bu uygulama öndeyken süre sayılmaz ve hiçbir sınır uygulanmaz. Ödev için kullanılan bir program için uygundur; bir tarayıcıyı eklerseniz içindeki her şey sayılmaz.
- **Şu an geçerli** (5.4.0) satırı, bilgisayarda o anda hangi kuralın uygulandığını yazar. Birden çok sınır dolmuşsa eylemi en ağır olan uygulanır.
- **Ek süre** (5.3.0): bilgisayardaki kişi uyarıdaki, saat yanındaki simgenin menüsündeki ya da kararan ekrandaki **Ek süre iste** ile ister. Telefonda **Ayarlar → Cihazlar** altındaki bilgisayarda **Ek süre istenince** açıksa bildirim gelir. **Yanıtla** ile 15, 30 ya da 60 dakika verin ya da reddedin; Yönetici Modu gerekir. Süre yalnız o gün ve o sınır için eklenir. Yanıtlanmayan istek gün sonunda düşer.
- **Karart** (5.2.0): bütün ekranlar kararır, üzerinde sınır ve yeni sürenin ne zaman başlayacağı yazar. Oradan **Hesap değiştir** ya da **Bilgisayarı kapat** seçilebilir. Uygulama sınırında yalnız o uygulama öndeyken kararır; **Uygulamayı küçült** ile çıkılır. Karartılmış ekranda süre sayılmaz.
- **Uyut** (5.2.0): bilgisayar uyur. Uyandırılırsa 60 saniye sonra yeniden uyur. Uyku kapalıysa ekran kilitlenir.
- **Bugün uygulama:** sınırı yalnız bugün durdurur, yarın kendiliğinden geri gelir.
- **Ortak hesap** (5.6.1): çocuk sizin hesabınızı kullanıyorsa **Ortak hesap** anahtarını açın. Ekranı açacak parola bir kez sorulur. Süre dolunca bütün ekranlar kararır ve parola ister; doğru paroladan sonra **30 dakika**, **1 saat**, **Bugün serbest** ya da **Ben kullanıyorum** seçilir. **Ben kullanıyorum** ekran kilitlenince, bilgisayar uyuyunca ya da 30 dakika dokunulmayınca biter. **Bilgisayarı kapat** ve **Hesap değiştir** parola istemez. Bu hesapta yalnız **Yalnız uyar** ve **Karart** seçilebilir: kilidi hesabın Windows parolası zaten açar.
- **Benim sürem sayılmasın** (5.6.2): ortak hesapta süre yalnız **Şimdi çocuk kullanıyor** açıkken işler. Bilgisayarı çocuğa verirken uygulamadan, saatin yanındaki simgenin menüsünden ya da telefonun hızlı ayarlarındaki **Çocuk kullanıyor** düğmesinden açın. Açınca bilgisayarda açık kalan Yönetici Modu kapanır. Kapatmak parola ister; kararan ekranda **Ben kullanıyorum** da kapatır. Açmayı unutursanız sınırlar uygulanmaz.
- **Günlere göre süre** (5.6.3): sınır penceresinde **Hafta içi ve hafta sonu** ya da **Her güne ayrı** seçilir. **Sınır yok** denen gün serbesttir. Kullanım saatlerinde **Okul gecesi düzenini doldur** pazar – perşembe için erken, cuma ve cumartesi için geç bitiş yazar; saatleri değiştirebilirsiniz.
- **Tatiller** (5.6.3): sayfanın altından ilk ve son gün seçilir, bilgisayardaki bütün hesaplara uygulanır. Tatilde cumartesinin süresi ve saatleri geçer; tatilden önceki gün cuma, okuldan önceki son gün pazar gibidir.
- **Çocuklar** (5.6.4): **Çocuk ekle** ile her çocuğa bir profil açılır; süresi, sınırları ve kullanımı ayrıdır. Hesabın kutusundaki **Hesabı kullanan çocuk** satırından profil seçilir. Ortak hesapta **Şimdi çocuk kullanıyor** açılırken kimin kullandığı sorulur; başka çocuğa geçmek Yönetici Modu ister. Yaş aralığı seçilirse **Önerilen ayarlar** süre ve saat önerir; bunlar başlangıç içindir, siz değiştirirsiniz.
- **Sürem ve kurallarım** (5.6.5): bilgisayarda saat yanındaki simgenin menüsünden kalan süre satırına basınca açılır. Çocuk kalan süresini, kurallarını, ekranın neden karardığını ve **Ne görülüyor?** bölümünde neyin kaydedildiğini görür. Bilgisayarda herkes yalnız kendi kullanımını görür; ötekiler **Göster** ile Yönetici Modu açılınca gelir.
- **Koruma** (5.6.6): sınırın aşılabileceği açık kapıları ve kapatma adımlarını yazar: çocuğa ayrı standart hesap, Windows izninin şifre sorması, çocuğun telefonunun eşleştirilmemesi. Windows ayarlarını siz değiştirirsiniz. Hizmet 3 dakikadan uzun kapalı kalırsa ya da sınırsız yeni bir hesap açılırsa telefonunuza bildirim gelir.
- **Ara ver, Devam et, Süre ver** (5.6.7, telefonda): **Ara ver** ekranı hemen karartır, süre işlemez; siz devam ettirince ya da gece yarısı biter. **Süre ver** istek beklemeden 15, 30 ya da 60 dakika ekler. Her seferinde şifre sorulur. **Parmak iziyle onayla** açıksa parmak izi ya da ekran kilidi yeter; çocuğunuzun parmak izi telefonunuzda kayıtlıysa açmayın.
- **İzinli ve engelli uygulamalar** (5.6.8): hesabın uygulama listesinin altındadır. **Yalnız izin verdiklerim açılsın** açıkken listede olmayan uygulama öne gelince ekran kararır (küçük çocuk için); kapalıyken yalnız **Engelli** olanlar kararır (büyük çocuk için). Uygulama kapanmaz. Şifrenizle o uygulamayı 30 dakika, 1 saat ya da bugünlük açabilirsiniz. Web siteleri bundan etkilenmez.
- **Yeni uygulama izin ister** (5.6.9): aynı sayfadadır. Şu an yüklü olanlar açılır; sonradan gelen uygulama öne gelince ekran kararır. Çocuk **İzin iste** düğmesine basarsa telefonunuza bildirim gelir; **İzin ver** ya da **Engelle** ile yanıtlarsınız. Bunu çocuğun hesabı açıkken seçin ki onun uygulamaları da tanınsın.
- **Kategoriye sınır koy** (5.6.10): oyun, video, sohbet ya da ders için bütün uygulamalarda ortak bir süre. Program kategoriyi tahmin eder; yanlışsa **Uygulama kategorileri** sayfasında uygulamaya dokunup düzeltin. Tarayıcıda açılan oyunlar tarayıcıya sayılır.
- **Ödev saati** (5.6.11): seçtiğiniz gün ve saatlerde yalnız **Ders** kategorisindeki uygulamalar açılır, kalanı kararır. Ödev için tarayıcı gerekiyorsa **Uygulama kategorileri** sayfasında tarayıcıyı Ders yapın; o zaman bütün siteler açılır. **Değiştir → Bugün uygulama** ile o günü atlayabilirsiniz.
- **Haftalık özet** (5.6.12): son yedi gün, önceki haftalar, en çok kullanılan uygulamalar, kategoriler ve verdiğiniz ek süreler. Uzaktan Kontrol hizmeti kapalı kaldıysa "Kayıt eksik" yazar; o sıradaki kullanım sayılmamıştır. Çocuğunuz aynı özeti bilgisayarda kendi sayfasında görür.
- **Mola ve göz dinlendirme** (5.6.13): 20 dakikada bir uzağa bakma hatırlatması ve istediğiniz aralıkla mola. Mola yalnız hatırlatılır; **Zorunlu mola** açıksa ekran mola boyunca kararır, bir dakika önce haber verilir. Şifreniz molayı bitirir. Hatırlatmayı kendi hesabınıza da koyabilirsiniz.
- **Görevler** (5.6.14): “Kitap oku, 20 dakika” gibi görevler yazın. Çocuk bilgisayardaki sayfasında **Bitirdim** der, telefonunuza bildirim gelir; süre ancak siz onaylayınca o günün sınırına eklenir. Çocuk bildirmeden de **Onayla** diyebilirsiniz.
- **Bütün bilgisayarlarda bugün** (5.6.15): birden çok bilgisayar eşleşmişse Cihazlar sayfasında görünür; çocukların bugünkü süresini bilgisayar bilgisayar ve toplam gösterir. Toplam için çocuğun adını her bilgisayarda aynı yazın. Sınırlar ayrıdır; toplam 2 saat istiyorsanız her birine 1 saat koyun.
- **Ebeveyn parolası** (5.6.1): isteğe bağlıdır. Koymazsanız kararan ekranı Windows yönetici hesabınızın parolası açar (PIN geçmez). Koyarsanız yalnız o açar. Unutursanız **Parolayı unuttum** ile Windows yönetici parolasıyla sıfırlarsınız; telefonunuza bildirim gelir. Çocuk Windows parolanızı biliyorsa **Unutulursa yalnız telefondan sıfırlansın**'ı açın. Windows hesabınızın parolası yoksa önce ebeveyn parolası koymanız gerekir.
- **5 yanlış parolada** kararan ekran 5 dakika bekler; telefonunuzdaki Yönetici Modu bundan etkilenmez.
- **Kalan süre:** uygulama açıkken saatin yanındaki simgenin üstüne gelince görünür. Hep görünmesi için o hesapta **Windows açılınca başlat** açık olmalı.

**Sınırlanan kişinin hesabı standart hesap olmalı.** Windows yöneticisi olan kişi sayacı durdurabilir. Hesap türü **Windows Ayarları → Hesaplar → Diğer kullanıcılar**'dan değişir.

**Sınır varken Yönetici Modu değişir:** kişinin kendi parolası yetmez, bilgisayardaki bir Windows yönetici hesabının adı ve parolası sorulur. Sınır koymadan önce bu parolayı bildiğinizden emin olun; başka yönetici hesabı yoksa sınır konurken hesabı **ortak** yapmanız istenir (5.6.1).

**Saat değişirse** süre bozulmaz. Saat geri alınırsa sayaç aynı günde bekler ve **Bilgisayarın saati geri alınmış** yazar; saat doğruysa **Düzelt**'e basın. Telefonda **Bilgisayarın saati değişince** uyarısını açabilirsiniz.

### Güvenlik ağı
Seçilen siteleri bir bilgisayarda ya da Android telefonda kapatır (5.7). [Ayrı bir eklentidir](https://github.com/ismail-cankaya/network-guard) ve yalnız denetlenecek cihaza kurulur. **Cihazlar → Güvenlik ağı** (5.8.0) bütün cihazların durumunu tek yerde gösterir; bir cihaza dokununca sayfası açılır. Her cihaz kendi internetini denetler, yönetici telefon kapalıyken de kurallar çalışır.

1. Denetlenecek cihazda uygulamanın **Ayarlar**'ında erişim sayfasından **Güvenlik ağı**'nı açıp **Kur**'a basın (5.7.4). Bilgisayarda önce geri yükleme noktası oluşturun. Dosya doğrulanmadan kurulmaz; güncellemeler de burada çıkar. Elle kurma ve kaldırma: [bilgisayar](https://github.com/ismail-cankaya/network-guard/blob/feature/1.1-standalone-app/docs/windows-setup.md), [telefon](https://github.com/ismail-cankaya/network-guard/blob/feature/1.1-standalone-app/docs/android-setup.md).
2. Aynı sayfada **yönetici** olacak cihazı seçin.
   - Bilgisayarda ebeveyn parolası varsa o, yoksa bir Windows yöneticisinin parolası sorulur.
   - Telefonda önce ebeveyn parolası belirlenir ve VPN izni verilir. İnternet trafiği bir yere gönderilmez; Android site adlarını denetlemeye yalnız bu izinle olanak verir.
3. Yönetici cihazda denetlenen cihazın **Güvenlik ağı** bölümünü açın. Parola ya da (kaydettiyseniz) parmak izi ister.

- **Serbest:** hiçbir kural uygulanmaz. **Yasaklılar kapalı:** yalnız listedeki siteler kapalı. **Yalnız izinliler:** listedeki izinliler dışında her şey kapalı. **Siteler kapalı:** hepsi kapalı; uzaktan kontrol aynı ağda çalışmaya devam eder.
- Bir site, alt adresleriyle birlikte kapanır. Hazır siteler (YouTube, TikTok …) kendi içerik adreslerini de kapsar.
- **Süreli izin** bir siteyi ya da hepsini kısa süre açar ya da kapatır. **Saatler** belirli gün ve saatlerde kendiliğinden uygular (ör. uyku saati).
- **Profiller** (yalnız bilgisayar) bir hesabı ya da çocuk profilini kendi kurallarına bağlar.
- **Ortak kurallar:** bir değişikliği başka cihazlara da yollar. Ulaşılamayan cihaz için **Bekliyor** yazar, ulaşınca gönderilir.
- **Bekliyor** değişikliğin cihaza gitmediğini, **Gönderildi** kaydedildiğini, **Uygulandı** kuralın çalıştığını söyler.
- Yeni kapatılan site, açık bir sekmede bir süre daha çalışabilir.
- **Kapatılan siteler** son 24 saatte kapatılanları gösterir; açılan siteler hiçbir yere kaydedilmez.
- Kuralları yalnız yönetici ve yedeği görür ve değiştirir. Görevi **Yönetici** satırından başka bir eşli cihaza verebilirsiniz. Yönetici telefon kaybolursa yedek görevi devralır ya da cihazın başında parolayla yenisi seçilir.
- Eklenti durursa internet açık kalır. Haber almak için sayfadaki öneriyle bildirimi açın.
- **Telefonda** aynı anda tek VPN çalışır: başka bir VPN (ör. Tailscale) açılırsa Güvenlik ağı durur, o kapanınca sürer. Elle yazılmış bir **Özel DNS** kuralları aşar; sayfada uyarı çıkar.
- **Kur** ya da **Güncelle** indiremiyorsa ve kip **Siteler kapalı** ya da **Yalnız izinliler** ise önce kısa bir süreli izin verin.
- **Kendi uygulaması:** Güvenlik ağı 1.1.0'dan beri Uzaktan Kontrol olmadan, tek başına da kullanılabilir; o zaman kuralları yalnız cihazın başındaki uygulama yönetir. Buradan yönetmek için o uygulamanın **Yönetici** sayfasından telefonunuzu seçin. [Kılavuzu](https://github.com/ismail-cankaya/network-guard/blob/feature/1.1-standalone-app/docs/user-guide.md)
- **Kaldırma:** o cihazın kendi Güvenlik ağı sayfasında **Kaldır** (5.8.0). Kurallar silinir, bütün siteler açılır, Uzaktan Kontrol kurulu kalır.
- **Telefondaki parolayı unutursanız** eklentiyi kaldırıp yeniden kurun; kurallar silinir, yöneticiye haber gider.

### Telefonda çocuk modu
Telefonu çocuğa verirken yalnız seçtiğiniz uygulamalar açılır. Aramalar ve acil arama hep açıktır.

1. **Bu cihaz → Çocuk modu**'nu açın; istenirse erişilebilirlik iznini verin.
2. **İzinli uygulamalar**'ı seçin, **Çocuk modu parolası** belirleyin (telefonun ekran kilidinden farklı). İsterseniz **Süre** seçin; yalnız ekran açıkken işler.
3. **Çocuk modunu başlat**'a dokunun. Çıkmak için **Çocuk modundan çık** ve parola.

Beş yanlış denemeden sonra beş dakika beklenir. Çocuğun parmak izi telefonda kayıtlıysa **Parmak iziyle de çıkılsın**'ı açmayın.

**Kesin bir kilit değildir:** telefon güvenli modda açılırsa çalışmaz. Parolayı unutursanız da yol budur: güvenli modda açın, Android ayarlarından Uzaktan Kontrol'ün erişilebilirlik iznini kapatın, yeniden başlatın. Sonra uygulamada **Çocuk modu parolası**'na dokunup yenisini belirleyin; mod da kapanır. Yeni parola koymadan izni açarsanız mod kaldığı yerden sürer.

### Denetim günlüğü
Yönetici Modu isteyen her işlemi ve parola denemelerini gösterir: ne zaman, hangi cihaz, hangi işlem, sonuç (3.1.0). Parola, mesaj metni ve pencere başlığı yazılmaz.

- **Açma:** Yönetici Modu anahtarının hemen altında: **Ayarlar → Cihazlar → bilgisayar**, bilgisayarın kendi uygulamasında **Ayarlar → Bu PC'ye erişim** (5.5.0). Yönetici Modu kapalıysa parola sorulur.
- **Süzme:** cihaz, sonuç ve tarih.
- **Doğrulama:** sayfa açılınca günlük baştan sona denetlenir. Değiştirilen ya da silinen kayıt en üstte yazılır. Telefon son kaydın özetini saklar; günlük bilgisayarda silinip yeniden oluşturulursa bunu da gösterir.
- Kayıtlar 180 gün saklanır. Süresi dolanların silinmesi uyarı vermez.
- **Günlüğü bilerek sıfırladım:** programı kaldırıp yeniden kurduysanız uyarıyı bununla kapatın.

## 11. Uygulamalar (Windows PC)

**Uygulamalar** iki kısımdır:

- **Açık:** PC'deki pencereler. Dokununca o pencere öne gelir; telefonda çıkan bildirimdeki **Ekranı aç** ile ekrana geçersiniz. Çarpı, pencerenin kendi çarpısıyla aynıdır: program "kaydedilsin mi?" diye sorarsa pencere açık kalır ve soruyu PC'de (ya da Ekran'dan) yanıtlarsınız.
- **Tüm uygulamalar:** Başlat menüsündeki ve Microsoft Store'daki uygulamalar ile Steam ve Epic oyunları. Dokununca PC'de açılır. İlk açılışta PC birkaç saniye tarayabilir; yeni yüklediğiniz uygulama görünmüyorsa **Yenile**'ye basın.

Yıldızladığınız uygulamalar **Sabitlenenler**'de ve PC'deki Genel bakış kutusunda çıkar (cihaz başına en çok 24; yalnız o kumandada saklanır).

**Canlı ekrandayken** üst çubuktaki **Uygulamalar** düğmesi aynı listeyi yayını kesmeden açar (3.4.0): yatay ekranda ve bilgisayarda sağda, dik ekranda altta. Dik ekranda bir uygulama seçince panel kapanır. Geri hareketi önce paneli, sonra tam ekranı, sonra yayını kapatır.

- Bölüm görünmüyorsa PC'deki ajan eskidir, güncelleyin. Pasifse PC'de oturum açık değildir.
- Yönetici izni isteyen uygulamada Windows'un sorusu PC'de çıkar.
- Yönetici olarak çalışan pencereye geçilemeyebilir ya da pencere kapatılamayabilir; neden yazılır.
- Eşleşmiş her kumanda açık pencerelerin başlıklarını görür.

## 12. Pano

Bir cihazda kopyaladığınız metin eşleşmiş öbür cihazlara da kendiliğinden kopyalanır; öbür tarafta yapıştırmanız yeter. İlk kurulumda açıktır.

| Kopyaladığınız yer | Ne olur |
|---|---|
| Bilgisayar | Metin telefona hemen gelir; telefondaki uygulama arka planda olabilir |
| Telefon, Remote Control açıkken | Bilgisayara hemen gider |
| Telefon, başka bir uygulamada | Remote Control'ü öne getirdiğiniz anda bilgisayara gider |

Telefondaki sınırı Android koyar: panoyu yalnız ekrandaki uygulama okuyabilir.

**Bilgisayara gönder:** başka bir uygulamadan çıkmadan göndermek için metni seçin ve çıkan menüde **Bilgisayara gönder**'e basın (görünmüyorsa menünün üç noktasına bakın). Aynı seçenek **Paylaş** menüsünde de vardır. Metin bilgisayarın panosuna yazılır; orada yapıştırın. Birden çok bilgisayar eşliyse hangisi olduğu sorulur. Pano anahtarı kapalıyken de çalışır. Bazı uygulamalar seçme menüsünde yalnız kendi seçeneklerini gösterir; orada **Paylaş**'ı kullanın.

Çalışması için:

- İki tarafta da bu sürüm kurulu olmalı. Telefondaki uygulamada bilgisayar, bilgisayardaki uygulamada telefon **eşleştirilmiş** olmalı (iki yön için iki eşleştirme).
- Bilgisayardaki pencereyi kapatabilirsiniz; uygulama saatin yanında çalışmayı sürdürür. Bilgisayar açılınca başlaması için **Ayarlar → Uygulama → Windows açılınca başlat**.

Bilmeniz gerekenler:

- Yalnız düz metin aktarılır (en çok 128 KB). Resim, dosya ve yazı biçimi aktarılmaz.
- **Parolalar:** parola yöneticisi gibi bir uygulama metni gizli işaretlediyse aktarılmaz. İşaret koymayan bir uygulamadan kopyalanan parola ayırt edilemez ve **öbür cihazlara gider**.
- Bağlantı sonradan kurulursa iki cihazdan hangisinde en son kopyaladıysanız o aktarılır; 5 dakikadan eski metin aktarılmaz.
- **Bir cihazla kapatmak için** o cihazın **Genel bakış** sayfasındaki **Pano** anahtarını kapatın. Aynı kutuda son aktarımın saati ve sonucu yazar; metnin kendisi hiçbir yerde gösterilmez ve günlüğe yazılmaz.
- **Bütün cihazlara kapatmak için** o cihazda **Ayarlar → Bu PC'ye / telefona erişim → Pano paylaşımı**'nı kapatın.
- Pano kutusu görünmüyorsa karşı cihazdaki uygulama eski sürümdür; güncelleyin.

## 13. Telefon bildirimleri (Windows PC)

Android telefonunuzun bildirimlerini PC'de Windows uyarısı olarak görebilirsiniz. İki tarafta da kapalı gelir.

1. **Telefonda:** **Ayarlar → Bu telefona erişim → Bildirim paylaşımı**'nı açın. "Android bildirim erişimi gerekli" satırındaki **Ver**'e basıp açılan ekranda Uzaktan Kontrol'e izin verin. Android "Kısıtlanmış ayar" derse uygulama bilgisi ekranındaki üç nokta menüsünden kısıtlı ayarlara izin verip yeniden deneyin.
2. **PC'de:** telefonu açın, **Bildirimler** bölümünde **Bildirimleri bu PC'de göster**'i açın.

Bilmeniz gerekenler:

- Paylaşım açıkken **bildirimlerin içeriği, mesaj ve banka bildirimleri de içinde olmak üzere, bunu isteyen bütün eşleşmiş bilgisayarlara** gider. İstemediğiniz uygulamaları telefonda **Bildirimi gönderilen uygulamalar** listesinden kapatın.
- Uygulama bildirimleri kaydetmez, ama Windows'un çıkardığı uyarı **Bildirim Merkezi**'nde kalabilir; istemiyorsanız **Uyarıda içeriği gizle**'yi açın. Bölümde yalnız o an telefonda açık olanlar görünür. **Kapat** (✕) bildirimi telefonda da kapatır. PC'den yanıt yazılamaz.
- PC'de bu ayar açıkken pencereyi kapatmak uygulamayı bitirmez: saatin yanındaki simgede çalışmayı sürdürür. Tamamen kapatmak için simgeye sağ tıklayıp **Çıkış**'ı seçin.
- PC'nin ekranını başkaları da görüyorsa PC'de **Ayarlar → Uygulama → Uyarıda içeriği gizle**'yi açın; uyarıda yalnız uygulama adı yazar. Aynı yerde **Windows açılınca başlat** vardır.
- Windows'ta **Rahatsız Etmeyin** açıkken uyarı çıkmaz; bildirim yine **Bildirimler** bölümündedir.
- Müzik ve sürüyor bildirimleri, sessiz bildirimler ve doğrulama kodları uyarı çıkarmayabilir ya da eksik görünebilir; Android bazı içerikleri kendisi gizler.
- PC açık olduğu sürece bağlantı da açık kalır ve telefonun derin uykuya geçmesini engeller; pil belirgin biçimde daha hızlı bitebilir.

### Gelen arama

Telefonunuz çalınca arayanı bilgisayarda görebilir, zili oradan susturabilirsiniz. Kapalı gelir ve bildirim paylaşımından bağımsızdır.

Aramayı bilgisayardan yanıtlamak ya da reddetmek için telefonda **Bilgisayardan yanıtlama**'yı da açın ve istenen izni verin. Konuşma telefonda sürer; bilgisayarın mikrofonu ve hoparlörü kullanılmaz. Düğmeler çıkmıyorsa telefonunuzun arama uygulaması buna izin vermiyordur.

1. **Telefonda:** **Ayarlar → Bu telefona erişim → Gelen aramaları paylaş**'ı açın. Bildirim erişimi verilmemişse aynı yerdeki **Ver**'e basın. Rehber, arama kaydı ve telefon izni istenmez.
2. **PC'de** telefonun sayfasını bir kez açın; PC aramaların paylaşıldığını o zaman öğrenir. Bu PC'de istemiyorsanız **Bildirimler** bölümünde **Gelen aramaları bu PC'de göster**'i kapatın.

- Telefon çalınca pencerenin üstünde arayan ve **Sustur** görünür. Pencere önde değilse Windows uyarısı da çıkar; uyarıya tıklayınca pencere açılır. **Gizle** (✕) yalnız şeridi kapatır, telefon çalmayı sürdürür.
- **Sustur** zil sesini arama bitene kadar kapatır, sonra eski zil ayarı geri gelir. Telefon titremeyi sürdürebilir.
- Aramayı bilgisayardan yanıtlayamaz ya da reddedemezsiniz.
- Arayanın adı, telefonun ekranda gösterdiği kadardır ve paylaşım açıkken bunu isteyen bütün eşleşmiş bilgisayarlara gider. WhatsApp gibi uygulamaların aramaları da görünür. **Bildirimi gönderilen uygulamalar** listesinden kapattığınız uygulamanın araması gitmez.
- Uygulama arayanı kaydetmez, ama Windows uyarısı **Bildirim Merkezi**'nde kalabilir. Uyarıda ad yazmasını istemiyorsanız **Uyarıda içeriği gizle**'yi açın.
- Aramaları göstermek için PC telefona bağlı kalır; pencereyi kapatınca uygulama saatin yanında çalışır ve telefonun pili daha hızlı bitebilir.

## 14. Oyun kolu (telefondan)

Telefonu PC'deki oyunlar için kol olarak kullanabilirsiniz. Oyun onu Xbox 360 kolu olarak görür; görüntü PC'nin kendi ekranındadır.

> Kol sürücüleri henüz gerçek bir PC'de denenmedi. Kurmadan önce sistem geri yükleme noktası oluşturun; sürücüler Windows çekirdeğinde çalışır ve hatalı bir sürüm mavi ekrana yol açabilir.

### PC'yi hazırlama (bir kez)

Kol bir Windows sürücüsü ister. Remote Control onu resmî sayfalarından indirip kurar; diğer özellikler sürücü olmadan da çalışır. İki yoldan biri yeter:

- **Kurulum sırasında:** Remote Control kurulumunda **Oyun kolu sürücüsünü indir ve kur** seçeneğini işaretleyin.
- **Sonradan:** bilgisayardaki uygulamada **Ayarlar → Bu PC'ye erişim → Oyun kolu sürücüsü → Kur**. Windows yönetici onayı ister.

Kurmadan önce açık dosyalarınızı kaydedin: kurulum sırasında USB aygıtları (klavye, fare, disk) kısa süre kopabilir. Bitince bilgisayarı yeniden başlatın. Sonra telefonda PC'yi açıp **Oyun kolu** bölümüne girin; "Kol sürücüsü hazır" yazmalıdır.

| İleti | Ne yapmalı |
|---|---|
| Yönetici onayı verilmedi | Yeniden deneyip Windows'un sorusuna **Evet** deyin |
| İndirilemedi | İnternet bağlantısını ve güvenlik duvarını denetleyin |
| Dosya güvenlik denetiminden geçmedi | Hiçbir şey kurulmadı. Yeniden deneyin; sürerse uygulamanın yeni sürümünü bekleyin |
| Kurulum programı hata verdi | Bilgisayarı yeniden başlatıp yeniden deneyin |

Kurulanlar: [usbip-win2](https://github.com/vadimgrn/usbip-win2) 0.9.8.1 (sürücü) ve [VIIPER](https://github.com/Alia5/VIIPER) 0.10.1 (kol sunucusu). Bunlar sizde çalışmazsa daha eski olan [ViGEmBus](https://github.com/nefarius/ViGEmBus/releases) 1.22.0'ı elle kurabilirsiniz; artık güncellenmiyor.

**Kaldırma:** VIIPER Remote Control ile birlikte kaldırılır. usbip-win2 ve ViGEmBus kaldırılmaz; **Ayarlar → Uygulamalar → Yüklü uygulamalar** listesinden kaldırın.

### Oynama

**Oyun kolu** bölümünde bir düzen seçip **Kolu aç**'a basın.

| Düzen | Nasıl çalışır |
|---|---|
| Genel | Bütün düğmeler |
| Yarış | Telefonu direksiyon gibi eğin. Gaz ve fren, parmağınızı yukarı kaydırdıkça artar. **Ortala** o anki açıyı düz kabul eder |
| Nişancı | LT basılıyken telefonu çevirerek nişan alın; sağ çubuk da çalışır |
| Uçuş | Telefonu eğerek yönlendirin. Gaz kolu bıraktığınız yerde kalır. Kol bağlandığı andaki duruş düz sayılır; değiştirmek için **Ortala** |
| Dövüş / klasik | Büyük yön tuşları ve altı büyük düğme |

- Çıkmak için üst ortadaki üç noktaya ya da geri tuşuna basıp **Kolu kapat**'ı seçin.
- Uygulama arka plana geçince düğmeler bırakılır ve kol PC'den çıkar; geri dönünce yeniden bağlanır.
- Telefonda hareket algılayıcısı yoksa Yarış ve Uçuş düzenlerinde dokunmatik çubuk çıkar.
- Aynı PC'ye en çok dört telefon bağlanabilir.

### Kendi düzeniniz

1. Bir düzeni seçip **Seçili düzeni kopyala**'ya basın ve oyunun adını yazın.
2. Düğmeleri sürükleyin ya da alttaki oklarla taşıyın. Aynı satırdan boyutunu değiştirebilir, düğmeyi gizleyebilir ya da gizli bir düğmeyi gösterebilirsiniz.
3. **Düzen ayarları**'nda saydamlık, çubuk ve nişan hassasiyeti ile en büyük eğim vardır.
4. **Kaydet**'e basın. Düzenler yalnız bu telefonda durur.

> ⚠️ **Çevrim içi oyunlar:** bazı oyunların hile koruması sanal kolları reddeder ya da hesaba yaptırım uygulayabilir. Remote Control sanal kolu gizlemez. Emin değilseniz çevrim içi oyunlarda kullanmayın.

## 15. Fare, klavye ve Bluetooth (telefondan)

Bilgisayarın sayfasındaki **Fare ve klavye** bölümü telefonu dokunmatik yüzey ve klavye yapar; ekran yayını açmak gerekmez. Wi-Fi'den bağlıyken ek ayar istemez ve yazdığınız her karakter gider.

**Bilgisayara Wi-Fi'den ulaşılamıyorsa** Cihazlar listesinde ve bilgisayarın sayfasında **Fare ve klavye** ile **Oyun kolu** Bluetooth'tan açılır. Bunun için bilgisayarın aşağıdaki gibi bir kez eklenmiş olması gerekir. O zaman telefon bilgisayara sıradan bir Bluetooth klavye, fare ve oyun kolu gibi bağlanır; bilgisayarda Remote Control kurulu olmasa da çalışır.

**Çalışmıyor mu?** Windows, Wi-Fi'den gelen fare ve klavyeyi kilit ekranında ve yönetici olarak açılan pencerelerde kabul etmez. Bluetooth oralarda da çalışır.

> Samsung Galaxy A34 (Android 16) ve Windows 11 ile denendi. Bazı telefonlarda üretici bu Bluetooth özelliğini kapatır; o zaman sayfada "Bu telefon Bluetooth klavye olamıyor" yazar ve uygulama bunu açamaz.

### Wi-Fi yokken Bluetooth bağlantısı

Bilgisayarda ve telefonda 1.15.1 ya da yenisi varsa ve ikisi Bluetooth'tan eşliyse, Wi-Fi'den ulaşılamayınca uygulama **kendiliğinden Bluetooth'tan** bağlanır. Bilgisayarın adının altında **Bluetooth ile bağlı** yazar. Wi-Fi gelince bir dakika içinde ona döner.

- **Çalışanlar:** güç, ses, uygulamalar, işlemler, kısayollar, sunum, fare ve klavye. Uygulama simgeleri görünmez.
- **Wi-Fi isteyenler:** ekran, dosyalar, fotoğraf yedekleme, bilgisayarın sesi. Soluk görünür ve "Wi-Fi gerekir" yazar.
- **1.15.2 ile:** metin panosu, telefon bildirimleri, bilgisayar uyarıları ve Telefonumu bul da Bluetooth'tan çalışır. Bilgisayarın telefona ulaşması için telefonda "Bu cihaz" açık olmalıdır.
- **Yolu elle seçme:** cihazın sayfasında üstteki Wi-Fi ya da Bluetooth simgesine basıp **Otomatik**, **Wi-Fi / ağ** ya da **Bluetooth**'u seçin. Seçilen yol koparsa ya da cihazın bağlantısı kapanırsa seçim Otomatik'e döner.
- **İlk eşleşme de Bluetooth'tan olabilir:** Windows'un Bluetooth ayarından telefonu eşleyin. Telefonda Cihazlar'da bilgisayara dokunup bilgisayardaki **Cihaz ekle** kodunu yazın ve iki ekrandaki sayıları karşılaştırın. Wi-Fi'de yeniden eşleşmek gerekmez.
- **Kapatma:** bilgisayarda **Ayarlar → Erişim → Bluetooth'tan bağlantı**. Uygulamadaki eşleşme listesi ve izinler Bluetooth'ta da geçerlidir.

### Yalnız Bluetooth klavye olarak ekleme (bir kez)

1. Bilgisayar telefonla daha önce eşlendiyse eşlemeyi **iki tarafta da** silin.
2. Telefonda **Cihazlar → + → Yalnız Bluetooth ile ekle**'yi açın, "Yakındaki cihazlar" iznini verin.
3. **Telefonu görünür yap**'a basın ve eşleme bitene kadar **bu sayfada kalın**. Telefon klavye olduğunu yalnız bu sayfa açıkken duyurur; Windows da bunu yalnız eşleme sırasında öğrenir. Telefonun Bluetooth ayarından eşlerseniz bağlanamaz.
4. Windows'ta **Ayarlar → Bluetooth ve cihazlar → Cihaz ekle → Bluetooth** yolundan telefonu seçin. Kod iki ekranda aynıysa iki tarafta da onaylayın.
5. Telefon "… bağlandı" diye sorarsa **Evet, kullan**'a basın; sormazsa listeden bilgisayarı seçin.

Sonraki açılışlarda bilgisayar Cihazlar listesindedir; seçince kendiliğinden bağlanılır.

**"Bilgisayar telefonu klavye olarak tanımıyor"** yazıyorsa bilgisayar açık ve yakındadır, ama eşleme sayfa kapalıyken yapılmıştır. Eşlemeyi iki tarafta da silip yukarıdaki adımları yineleyin.

### Kullanma

| Sekme | Nasıl çalışır |
|---|---|
| Fare | Sürükleme imleci oynatır, dokunma sol tık, iki parmakla dokunma sağ tık, iki parmakla sürükleme kaydırma. Dokunup hemen yeniden basarak sürükleme öğeyi taşır |
| Klavye | Yazı alanına yazdıklarınız hemen bilgisayara gider ve alanda görünmez. Ctrl, Alt, Shift, Win: bir dokunuş sonraki tuşa uygulanır, çift dokunuş kilitler |
| Kol | [Oyun kolu](#14-oyun-kolu-telefondan) düzenlerinizle aynı yüzey; titreşim yoktur |

- **Yanlış harf çıkıyorsa** Klavye sekmesindeki **Bilgisayarın klavye düzeni** Windows'taki düzenle aynı değildir. Türkçe Q ve İngilizce (ABD) vardır. O düzende olmayan karakter (ör. emoji) gönderilmez ve sayfada söylenir.
- **Oyun kolu görmüyorsa:** oyun yalnız Xbox kolunu tanıyordur. Steam'de oyunun **Özellikler → Oyun Kolu** bölümünden Steam Input'u açın. Oyun için önerilen yol bölüm 14'teki Wi-Fi koludur.
- Uygulama arka plana geçince tuşlar bırakılır ve bağlantı kesilir; dönünce yeniden bağlanır. Bağlanmadan önce **Arka planda bağlı kal**'ı açarsanız bağlantı sürer: bildirimden sayfa değiştirebilir (sunumda kullanışlıdır) ya da bağlantıyı kesebilirsiniz. Bu seçenek gerçek telefonda henüz denenmedi.
- Sayfa açıkken telefona bağlı Bluetooth klavye, fare ya da kol çalışmayabilir; sayfayı kapatınca düzelir.

### Güvenlik ve erişimi kaldırma

Bluetooth klavye, fare ve kol Remote Control'ün bilgisayardaki uygulamasından geçmez: uygulamanın izinleri, eşleşmiş cihaz listesi ve ekrandaki göstergesi burada **geçerli değildir**. Telefon gerçek bir klavye gibi davrandığından kilit ekranında da yazabilmesi beklenir. Erişimi kaldırmak için Windows'ta **Ayarlar → Bluetooth ve cihazlar → Cihazlar** listesinden telefonu, telefonun Bluetooth ayarından da bilgisayarı silin.
