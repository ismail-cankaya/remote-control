# 3.0 – 5.4 sürümleri

İsmail 2026-12-24'te onayladı: soru sormadan geliştirilir; cihaza kurulum yapılmaz. Aynı gün ayrıca istedi: 2.5 – 5.5.0 sırayla `test` ve `main`'e alındı.

## Kalınan yer

- **Biten:** 3.0.0 – 3.6.0 (`release/3`), 4.0.0 – 4.2.0 (`release/4`), 5.0.0 – 5.5.0 (`release/5`)
- **Birleşti:** 2.5'ten 5.5.0'a kadar hepsi `test` ve `main`'de; kararlı sürüm dalı `release/5.5.0`
- **Sıradaki:** cihaz denemeleri (her sürümün "Elle denenecekler" listesi). Açık soru: PC ekranının telefonda açılmaması 5.5.0 ile denenmedi, nedeni doğrulanmadı ([5.4.1](#541--ekran-yayınını-başlatma-ve-gösterge))
- **Bulutta devam:** Windows kurulum dosyası yalnız Windows'ta derlenir. APK, kurulu uygulamayı güncelleyebilmek için aynı imza anahtarını ister; anahtar ve `key.properties` depoda yoktur, depoya konmaz

## Çalışma kuralları

- Büyük sürüm dalları: `release/3` (`release/2.6.0`'dan), `release/4` ve `release/5` (3.0 girdikten sonra `release/3`'ten). Her sürüm kendi `feature/<sürüm>-<ad>` dalında; testler geçince `--no-ff` ile release dalına.
- Bir büyük sürüm bitmeden önce bir önceki release dalının son hâlini alır ve bütün testler yeniden çalışır. Sonunda `release/5` her şeyi içerir.
- Sık commit ve push. Bu bölümdeki "Kalınan yer" her adımda güncellenir.
- Testler düşük paralellikte; bellek azsa sırayla.
- **Güvenlik duvarı:** çıkan pencereye tıklanmaz, yanıtı beklenmez; ayar, kural ve profil değişmez. Yeni testler `127.0.0.1` üzerinde dinler. Ürünün dinleme davranışı pencere çıkmasın diye değişmez.
- Yalnız cihazda ya da elle yapılabilen deneme atlanır ve sürümün "Elle denenecekler" listesine yazılır.
- Açık duran Gradle süreci kapatılmaz; 2.1 – 2.4 klasörleri taşınmaz.
- Güvenlik kuralı ya da kabul adımı gevşetilerek sorun çözülmez.

## Sürümler

| Sürüm | Ne bitirir | Dal | Derleme | ADR | Durum |
|---|---|---|---|---|---|
| 3.0 | Yönetici Modu, veritabanı, günlük kaydı | `feature/3.0-admin-elevation` | 66 | 0063, 0064 | 👀 |
| 3.1 | Denetim günlüğü sayfası | `feature/3.1-audit-log-viewer` | 67 | 0063 | 👀 |
| 3.2 | Uzaktan cihaz ayarları, sıkı mod | `feature/3.2-remote-device-settings` | 68 | 0065 | 👀 |
| 3.3 | Ekran kutusunda son kare | `feature/3.3-screen-last-frame` | 69 | – | 👀 |
| 3.4 | Canlı ekranın yanında uygulamalar | `feature/3.4-live-view-apps-panel` | 70 | – | 👀 |
| 3.5 | Mesajlaşma | `feature/3.5-messaging` | 71 | 0066 | 👀 |
| 3.6 | Mesaj bildirimleri | `feature/3.6-message-notifications` | 72 | 0066 | 👀 |
| 4.0 | Sesli görüşme | `feature/4.0-voice-calls` | 75 | 0067 | ✅ |
| 4.1 | Görüntülü görüşme | `feature/4.1-video-calls` | 76 | 0067 | ✅ |
| 4.2 | Ekran paylaşımı sırasında görüşme | `feature/4.2-calls-during-screen-sharing` | 77 | 0067 | ✅ |
| 5.0 | Kullanım sayacı, günlük sınır | `feature/5.0-daily-usage-limit` | 80 | 0068 | 👀 |
| 5.1 | Uygulamaya özel sınır | `feature/5.1-app-usage-limits` | 81 | 0068 | 👀 |
| 5.2 | Karartma ve uyku | `feature/5.2-dim-and-sleep-actions` | 82 | 0069 | 👀 |
| 5.3 | Ek süre | `feature/5.3-extra-time-requests` | 83 | 0068 | 👀 |
| 5.4 | Zaman dilimleri, istisnalar | `feature/5.4-time-windows-and-exceptions` | 84 | 0068 | 👀 |

## 3.0.0 — Yönetici Modu

- [x] **1.** Plan ve karar kayıtları
- [x] **2.** `internal/db`: SQLite, modül başına şema numarası; boyut ölçümü
- [x] **3.** `internal/audit` yazma tarafı: kayıt ve özet zinciri
- [x] **4.** `internal/authz`: yetki listesi, Yönetici Modu oturumu, boşta kalma, kalıcı kilit
- [x] **5.** Kontrol ve yönetim kanalları tek kapıdan geçer; `elevation.*`
- [x] **6.** Ekran yayını Yönetici Modu'na bağlanır
- [x] **7.** `rc_core` ve arayüz: anahtar, kalan süre, parola penceresi, süre ayarı
- [x] **8.** Protokol, kılavuz, sürüm, tam test, kod incelemesi, `release/3`

### Sonuç
Testler: Go tamamı, `rc_core` 235 (1 atlandı), birlikte çalışma 16, `rc_ui` 720, masaüstü 29, mobil 36, Kotlin 355. Hizmet dosyası 15,0 MB'tan 19,0 MB'a çıktı; veritabanının açılışı 1,3 ms. Kurulum dosyası 3.6 sonunda derlenir.

Birlikte çalışma testi `screen.elevated` olayının bazen iki kez gittiğini gösterdi; düzeltildi.

### Elle denenecekler
- [ ] Doğru ve yanlış parola; 5 yanlıştan sonra kilit; kilitliyken hizmeti yeniden başlatma
- [ ] Süre, uygulama açıkken, arka plandayken ve bilgisayar uykudan dönünce doluyor
- [ ] Yönetici Modu açıkken saati ileri ve geri alma
- [ ] 2.x telefon ile 3.0 bilgisayar, 3.0 telefon ile 2.x bilgisayar
- [ ] Yalnız PIN kullanan ya da parolasız Windows hesabı

## 3.1.0 — Denetim günlüğü sayfası

- [x] **1.** `audit.list`, `audit.verify`; süzgeç ve sayfalar
- [x] **2.** Zincir doğrulaması, telefondaki son özet, 180 günlük silme
- [x] **3.** Günlük sayfası (telefon ve bilgisayar)
- [x] **4.** Protokol, kılavuz, sürüm, test

### Sonuç
100.000 kayıtta ilk sayfa 0,2 ms, seyrek sonuç süzgeci 49 ms, tam doğrulama 0,35 sn. Testler: Go tamamı, `rc_core` 235 (1 atlandı), birlikte çalışma 16, `rc_ui` 727, masaüstü 29, mobil 36.

Testler, bütün kayıtların süresi dolunca zincirin sıfırdan başladığını gösterdi; düzeltildi.

### Elle denenecekler
- [ ] Telefonda ve bilgisayarda günlük sayfası; tarih, cihaz ve sonuç süzgeci
- [ ] Hizmet durdurulup `data.db` silindikten sonra telefondaki uyarı

## 3.2.0 — Uzaktan cihaz ayarları ve sıkı mod

- [x] **1.** `admin.*` metotlarının izinli bölümü dış kanalda; bilgisayara özel ayarlar `pc_only`
- [x] **2.** Sıkı mod: metotlar, dosya ve ses yolları, süren işlerin kesilmesi
- [x] **3.** Cihaz ayarlarında "Bilgisayarın ayarları"; değişiklik olayları iki tarafta
- [x] **4.** Protokol, ADR-0065, kılavuz, sürüm, test

### Sonuç
Testler: Go tamamı, `rc_core` 235 (1 atlandı), birlikte çalışma 17, `rc_ui` 734, masaüstü 29, mobil 36. Kotlin tarafı değişmedi, testleri çalıştırılmadı.

- Test sıkı modu her metotla dener: serbest listede olmayan hiçbir metot parolasız çalışmıyor.
- Sıkı mod yalnız bilgisayardan değişir (planda belirtilmemişti; güvenli olan seçildi).
- Kapanan bağlantıya geç gelen olayın verdiği hata düzeltildi.

### Elle denenecekler
- [ ] İki yönetici aynı anda ayar değiştirirken iki ekranın da güncellenmesi
- [ ] Telefonun kendi eşleşmesini kaldırması
- [ ] Sıkı modda her bölüm; canlı ekran, ses ve dosya aktarımı sürerken sürenin dolması
- [ ] Bluetooth ile bağlıyken Bluetooth iznini kapatma

## 3.3.0 — Ekran kutusunda son kare

- [x] **1.** Kapanışta kare alma, 160 piksele küçültme, bellekte tutma
- [x] **2.** Kutuda silik görüntü ve saat; ayar (açık gelir)
- [x] **3.** Kılavuz, sürüm, test

### Sonuç
Testler: `rc_ui` 743, masaüstü 29, mobil 36. Servis ve `rc_core` değişmedi (yalnız sürüm numarası).

- `captureFrame` kareyi geçici dosyaya yazar. Dosya okunur okunmaz, yayın kapanınca ve uygulama açılışında silinir. Gerçek eklentiyle denenmedi.
- Kare yalnız kullanıcı yayını kapatınca ya da sayfadan çıkınca alınır. Bağlantı kopunca, uygulama arka plana geçince ve görüntü akmıyorken alınmaz.
- Yönetici penceresinin ne zaman kapandığı bilinmiyor. Bu yüzden bir kez göründüyse o yayından hiç kare alınmaz.

### Elle denenecekler
- [ ] Telefonda ve bilgisayarda kutudaki görüntü; dik ve yatay ekran, birden çok cihaz
- [ ] Yayından sonra geçici klasörde `captureFrame.png` kalmaması
- [ ] Uygulamayı kapatıp açınca çizimin geri gelmesi
- [ ] Yayını kapatmanın gözle görülür biçimde yavaşlamaması

## 3.4.0 — Canlı ekranın yanında uygulamalar

- [x] **1.** Uygulamalar listesi panelde de kullanılabilir
- [x] **2.** Canlı ekranda panel: yatayda ve bilgisayarda yanda, dikte altta; geri sırası
- [x] **3.** Kılavuz, sürüm, test

### Sonuç
Testler: `rc_ui` 749, masaüstü 29, mobil 36. Servis ve `rc_core` değişmedi (yalnız sürüm numarası).

- Panel açılıp kapanınca yayın yeniden başlamaz; dokunma noktası yeni görüntü boyutuna göre hesaplanır. İkisi de sahte yayınla test edildi.
- Panel açılırken süren dokunma bırakılır.

### Elle denenecekler
- [ ] Tam ekranda açma ve kapatma; geri hareketi
- [ ] Birden çok monitörde uygulamanın açıldığı ekran
- [ ] Yönetici penceresi açıkken uygulama değiştirme
- [ ] Panel açıkken ve kapandıktan sonra dokunmanın doğru noktaya gitmesi

## 3.5.0 — Mesajlaşma

- [x] **1.** Karar kaydı (ADR-0066) ve protokol (§5.21)
- [x] **2.** `internal/messaging`: sıra, tekrar eleme, 30 gün, sayfa sınırı
- [x] **3.** `message.*` iki kanalda; olaylar, sıkı mod, denetim günlüğü
- [x] **4.** Cihaz sayfasında **Mesajlar**, gönderilemeyenlerin saklanması
- [x] **5.** Bilgisayardaki uygulamada konuşmalar
- [x] **6.** Kılavuz, sürüm, test

### Sonuç
Testler: Go tamamı, `rc_core` 235 (1 atlandı), birlikte çalışma 18, `rc_ui` 759, masaüstü 29, mobil 36. Kotlin değişmedi, testleri çalıştırılmadı.

- Bilgisayarda sohbet ayrı bir Windows penceresi değil, uygulamanın içinde bir sayfadır.
- Sıkı modda gelen mesajın metni, Yönetici Modu kapalı telefona gönderilmez.
- Konuşma başına en çok 10.000 mesaj saklanır.

### Elle denenecekler
- [ ] Gerçek telefon ve bilgisayarla iki yönde yazışma
- [ ] Wi-Fi kesilirken gönderilen mesajın bir kez ulaşması
- [ ] İki telefonun birbirinin konuşmasını görmemesi
- [ ] Bluetooth bağlantısında yazışma
- [ ] Telefon klavyesi açıkken yazma alanının görünmesi

## 3.6.0 — Mesaj bildirimleri

- [x] **1.** Bildirilen son mesajın kaydı, servis tarafı ve `/alerts` `message` türü
- [x] **2.** Bilgisayarda `rc-session` bildirimi; tıklayınca konuşma
- [x] **3.** Telefonda bildirim, kilit ekranı görünümü, dokununca konuşma
- [x] **4.** Okunmamış sayısı: genel bakış, bölüm menüsü, "Bu cihaz", canlı ekran
- [x] **5.** "Önce mesaj gönder" ve yayın sırasında mesajlar paneli
- [x] **6.** Kılavuz, sürüm, test

### Sonuç
Büyük sürüm 3'ün dosyaları derlendi, hiçbir cihaza kurulmadı: `installer/dist/RemoteControl-Setup-3.6.0.exe` (82 MB) ve imzalı `RemoteControl-3.6.0.apk` (147 MB). Kurulum derlemesinde Go testlerinin tamamı geçti.

Testler: Go tamamı, Kotlin `agent-core`, `rc_ui` 764, masaüstü 29, mobil 36. `tray_test` adları değiştirilmiş bir kopyayla çalıştırıldı: kurulu uygulama açıktı ve asıl test ona ileti gönderirdi.

- Telefonda bildirim varsayılan olarak kapalıdır (ADR-0050); konuşma sayfası açmayı önerir.
- Bilgisayarda bildirim simgesi mesaj okunana ya da sağ tıklanana kadar durur.

### Elle denenecekler
- [ ] İki uygulama da kapalıyken iki yönde mesaj ve bildirimi
- [ ] Bilgisayardaki bildirime tıklayınca uygulamanın kapalıyken ve açıkken konuşmayı öne getirmesi
- [ ] Telefonu yeniden başlatınca bildirimin sürmesi
- [ ] Bilgisayar kilitliyken metnin görünmemesi
- [ ] Bir yerde okununca bildirimin ve sayının her yerde kalkması
- [ ] Yayın sırasında mesajlar paneli, telefonda klavye açıkken

## 4.0.0 — Sesli görüşme

- [x] **1.** Karar kaydı (ADR-0067), iki yönlü ses denemesi
- [x] **2.** `internal/support`: istek, kabul, bilet, sinyal iletimi, bitiş
- [x] **3.** Kabul penceresi, "Mikrofon açık" göstergesi ve **Bitir** düğmesi
- [x] **4.** Masaüstünde görüşme penceresi; `--call` ile açılma
- [x] **5.** Telefonda görüşme sayfası, sürekli bildirim, mikrofon izni
- [x] **6.** Bilgisayarın sesini dinleme görüşmede susar; ekran yayınıyla birlikte açılmaz
- [x] **7.** Protokol (§5.22), kılavuz, sürüm, test

### Sonuç
Testler: Go tamamı, `rc_core` 235 (1 atlandı), birlikte çalışma 19, Kotlin `agent-core`, `rc_ui` 781, masaüstü 29, mobil 37. `tray_test` yine adları değiştirilmiş kopyayla çalıştırıldı. Gösterge ve **Bitir** düğmesi bu bilgisayarda gerçek pencereyle denendi; iki cihaz arasında görüşme denenmedi.

- **Gösterge olmadan mikrofonun açılmadığı** üç yerde test edilir: servis bileti gösterge açılmadan vermez, yardımcı gösterge açılamazsa hata döner, uygulama biletsiz ve listede olmayan ortamı açmaz.
- Telefon Bluetooth klavye olarak bağlıysa kabul penceresine basabilir (ADR-0067, sınırlar).

### Elle denenecekler
- [ ] Yalnız ses al, yalnız ses gönder, ikisi birlikte
- [ ] Ret ve 60 saniye yanıtsız kalma
- [ ] Görüşmede `rc-session.exe`'yi Görev Yöneticisi'nden kapatma: ses hemen kesilmeli
- [ ] Wi-Fi kesilince görüşmenin bitmesi
- [ ] Hoparlörle konuşurken yankı
- [ ] Masaüstü uygulaması kapalıyken kabul edince açılması
- [ ] Bilgisayarı kilitleyince görüşmenin bitmesi
- [ ] Telefonda ekran kapalıyken ses, bildirimdeki **Bitir**, Bluetooth kulaklık
- [ ] Güvenlik duvarının iki cihaz arasındaki sese izin vermesi

## 4.1.0 — Görüntülü görüşme

- [x] **1.** Dört ortam; `support.video` yeteneği, `failed` bilgisi
- [x] **2.** Bilgisayarda ses ve görüntü için ayrı kabul; göstergede "Kamera açık"
- [x] **3.** İki uygulamada görüntü alanı, önizleme, kamera seçme ve çevirme
- [x] **4.** Telefonda kamera izni; "Telefonu kamera yap" ile tek kullanan kuralı
- [x] **5.** Kalite sınırı, kare vermeyen kameranın bırakılması
- [x] **6.** Protokol, kılavuz, sürüm, test

### Sonuç
Testler: Go tamamı, `rc_core` 235 (1 atlandı), birlikte çalışma 19, `rc_ui` 789, masaüstü 29, mobil 37. Kotlin `agent-core` değişmedi; telefon uygulaması derlendi.

- 4.0'daki "gösterge olmadan açılmaz" testinin tamamı kamera için de çalışır.
- Bilgisayarın gerçek kamerası denemede açılmadı (başında kimse yoktu); gerçek görüntü aşağıdaki listede.

### Elle denenecekler
- [ ] Gerçek kamerayla dört ortamın birleşimleri
- [ ] Sesi kabul edip görüntüyü reddetme
- [ ] İki uçta da kamera başka uygulamadayken istek
- [ ] Zayıf Wi-Fi'da görüntünün düşüp görüşmenin sürmesi
- [ ] Telefonu döndürme, ön ve arka kamera
- [ ] "Telefonu kamera yap" açıkken görüşme isteği ve tersi
- [ ] Bilgisayarda ikinci kamerayı seçme
- [ ] Telefonda ekran kapanınca kameranın sürmesi ve bildirim

## 4.2.0 — Ekran yayınıyla birlikte görüşme

- [x] **1.** Yayın ve görüşme aynı anda; biri biterken öteki sürer
- [x] **2.** `support.add`: her ek ortam yeniden sorulur, ret görüşmeyi bitirmez
- [x] **3.** Aynı bağlantıda yeniden anlaşma, süren ses kesilmeden
- [x] **4.** Tek göstergede ekran, mikrofon, kamera; göstergesiz yayın görüşmede gizlenemez
- [x] **5.** Soru açıkken oyun kolu da kesilir
- [x] **6.** Canlı ekranda görüşme kutusu ve paneli
- [x] **7.** Protokol, kılavuz, sürüm, test

### Sonuç
Testler: Go tamamı, `rc_core` 235 (1 atlandı), birlikte çalışma 19, `rc_ui` 795, masaüstü 29, mobil 37.

### Elle denenecekler
- [ ] Ekran denetlenirken kabul penceresi: telefondan ve oyun kolundan tıklanamaması
- [ ] Ekleme isteğini reddetme; görüşmenin sürmesi
- [ ] Yayını kapatıp görüşmeyi sürdürme ve tersi
- [ ] Görüşme kutusunu sürükleme, telefonu döndürme, Uygulamalar paneli açıkken
- [ ] "Göstergesiz bağlan" ile yayındayken görüşme: şeridin geri gelmesi
- [ ] İkisi birlikteyken bağlantı ve pil yükü
- [ ] Kabul beklenirken telefonda uygulamayı arkaya alma

## 5.0.0 — Kullanım sayacı ve günlük sınır

- [x] **1.** Karar kaydı (ADR-0068)
- [x] **2.** `internal/balance`: sayaç, gün, kural ve eylem motoru
- [x] **3.** Yönetici Modu'nda Windows yönetici hesabı zorunluluğu
- [x] **4.** Yardımcıda etkinlik bilgisi ve uyarı penceresi
- [x] **5.** `balance.*` metotları, denetim günlüğü, saat uyarısı
- [x] **6.** **Dijital denge** bölümü, hesap soran parola penceresi, tepside kalan süre
- [x] **7.** Protokol (§5.23), kılavuz, sürüm, test

### Sonuç
Testler: Go tamamı, `rc_core` 238 (1 atlandı), birlikte çalışma 20, Kotlin `agent-core`, `rc_ui` 806, masaüstü 29, mobil 37. `tray_test` adları değiştirilmiş kopyayla çalıştırıldı.

- Uyarı penceresi bu bilgisayarda gerçek pencereyle denendi. Kilit ve oturum düşürme denenmedi: başında kimse yokken kullanıcının ekranı kilitlenmesin diye.
- "Standart hesap sınırı aşamıyor" ve "günde en çok 2 dakika fark" koşulları sahte saat ve oturumla sınandı; gerçek bilgisayarda aşağıdaki listeyle doğrulanmalı.

### Elle denenecekler
- [ ] Bir günlük kullanımda sayaç ile elle ölçüm arasındaki farkın en çok 2 dakika olması
- [ ] Süre dolunca kilit; kilidi açınca 60 saniye sonra yeniden kilit
- [ ] Yeniden başlatma, uyku ve hazırda bekletme
- [ ] Saati ve saat dilimini değiştirme; telefona gelen uyarı ve **Düzelt**
- [ ] `rc-session.exe`'yi Görev Yöneticisi'nden kapatma: sayaç sürmeli, süre dolunca oturum giriş ekranına düşmeli
- [ ] İki Windows kullanıcısı arasında geçiş
- [ ] Gece yarısını geçen kullanım
- [ ] Sınırlı kişinin kendi parolasıyla, ikinci bir standart hesapla ve bilgisayardaki onayla Yönetici Modu'nu açmayı denemesi
- [ ] **Bugün uygulama** sonrası ertesi gün
- [ ] Tepsi simgesinde kalan süre; uygulama Windows ile gizli açılırken pencerenin görünmemesi

## 5.1.0 — Uygulamaya özel sınır

- [x] **1.** Öndeki uygulamayı dosya adından bağımsız tanıma
- [x] **2.** Uygulama başına sayma, uygulama kuralı, eylemin yalnız uygulama öndeyken gelmesi
- [x] **3.** `balance.apps`, `balance.save` içinde `app`; günlükte uygulama adı
- [x] **4.** Bugünkü kullanım uygulama uygulama, listeden seçerek sınır koyma
- [x] **5.** Protokol, ADR, kılavuz, sürüm, test

### Sonuç
Testler: Go tamamı, `rc_core` 238 (1 atlandı), birlikte çalışma 20, `rc_ui` 810, masaüstü 29, mobil 37. Kotlin değişmedi, testleri çalıştırılmadı.

- Bir sistem programının başka adla kopyası bu bilgisayarda gerçekten denendi: aynı uygulama olarak tanındı.
- Yardımcı sürekli kapatılırsa süre son uygulamaya yazılır; 5.2'de SYSTEM yetkili süreç bunu kapatır.

### Elle denenecekler
- [ ] Adı değiştirilmiş ve başka klasöre kopyalanmış .exe
- [ ] Mağaza uygulaması (Hesap Makinesi, yeni Not Defteri), tarayıcı, tarayıcıdan kurulan uygulama
- [ ] Discord gibi kendini güncelleyen uygulamaya listeden sınır koyma
- [ ] Tam ekran oyunda uyarının görünmesi ve kilit
- [ ] Uygulama ve bilgisayar sınırı birlikte
- [ ] Kilit açıldıktan sonra uygulamayı kapatma; başka uygulamada kilit gelmemesi
- [ ] Yönetici olarak açılan uygulama

## 5.2.0 — Karartma ve uyku

- [x] **1.** Motor: karart ve uyut eylemleri, başarısız olursa kilit
- [x] **2.** SYSTEM yetkili karartma süreci, bütün monitörleri kaplayan pencere
- [x] **3.** Oturum yardımcısı kapalıyken öndeki uygulamayı bu süreçten okuma
- [x] **4.** Sınır ekranında **Karart** ve **Uyut**
- [x] **5.** Protokol, ADR-0069, kılavuz, sürüm, test

### Sonuç
Testler: Go tamamı, `rc_core` 238 (1 atlandı), birlikte çalışma 20, `rc_ui` 812, masaüstü 29, mobil 37. Kotlin değişmedi, testleri çalıştırılmadı.

- Pencere testte görünmeyen ayrı bir masaüstünde açılır: bilgisayarın ekranı kararmaz.
- SYSTEM yetkisi, uyku ve oturum ayırma kurulu sürüm ister; denenmedi.

### Elle denenecekler
- [ ] Standart hesapta karartma: Görev Yöneticisi'nden kapatılamaması
- [ ] Çok monitör; karartma sırasında monitör takıp çıkarma
- [ ] Tam ekran oyunda karartma
- [ ] **Bilgisayarı kapat**, **Hesap değiştir**, Başlat menüsünden ve Ctrl+Alt+Del'den kapatma
- [ ] Kaydedilmemiş belge açıkken kapatma
- [ ] Uygulama sınırında karartma: Alt+Tab, **Uygulamayı küçült**, uygulamaya dönünce yeniden kararma
- [ ] Uyku, uyandırınca 60 saniye sonra yeniden uyuma; uykusu kapalı bilgisayarda kilit
- [ ] `rc-session`'ı sürekli kapatırken uygulama süresinin doğru sayılması
- [ ] Telefondan **Bugün uygulama** deyince karartmanın kalkması

## 5.3.0 — Ek süre

- [x] **1.** İstek ve yanıt; süre bir kez, yalnız o gün ve o kural için eklenir
- [x] **2.** Uyarı penceresinde, karartma ekranında, tepsi menüsünde **Ek süre iste**
- [x] **3.** Telefona `/alerts` ile bildirim, bölümü açan bildirim, açma önerisi
- [x] **4.** Yanıtlama ve kalan sürede "ek süre" yazısı; yanıtın bilgisayarda gösterilmesi, günlük kaydı
- [x] **5.** Protokol, ADR, kılavuz, sürüm, test

### Sonuç
Testler: Go tamamı, `rc_core` 238 (1 atlandı), birlikte çalışma 20, `rc_ui` 814, masaüstü 29, mobil 37, Kotlin 356, tepsi testi (kopyada) geçti. Masaüstü programı 5.x sonunda kurulum dosyasıyla derlenecek.

### Elle denenecekler
- [ ] Telefon kapalıyken istek; açılınca bildirim
- [ ] İki yöneticinin aynı isteğe yanıtı
- [ ] Art arda istek
- [ ] Gece yarısına yakın istek ve onay
- [ ] Uyarı penceresindeki, tepsi menüsündeki ve karartma ekranındaki düğme
- [ ] Bildirime dokununca **Dijital denge** bölümünün açılması
- [ ] Ekran kilitliyken gelen yanıtın kilit açılınca görünmesi

## 5.4.0 — Kullanım saatleri ve istisnalar

- [x] **1.** Kullanım saati kuralı: günler, birden çok aralık, gece yarısını geçen aralık
- [x] **2.** İstisnalar: sınıra sayılmayan uygulamalar, günlük sınırın uygulanmadığı günler
- [x] **3.** Öncelik sırası ve "Şu an geçerli" satırı; tepsi, uyarı ve karartma aynı karardan
- [x] **4.** Kullanım saatine ek süre
- [x] **5.** Birleşim tablosu (test ve ADR), protokol, kılavuz, sürüm

### Sonuç
Testler: Go tamamı, `rc_core` 239 (1 atlandı), birlikte çalışma 20, `rc_ui` 819, masaüstü 29, mobil 37 geçti. Kotlin ve C++ kodu 5.3.0'dan beri değişmedi. Gerçek saatle gece yarısı ve gerçek bilgisayarda kilit denenmedi.

### Elle denenecekler
- [ ] Gece yarısını geçen aralık, gerçek saatle
- [ ] Çakışan kurallar: kullanım saati, günlük sınır ve uygulama sınırı birlikte
- [ ] Bilgisayarın saat dilimini değiştirmek
- [ ] Aralık biterken verilmiş ek süre
- [ ] Sınıra sayılmayan uygulama öndeyken ve ondan çıkınca; karartma açıkken ona geçmek
- [ ] Kullanım saati dolunca uyarı, kilit ve karartma metinleri
- [ ] Telefonda saat seçimi ve büyük yazıyla iletişim kutusu

## 5.4.1 — Ekran yayınını başlatma ve gösterge

Kullanıcının bildirdiği: ekran paylaşımı çalışmıyor; Yönetici Modu açıkken bilgisayarda "telefon bağlandı" görünüyor.

- [x] **1.** Uçtan uca yayın testi: servis yöneticisi, gerçek ekran yardımcısı ve WebRTC alıcısı (kilitli/açık, Yönetici Modu açık/kapalı, ekran kapalı)
- [x] **2.** PC'de gösterge izni kapalıyken "Yönetici olarak bağlan" yayını hiç başlatmıyordu: seçenek artık seçilemez, hata ekranında **Göstergeyle başlat** var
- [x] **3.** Yönetici Modu ve PC izni açıkken göstergesiz bağlanma seçili gelir (ADR-0029 §5)
- [x] **4.** Başlamayan yayının nedeni `service.log`'a yazılır (önceden izin reddi yazılmıyordu)

### Bulgular
- Görünen yazı, yayın göstergesidir: "● Ekranınız uzaktan izleniyor — telefonun adı". Yayın yokken ekranda kalmıyor.
- `service.log` ve `screen.log` yalnız yöneticiye açık olduğundan okunamadı: 2. maddenin kullanıcının gördüğü hatanın kendisi olduğu **doğrulanmadı**. Uçtan uca testte ajan her durumda görüntü verdi.

### Elle denenecekler
- [ ] Yönetici Modu açıkken **Yönetici olarak bağlan** seçili değilken ve seçiliyken yayın
- [ ] PC izni açıkken göstergenin onaydan sonra kapanması
- [ ] Bilgisayar kilitliyken ve ekranı kapalıyken yayın

## 5.5.0 — Yönetici Modu ve denetim günlüğünün yeri

Kullanıcının isteği: ikisi cihazlar bölümünde sürekli durmasın, uygun bir yere taşınsın.

- [x] **1.** İkisi tek "Yönetici Modu" kutusunda: eşleşmiş bilgisayar için **Ayarlar → Cihazlar → bilgisayar**, bilgisayarın kendisi için **Ayarlar → Bu PC'ye erişim**. Telefon ve PC uygulamasında aynı kutu
- [x] **2.** Cihaz sayfasında satır yok; mod açıkken üstte kalkan simgesi, sıkı modda kapalıyken kilit simgesi
- [x] **3.** Kılavuz, sürüm, test

### Sonuç
Testler: Go tamamı, `rc_core` 239 (1 atlandı), birlikte çalışma 20, `rc_ui` 825, masaüstü 29, mobil 37 geçti. Kotlin kodu değişmedi, testleri çalıştırılmadı. Cihazda denenmedi.

### Elle denenecekler
- [ ] Telefonda dar ekranda ve büyük yazıyla üst simgeler
- [ ] Kalkan simgesinden ayarlara gidip geri dönmek
