# 6.x sürümleri

İsmail 2026-12-25'te beş yeni özelliğin v6 olarak, tek seferde yapılmasını istedi ("Bu kısımlar v6 olarak yapmanı istiyorum. Daha sonra hem bu kısımları deneyeceğim hem de v6 yı deneyeceğim. Tek seferde yapmanı istiyorum"). Geliştirme bulutta yapılır; ara kararlar ADR'dedir.

## Çalışma kuralları
- `release/6`, `feature/5.12.1-network-guard-english` üstünden açıldı; 5.7.6 – 5.12.1'in hepsini içerir. Her sürüm kendi `feature/<sürüm>-<ad>` dalında yapılır, bitince `release/6`'ya alınır. `release/5`, `test` ve `main`'e alma kullanıcının onayını bekler.
- Hiçbir sürüm yayımlanmadı. Bulutta denenemeyen her şey "Elle denenecekler"e yazılır.

## Sürümler

| Sürüm | Ne getirir | Dal | Derleme | ADR | Durum |
|---|---|---|---|---|---|
| 6.0.0 | Uygulama içinden güncelleme | `feature/6.0.0-in-app-update` | 115 | 0094 | 👀 |
| 6.1.0 | Klasör eşitleme | `feature/6.1.0-folder-sync` | 116 | 0095 | 👀 |
| 6.2.0 | Ekran kaydı | `feature/6.2.0-screen-recording` | 117 | 0096 | 👀 |
| 6.3.0 | Misafir erişimi | `feature/6.3.0-guest-access` | 118 | 0097 | 👀 |
| 6.4.0 | Sesli komut | `feature/6.4.0-voice-commands` | 119 | 0098 | 👀 |
| 6.4.1 | Telefonun erişim noktasında ekran yayını | `fix/6.4.1-screen-over-hotspot` | 120 | — | 👀 |
| 6.4.2 | Tamamen kapatınca çökme | `fix/6.4.2-crash-on-exit` | 121 | — | 👀 |
| 6.4.3 | Güvenlik ağının kurulumu (motor 1.1.0) | `fix/6.4.3-network-guard-install` | 122 | 0088 | 👀 |
| 6.5.0 | Dijital denge ayrı eklenti (motor 1.0.0) | `feature/6.5.0-digital-balance-plugin` | 123 | 0099 | 👀 |
| 6.5.1 | Dijital denge kurulu değilken de görünür | `fix/6.5.1-digital-balance-visibility` | 124 | 0099, 0100 | 👀 |
| 6.5.2 | Dijital denge ekranlarının yeni tasarımı | `feature/6.5.2-digital-balance-redesign` | 125 | — | 👀 |
| 6.5.3 | Güvenlik ağı ekranlarının yeni tasarımı | `feature/6.5.3-network-guard-redesign` | 126 | — | 👀 |
| 6.5.4 | Süre, saat ve tarih silindirle seçilir | `fix/6.5.4-wheel-time-picker` | 127 | — | 👀 |
| 6.6.0 | Yeni alt menü: Cihazlar, Dosyalar, Menü, Denge, Ayarlar | `feature/6.6.0-bottom-navigation` | 128 | — | 👀 |
| 6.6.1 | Menüde cihazlar en üstte, sade cihaz sayfası | `feature/6.6.1-device-menu` | 129 | — | 👀 |
| 6.6.2 | Süre sınırı uyarısı kimin sınırı olduğunu söylüyor | `feature/6.6.2-limit-notice` | 130 | — | 👀 |
| 6.6.3 | Sade Dijital denge ve "Kardeşime verdim" | `feature/6.6.3-simple-balance` | 131 | — | 👀 |
| 6.6.4 | Geçişler | `feature/6.6.4-page-transitions` | 132 | — | 👀 |
| 6.6.5 | Yeni simge | `feature/6.6.5-app-icon` | 133 | — | 👀 |
| 6.6.6 | Tam ekran video | `feature/6.6.6-fullscreen-video` | 134 | — | 👀 |
| 6.6.7 | Sade yazılar | `feature/6.6.7-plain-texts` | 135 | — | 👀 |

## Deneme sırası (5.7.6 – 6.4.0)

**Tek kurulum yeter.** `release/6` dalı 5.7.6'dan 6.4.0'a kadar her şeyi içerir; bilgisayara ve telefona 6.4.0'ı bir kez kurup hepsini onunla deneyin. Yalnız eski bir sürümde de olup olmadığını anlamak isterseniz o sürümün dalını ayrıca derleyin.

Derleme adımları: [kullanım kılavuzu §9](../user-guide.md#9-apk-imza-anahtarı-geliştirici); bilgisayar için kök klasörde `.\installer\build.ps1`.

| Sıra | Ne denenir | Liste | Gereken |
|---|---|---|---|
| 0 | Hazırlık: Windows geri yükleme noktası; şimdiki kurulum dosyasını ve APK'yı saklayın | — | — |
| 1 | Derleme ve kurulum: `build.ps1`, imzalı APK, eski sürümün üzerine kurma, eşleşmelerin kalması | aşağıda 6.0.0 (derleme maddeleri) | — |
| 2 | Temel işler bozulmamış mı: bağlanma, ekran, dosya, bildirim | [5.7.6](releases-5.7.md#576--sağlamlaştırma) | — |
| 3 | Dil: önce Türkçe, sonra İngilizce, geri Türkçe | [5.12.0](releases-5.8.md#5120--i̇ngilizce-arayüz) | — |
| 4 | Ekran kaydı | 6.2.0 | — |
| 5 | Sesli komut | 6.4.0 | — |
| 6 | Gelen aramayı bilgisayardan yönetme | [5.10.0](releases-5.8.md#5100--aramayı-bilgisayardan-yönetme) | Sizi arayacak ikinci telefon |
| 7 | Arka planda Bluetooth klavye ve fare | [5.11.0](releases-5.8.md#5110--arka-planda-bluetooth-klavye-ve-fare) | — |
| 8 | Klasör eşitleme: önce önemsiz dosyalı küçük klasörle | 6.1.0 | — |
| 9 | Misafir erişimi | 6.3.0 | İkinci telefon ya da bilgisayar |
| 10 | Telefonda çocuk modu | [5.9.0](releases-5.8.md#590--telefonda-çocuk-modu) | — |
| 11 | Güvenlik ağı: **en son**, çünkü ağ ayarlarına dokunur | [5.8.0](releases-5.8.md#580--güvenlik-ağı-uygulamanın-parçası), [5.12.1](releases-5.8.md#5121--güvenlik-ağı-ekranlarının-i̇ngilizcesi) ve 5.7.1 – 5.7.5 | Yayımlanmış ya da elle derlenmiş motor |
| 12 | Uygulama içinden güncelleme | 6.0.0 | İlk GitHub sürümü yayımlandıktan sonra |

11. adımda **Kur** düğmesi, motor GitHub'da yayımlanana kadar çalışmaz; motoru elle derleyip kurmak için [network-guard belgelerine](https://github.com/ismail-cankaya/network-guard/tree/feature/1.1-standalone-app/docs) bakın. 12. adımda yayından önce yalnız "Henüz yayımlanmış bir sürüm yok" yazısı denenebilir.

## Windows'ta ilk derleme (2026-12-25)

`fix/6.4.0-windows-tests` dalında, `release/6`'nın (2dd393c) üstünde.

- `installer/build.ps1` ve `installer/release.ps1` baştan sona geçti: kurulum paketi, imzalı APK (derleme 119, 5.5.0 ile aynı anahtar) ve imzalı bildirim. Windows uygulaması ve C++ tarafı derlendi.
- Windows ajanı: 1097 test geçti, kalan yok; bulutta Wine'da kalan 63 test de geçiyor. 12 test varsayılan olarak atlanır; ses ve işaretçi testleri ayrıca açılıp geçti. Pano ve Not Defteri testleri (kullanıcının panosunu ve pencerelerini etkiler), `TestRealEngine`, `TestARPCanli`, medya testi ve `TestExportLogsCleanupStaysInFolder` koşulmadı.
- C++ testlerinin altısı geçti; `tray_test canli`, adları değiştirilmiş kopyayla geçti. `clipboard_test canli` koşulmadı.
- `rc_core`, `desktop-app`, `mobile-app` ve birlikte çalışma testleri (Go 14, JVM 9) geçti. Kotlin `agent-core` 398: iki test yalnız Windows'ta kalıyordu (kaçırılmamış yol, NTFS'te geçersiz ad); testler düzeltildi.
- `rc_ui`'da `phone_bluetooth_light.png` kalıyor: harf kenarları dışındaki fark %0,57, sınır %0,4. Yerleşim aynı; görüntü yenilenmedi, sınır gevşetilmedi.
- Düzeltildi: C++ test programları kurulum paketine giriyordu (5.5.0'da da). Paket artık onları almaz, yükseltme eskileri siler.
- 6.4.0, 5.5.0'ın üstüne kuruldu (geri yükleme noktası 70); servis çalışıyor, uygulama açılıyor, eski test programları silindi.
- İlk kurulum denemesi, açık olan 5.5.0 kapanamadığı için kendini geri aldı: uygulama kapatılırken `flutter_windows.dll` içinde çöktü (0xc0000005). Uygulama kapalıyken ikinci deneme geçti. **Açık hata:** 6.4.0 da `--quit` ile kapanırken aynı yerde çöküyor (uzaklık 0x15eaf); Windows'un olay günlüğünde 1.15.3'ten beri var. Süreç çöktükten sonra 15 – 40 saniye açık kaldığı için uygulama içinden güncellemeyi (6.0.0) de bozabilir. 6.4.2'de düzeltildi.
- Açık: Windows uygulamasında dil değişimi ve Hakkında sayfası; aşağıda işaretlenmemiş bütün maddeler.

### Telefonda ilk deneme (2026-12-25, Galaxy A34, Android 16)
- 6.4.0, 5.5.0'ın (derleme 86) üstüne kuruldu; veri silinmedi, eşleşme kaldı, uygulama bilgisayara kendiliğinden bağlandı (önce Bluetooth, sonra elle seçilen Wi-Fi).
- Geçti: genel bakış, Hakkında'daki güncelleme yazısı, dört sekmede İngilizce ve geri Türkçe. Yalnız açılıp görüldü: misafir süre seçimi, çocuk modu ve klasör eşitleme sayfaları.
- **Açık hata:** Telefon erişim noktası, bilgisayar ona bağlıyken ekran yayını kurulamadı ("Görüntü bağlantısı koptu"). WebRTC günlüğünde bilgisayara giden denemeler hücresel arayüzden (`rmnet0`) çıkıyor, erişim noktası arayüzü (`swlan0`) görünmüyor. ADR-0042 erişim noktasını kullanılabilir sayıyor. 6.4.1'de düzeltildi.
- Hat tıkanınca (2 sn gecikme, %20 kayıp; bilgisayarda o sırada 1 MB/sn indirme vardı) Wi-Fi bağlantısı koptu, uygulama Bluetooth'a geçip kendini topladı. Dosya aktarımı denenemeden telefon USB'den ayrıldı.

## 6.0.0 — Uygulama içinden güncelleme

- [x] **1.** İmzalı sürüm bildirimi: `installer/ReleaseTool.java`, `installer/release.ps1`, ortak örnek `protocol/vectors/update`
- [x] **2.** Windows: `rc-service check-update`, `install-update`, `update-status`; sessiz kurulum ve uygulamanın yeniden açılması
- [x] **3.** Telefon: bildirimi kendi imza sertifikasıyla doğrulama, APK'yı denetleyip kurma
- [x] **4.** Cihazlar sayfasında haber kartı, Ayarlar → Hakkında'da **Güncelleme**

### Elle denenecekler
- [x] Yayımlanmış sürüm yokken Ayarlar → Hakkında: "Henüz yayımlanmış bir sürüm yok" (telefonda, 2026-12-25)
- [ ] `key.properties` olmadan derlenen kopyada "kendini güncelleyemez" yazısı
- [ ] İlk yayından sonra: Windows'ta **Kur** → yönetici onayı → uygulamanın kapanıp yeni sürümle açılması; eşleşmelerin kalması
- [ ] İlk yayından sonra: telefonda **Kur** → yükleme izni → Android'in onayı → yeni sürüm
- [x] `installer/release.ps1`: Windows'ta çalıştı (2026-12-25)
- [x] C++ tarafının derlenmesi (`flutter_window.cpp`) (2026-12-25)

## 6.1.0 — Klasör eşitleme

- [x] **1.** Bilgisayar: listeleme, özet, çöpe taşıma ve eski hâli saklayarak değiştirme uçları
- [x] **2.** Telefon: üç yönlü karşılaştırma, çöp, çakışma, toplu silmede durma, kaldığı yerden sürme
- [x] **3.** **Klasör eşitleme** bölümü, **Şimdi eşitle** servisi, ev ağında kendiliğinden

Kotlin motoru gerçek Go uçlarıyla (wine altında) uçtan uca denendi: ilk birleştirme, çakışma, iki yönde silme ve değiştirme doğru çalıştı.

### Elle denenecekler
Önce önemsiz dosyalarla dolu küçük bir deneme klasörü kullanın.
- [x] Klasör ekleme: telefonun klasör seçicisi, bilgisayardaki klasör, ilk birleştirme
- [x] Telefonda ve bilgisayarda birer dosya ekleme, değiştirme, silme → **Şimdi eşitle** → ötekine geçmesi; eski hâllerin `Silinenler (Remote Control)` içinde olması
- [x] Aynı dosyayı iki yanda da değiştirme → iki sürümün de kalması
- [x] Bilgisayardaki klasörün içini tamamen boşaltma → eşitlemenin durup sorması; **Geri kopyala**
- [x] Bilgisayardaki klasörü yeniden adlandırma → "klasör bulunamadı", telefonda hiçbir şeyin silinmemesi
- [ ] Ev ağında kendiliğinden: telefonda dosya ekleyip uygulamayı kapatma; bilgisayarda ekleyip bekleme
- [ ] SD karttaki klasör; büyük bir video eşitlenirken Wi-Fi'ı kapatıp açma

## 6.2.0 — Ekran kaydı

- [x] **1.** Bilgisayar: `screen.record`, `record` kanalı, gizlenemeyen "KAYDEDİLİYOR" göstergesi, denetim günlüğü
- [x] **2.** Telefon: donanım kodlayıcısından kareleri alma, bildirimde ve ekranda kayıt yazısı
- [x] **3.** İzleyen: kaydet düğmesi, süre, MP4 yazıcı, yayın bitince kendiliğinden saklama

Üretilen MP4, ffprobe ve ffmpeg ile denendi: kare sayısı, süre ve her karenin görüntüsü kaynakla aynı. Kayıt kanalı gerçek WebRTC bağlantısı üzerinden sınandı.

### Elle denenecekler
- [ ] Telefondan bilgisayarı izlerken **Ekranı kaydet** → bilgisayarda "KAYDEDİLİYOR" yazısı → durdurma → videoyu telefonda açma
- [ ] Bilgisayardan telefonu izlerken aynısı; telefonda bildirim ve kısa yazı; videoyu Windows'ta açma
- [ ] "Yönetici olarak bağlan" ile göstergesiz izlerken kayda başlama → yazının gelmesi, durunca gitmesi
- [ ] Kayıt sırasında telefonu döndürme → iki dosya
- [ ] Kayıt sırasında Wi-Fi'ı kapatma → o ana kadarki videonun açılması
- [ ] Telefonda bildirimler kapalıyken kaydın reddedilmesi
- [ ] Kamera yayını sürerken telefonun ekranını izleme ve kaydetme (ekran artık ayrı bir WebRTC fabrikası kullanıyor)

## 6.3.0 — Misafir erişimi

- [x] **1.** Bilgisayar: süreli kayıt, izin listesi, girişin atılması, süre bitince kapanma, denetim günlüğü
- [x] **2.** Telefon ajanı: aynı kurallar, her yayında telefonun sahibinin onayı
- [x] **3.** Misafir kodu ve süre seçimi, kalan süre, misafirin sade cihaz sayfası

Misafir akışı iki ajanla da (Go wine altında, Android çekirdeği JVM'de) gerçek bağlantı üzerinden uçtan uca denendi: eşleşme, kalan süre, izinsiz isteklerin reddi, iptalde bağlantının kapanması.

### Elle denenecekler
İkinci bir telefon ya da bilgisayar gerekir.
- [ ] Bilgisayarda 15 dakikalık misafir kodu → ikinci telefondan bağlanma → yalnız **Yayını başlat** görünmesi, dokunmanın işe yaramaması, göstergede "(misafir)" yazması
- [ ] Telefonda misafir kodu → izleyen her başlattığında telefonda onay sorulması
- [ ] Süre dolunca görüntünün kapanması ve listeden silinmesi; süre dolmadan **İptal et**
- [ ] Misafir bağlıyken bilgisayarı yeniden başlatma → kalan sürenin sürmesi
- [ ] Zaten eşleşmiş telefonla misafir kodunu girme → "zaten eşleşmiş"; eski yetkisinin kalması
- [ ] Sıkı modda misafir kodunun reddedilmesi

**Eski sürüme dönecekseniz** önce misafirleri **İptal et** ile kaldırın: 6.3.0'dan eski sürümler süreyi bilmez ve kayıtlı misafiri tam yetkili sayar.

## 6.4.0 — Sesli komut

- [x] **1.** Türkçe ve İngilizce cümle çözümleyicisi, cihaz ve uygulama adı bulma
- [x] **2.** Dinleme penceresi, tehlikeli eylemlerde onay, 30 saniyelik iptal süresi
- [x] **3.** Android konuşma tanıması ve mikrofon izni

### Elle denenecekler
- [ ] "Bilgisayarı kilitle"; ilk seferde mikrofon izni; izni reddedince çıkan yazı
- [ ] "Bilgisayarı kapat" → soru → **Kapat** → "Kapatmayı iptal et"
- [ ] "Sesi yüzde 30 yap", "sonraki şarkı", "Spotify'ı aç" (kendi uygulamalarınızla)
- [ ] İki bilgisayar varken adını söyleyerek ve söylemeden
- [ ] Uçak modunda Wi-Fi açıkken (internet yok): çevrimdışı tanıma ya da açıklayan hata
- [ ] Gürültüde ve alçak sesle; yanlış anlaşılan cümleleri not edin, kurallar ona göre genişletilir

## 6.4.1 — Telefonun erişim noktasında ekran yayını

**Neden:** Android, telefonun kendi kurduğu ağı (`swlan0`) `ConnectivityManager` ağları arasında bildirmez. WebRTC bu listede olmayan arayüzden aday toplamaz; bilgisayara yalnız hücresel adres (`rmnet0`) önerildiği için bağlantı kurulamazdı.

- [x] **1.** `LocalInterfaces`: sistemin bildirmediği, özel IPv4 adresli yerel arayüzler; şebeke, VPN ve kapalı arayüzler dışarıda kalır
- [x] **2.** `HotspotNetworkDetector`: bunları WebRTC'nin listesine ekler; izleme, telefonun ekranı, kamera ve kol aynı yolu kullanır
- [x] Telefonda denendi (2026-12-25, Galaxy A34): bilgisayar telefonun erişim noktasındayken bilgisayarın ekranı açıldı

## 6.4.2 — Tamamen kapatınca çökme

**Neden:** Ağdaki cihazları bulan `bonsoir_windows` 7.3.1, kapanışta eklentisi silinirken Flutter motoruna yeniden dokunuyor. Motor o sırada kapanmış olduğundan uygulama `flutter_windows.dll` içinde çöküyordu.

- [x] **1.** `desktop-app/pubspec.yaml`: eklenti, hatayı gideren üst kaynak commit'ine sabitlendi (`d25efc4`). Bu düzeltmeyi içeren bir sürüm yayımlanınca sabitleme kaldırılır
- [x] `--quit` ile beş kapanış: çıkış kodu 0, 0,3 – 1,0 saniye, olay günlüğünde çökme yok. Aynı denemede 6.4.0 yine çöktü
- [x] `installer/release.ps1` baştan sona geçti; `rc_core`, `desktop-app` ve `mobile-app` testleri geçti, `rc_ui`'da yalnız bilinen `phone_bluetooth_light.png` kalıyor
- [ ] 6.4.2'yi bilgisayara kurma (şimdi 6.4.0 kurulu). 6.4.0 kapanırken son bir kez çökebilir; kurulumdan önce kapatılıp sürecin bitmesi beklenmeli

## 6.4.3 — Güvenlik ağının kurulumu

**Neden:** Uygulama motoru network-guard'ın v1.0.0 sürüm sayfasından indiriyordu; o depoda hiç yayın yoktu. Sunucu 404 verince kurulum "Bu sürüm indirme sayfasında bulunamadı." yazıp duruyordu (`netguard-setup/status.json`: `download`).

- [x] **1.** Kurulan motor 1.1.0 (network-guard `ce89d5f`): sürüm, adres ve SHA-256 `driversetup/guard.go`'da, sürüm `GuardInstaller.kt`'de
- [x] **2.** Sözleşme kopyası (`protocol/netguard`) aynı commit'ten; `messages.json` değişmedi. `netguard_ui` zaten bu commit'teydi
- [x] Köprü 1.1.0 motorunun çekirdeğiyle geçti (`TestRealEngine`)
- [ ] network-guard [v1.1.0'ı yayımlama](https://github.com/ismail-cankaya/network-guard/blob/feature/1.1-standalone-app/docs/release.md); yayımlanana kadar **Kur** aynı hatayı verir
- [ ] Yayından sonra bilgisayarda **Kur** (önce geri yükleme noktası)
- [ ] Yayından sonra telefonda **Kur**

## 6.5.0 — Dijital denge eklentisi

Tasarım ve davranış değişmedi; kod [digital-balance](https://github.com/ismail-cankaya/digital-balance) deposuna taşındı.

- [x] **1.** Ajan: köprü (`internal/digitalbalance`), parola ve onay anahtarı (`internal/parent`), eski verinin bir kez taşınması; eski motor çıkarıldı
- [x] **2.** Ekranlar `digital_balance_ui` paketinden; `rc_ui` yalnız bağlantıyı, Yönetici Modu'nu ve parola sayfalarını verir
- [x] **3.** Kurma ve kaldırma: Ayarlar → Bu PC'ye erişim → Dijital denge (`driversetup/balance.go`)
- [x] **4.** Telefonun çocuk modu `digital_balance_phone` paketinden
- [x] Geçiş, 6.4.3'ün kendi koduyla üretilmiş veritabanıyla sınandı: kurallar, profiller, parola, anahtar, kullanım kaydı
- [x] digital-balance [v1.0.0](https://github.com/ismail-cankaya/digital-balance/releases/tag/v1.0.0) yayımlandı (2026-12-28)
- [ ] Gerçek cihazda: [elle denenecekler](https://github.com/ismail-cankaya/digital-balance/blob/release/1.0.0/docs/manual-tests.md)

## 6.5.1 — Dijital denge kurulu değilken de görünür

6.5.0'da motor kurulu değilken ajan `balance.limit`'i `unsupported` bildiriyordu; bölüm eşli cihazlardan kalkıyor, kurma yeri yalnız bilgisayarın Ayarlar'ında kalıyordu.

- [x] **1.** Ajan: `balance.limit` motor kurulu değilken de `available`; uzaktan `balance.get` motorun durumunu döner
- [x] **2.** Cihazın Dijital denge bölümü kurulu olmadığını ve nasıl kurulacağını yazar
- [x] **3.** Cihazlar sayfasında Dijital denge satırı: bilgisayarda kurma sayfasını, telefonda bilgisayarın bölümünü açar
- [x] **4.** Kurulum ekranında Dijital denge ve Güvenlik ağı tikleri, varsayılan işaretli ([ADR-0100](../adr/0100-plugins-in-setup.md)); uygulama içinden güncellemede kurulmazlar
- [ ] Gerçek cihazda: kurulum ekranındaki tikler iki eklentiyi kurar; telefonda bölüm görünür; bilgisayarda Cihazlar → Dijital denge → **Kur**; sınırlar geri gelir

## 6.5.2 — Dijital denge ekranlarının yeni tasarımı

Önce cihaz, sonra kişi, sonra ayar. Ekranlar digital-balance 1.1.0'dadır: [eski yer, yeni yer tablosu](https://github.com/ismail-cankaya/digital-balance/blob/feature/1.1.0-redesigned-screens/docs/screens-1.1.md).

- [x] **1.** `ManagedDeviceBar`: sayfanın üstünde yönetilen cihaz ve durumu; dokununca cihaz seçilir. Bağlantı yokken ve bölüm kullanılamıyorken de durur
- [x] **2.** Telefonda kişi ve başlıkları ayrı sayfa; geniş pencerede solda kişiler, sağda sekmeler
- [x] **3.** 2 saat ve özel süre; motor 1.0.0 yalnız 15, 30 ve 60 dakika kabul ettiği için onunla görünmez
- [x] **4.** Her değişiklikten sonra hangi cihaza ve kişiye gittiği yazılır
- [x] Motor [v1.1.0](https://github.com/ismail-cankaya/digital-balance/releases/tag/v1.1.0) yayımlandı (2026-12-28); 6.5.3 onu kurar, 6.5.2 1.0.0'ı kurar
- [ ] Gerçek cihazda: telefonda ve bilgisayarda bütün başlıklar; cihaz ve kişi değiştirme; süre verme

## 6.5.3 — Güvenlik ağı ekranlarının yeni tasarımı

Kurallar beş başlığa ayrıldı: Özet, Siteler, Zaman, Kişiler, Koruma ve yönetim. Ekranlar network-guard 1.2.0'dadır: [eski yer, yeni yer tablosu](https://github.com/ismail-cankaya/network-guard/blob/feature/1.2.0-redesigned-screens/docs/screens-1.2.md).

- [x] **1.** `ManagedDeviceBar` Güvenlik ağında da: bağlantı ve yetki yazar, cihaz seçtirir. Motoru kurulu olmayan cihaz seçilemez
- [x] **2.** Telefonda başlıklar ayrı sayfa, geniş pencerede sekme ve iki sütun
- [x] **3.** Son 24 saatte engellenen denemelerin grafiği; süreli izinde 2 saat ve en çok 1 günlük özel süre
- [x] **4.** Cihaz kapalıyken bekleyen değişiklikler görünür, tek tek vazgeçilir
- [x] **5.** Kurulan Dijital denge motoru 1.1.0 (`driversetup/balance.go`); sözleşme kopyası (`protocol/digitalbalance`) aynı commit'ten
- [ ] Gerçek cihazda: Dijital denge 1.0.0'dan 1.1.0'a **Güncelle**; sınırlar kalmalı
- [ ] Gerçek cihazda: bütün başlıklar telefonda ve bilgisayarda; özel süre; kapalı cihazda bekleyen değişiklik

Kurulan Güvenlik ağı motoru 1.1.0'da kalır; yeni ekranlar onunla çalışır.

## 6.5.4 — Silindirle süre seçimi

İsmail'in isteği (2026-12-29): saat ve dakika ayrı listeler olmasın, alarmdaki gibi kaydırılarak seçilsin; yazılar kaymasın. Ekranlar digital-balance `fix/1.1.1-wheel-time-picker` dalındadır.

- [x] **1.** Günlük sınır, günlere göre süre, özel ek süre, çocuk modu süresi, kullanım ve ödev saatleri ve tatil günleri kaydırılan silindirle seçilir; "Sınır yok" ve bugünkü alt ve üst sınırlar sürer
- [x] **2.** Parmak, fare tekerleği, klavye (oklar, rakamlar, Enter) ve ekran okuyucu
- [x] **3.** Seçenek düğmelerinin yazıları sığmayınca düğmeler liste olur; kelime ortasından bölünmez
- [x] **4.** Otomasyon kuralının saati de aynı silindirle seçilir
- [ ] Gerçek cihazda: silindir telefonda parmakla ve TalkBack'le, bilgisayarda fare ve klavyeyle; büyük yazıda

digital-balance 1.1.1 yayımlanmadı ve motoru değişmedi; uygulama yayımlanmış 1.1.0'ı kurar.

## 6.6.0 — Yeni alt menü

İsmail'in seçimi (2026-12-30): alt menüde Ekran yerine Cihazlar, ortada bugünkü tam ekran menüyü açan tuş ([ADR-0036](../adr/0036-ui-navigation-and-theming.md) madde 10).

- [x] **1.** Telefonda alt menü: Cihazlar, Dosyalar, Menü, Denge, Ayarlar. Orta tuşta seçili cihazın adı yazar; aynı tuş kapatır. Sol üstteki menü düğmesi her sayfada
- [x] **2.** Aktarımlar Dosyalar'ın ikinci görünümü; süren aktarım sayısı sekmede. Bu cihaz Ayarlar'ın en üstünde
- [x] **3.** Dosyalar ve Denge seçili cihazda açılır. Cihaz seçili değilse sorulur (tek cihaz varsa o açılır); desteklemiyorsa nedeni ve öbür cihazlar yazar
- [x] **4.** Bilgisayarda Dosyalar, Dijital denge ve Ayarlar yan menünün altında
- [ ] Gerçek cihazda: cihaz değiştirince Dosyalar o cihazda açılmalı; orta tuş ve TalkBack; büyük yazı

## 6.6.1 — Menü ve cihaz sayfası

- [x] **1.** Menünün en üstünde cihazlar: seçince menü kapanmaz, işlevler o cihaza geçer. Alt menüde olan dört satır (Tüm cihazlar, Aktarımlar, Bu cihaz, Ayarlar) menüden kalktı
- [x] **2.** Cihaz sayfasında Ekran ve en sık dört işlev; "Bütün işlevler" menüyü açar. Sistem ve cihaz bilgisi kapalı durur, dokununca açılır. Cihazın üstündeki şeritten başka cihaza geçilir (yatay telefonda yer olmadığından yalnız menüde)
- [x] **3.** Okunmamış mesaj sayısı orta tuşta
- [ ] Gerçek cihazda: menüden cihaz değiştirme; telefon yönetirken dört kutu; yatay ekran

## 6.6.2 — Anlaşılır süre sınırı uyarısı

- [x] **1.** Onay penceresi kimin sınırı olduğunu yazar: "ismail hesabında sınır yok, ama kardes hesabında süre sınırı var". Başlıkta yapılacak iş yazar ("Yeni cihaz eklemek için onay gerekiyor")
- [x] **2.** Onaylayabilecek yönetici hesabının adı dolu gelir; birden çoksa altında seçenek olarak durur. Parola her zaman sorulur, koruma değişmedi (protokol §5.18, [ADR-0074](../adr/0074-child-screen-and-transparency.md) kural 3)
- [x] **3.** Eşleştirme kodunun süresi "Kod 4:59 geçerli" diye yazılır, süre sınırıyla karışmaz
- [ ] Gerçek bilgisayarda: sınır kardeşin hesabındayken cihaz ekleme; önerilen adla ve parolayla onay; etki alanı ya da Microsoft hesabı

## 6.6.3 — Sade Dijital denge ve "Kardeşime verdim"

Dijital denge ekranları 1.2.0 ile. Motor değişmedi; bilgisayardaki 1.1.0 motoruyla çalışır.

- [x] **1.** Kişi sayfası: kalan süre, "15 dk ver", "Şimdi kilitle", dört ayar (Günlük süre, Kullanım saatleri, Süre dolunca, Uygulamalar). Kalanı "Diğer ayarlar"da; sınırsız kişide "Süre koy". Bilgisayarın geniş ekranında sekmeler durur
- [x] **2.** "Bu hesabı kardeşim de kullanıyor": ortak hesap, sahibinin süresini saymama ve ortak profil tek adımda kurulur, parola bir kez sorulur. Kardeşin hesabındaki kurallar profile taşınır, süre tek toplam olur
- [x] **3.** "Kardeşime verdim" / "Geri aldım": kişi sayfası, tepsi menüsü ve telefonun hızlı ayar düğmesi. Bağlı kardeş yeniden sorulmaz ([ADR-0071](../adr/0071-child-in-use-mode.md) kural 8, [ADR-0073](../adr/0073-child-profiles.md) kural 3)
- [x] **4.** Denge sekmesinin üstünde bilgisayarlar ve "Bütün bilgisayarlarda bugün"
- [ ] Gerçek bilgisayarda: iki hesapta tek toplam süre, tepsi ve telefon düğmesinden verme, parolayla geri alma, süre dolunca kararma

## 6.6.4 — Geçişler

- [x] **1.** Ana sayfaya dönünce başlık, cihaz şeridi ve düğmeler birlikte gelir. İşlemci ve bellek için yer baştan ayrılır, son okunan değer yazılı kalır. Cihaz şeridi ilk karede seçili cihazdadır
- [x] **2.** Sekme: eski solar, yeni yerinde belirir (0,2 sn). Sayfa: sağdan hafif kayar (0,25 sn), geri dönerken ters yön (0,2 sn)
- [x] **3.** Menü soldan gelir, arkası kararır (0,25 sn). Pencere telefonda alttan, bilgisayarda ortadan açılır (0,2 sn)
- [x] **4.** Sistemde animasyon kapalıysa uygulamada da kapalıdır. Sayfaların yeri ve içeriği değişmedi
- [ ] Gerçek telefonda ve bilgisayarda: geçişlerin akıcılığı, sekmeler arasında hızlı gidip gelme, ekran görüntüsü açıkken geri dönme

## 6.6.5 — Yeni simge

- [x] **1.** Lacivert zeminde bilgisayar ekranı, içinde fare imleci, önünde telefon. Telefonda (yuvarlak ve tek renkli simge dahil), görev çubuğunda, masaüstünde, saatin yanında ve kurulum programında aynı çizim
- [x] **2.** 16, 20 ve 24 pikselde imleç daha büyük, çizgiler piksele oturur
- [x] **3.** Uygulama adı, paket kimliği, eşleşmeler ve ayarlar değişmedi
- [ ] Gerçek telefonda ve bilgisayarda: ana ekran, görev çubuğu, masaüstü kısayolu ve saatin yanındaki simge

## 6.6.6 — Tam ekran video

- [x] **1.** Dosyalar'da açılan videoda tam ekran düğmesi. Telefon kendiliğinden yan döner, dik çekilmiş video dik kalır. Video kaldığı yerden sürer
- [x] **2.** Düğmeler 3 saniye sonra kaybolur, dokununca gelir. Ekran okuyucu açıksa kaybolmaz
- [x] **3.** Bilgisayarda çift tık ve F açar, Esc çıkar. Fare oynayınca düğmeler gelir
- [x] **4.** Geri tuşu önce tam ekrandan çıkar. Oynat, duraklat ve sarma aynı
- [ ] Gerçek telefonda ve bilgisayarda: yan ve dik video, otomatik döndürme kapalıyken dönüş, iki ekranlı bilgisayarda tam ekran

## 6.6.7 — Sade yazılar

- [x] **1.** Uygulamada, Dijital dengede, kurulum programında, Android bildirimlerinde ve bilgisayardaki izin pencerelerinde yazılar kısaldı: en çok iki kısa cümle, noktalı virgül, uzun çizgi ve parantez içi bilgi yok
- [x] **2.** Başlığı yeten 17 açıklama kaldırıldı ("Kullanım saatleri" satırınınki dahil)
- [x] **3.** Silme, parola ve izin uyarıları kaldı. Kaybolacak bir şey varsa açıkça yazar
- [x] **4.** "Sen" diye yazılmış yerler "siz" oldu, İngilizcesi de aynı anlamda sadeleşti. Çocuğun kendi sayfası "sen" diye kaldı
- [ ] Dijital denge motorunun beş uyarısı motorun sonraki sürümüyle gelir
- [ ] "Kardeşime verdim" gibi kişiye özel sözler 7.0.0'da değişir

## Telefonda ikinci deneme (2026-12-25, Galaxy A34; bilgisayar telefonun erişim noktasında, bilgisayarda 6.4.0)

Geçti:
- Dosya: tek dosya (özet aynı) ve klasör indirme; paylaş ekranından uzun Türkçe adlı dosya gönderme (6.4.0).
- Klasör eşitleme: yukarıda işaretlenen beş madde (6.4.0).
- Ekran: bilgisayarın ekranı 6.4.1 ve 6.4.2'de açıldı.
- Ekran kaydı: telefondan bilgisayarı izlerken kayıt, bilgisayarda "KAYDEDİLİYOR" yazısı, 37 saniyelik MP4 bilgisayarda sorunsuz çözüldü (6.4.1). Video telefonda açılmadı.
- Sesli komut: "sesi yüzde otuz yap" (49 → 30) ve sessizlikte "Bir şey duyamadım" (6.4.1).
- Misafir (telefona, bilgisayardaki deneme istemcisiyle, 6.4.2): 15 dakikalık kod, iki yanda aynı onay kodu, kalan 899 saniye; dosya, sistem bilgisi, bildirim ve kayıt istekleri reddedildi; yayın isteğinde telefonda onay istendi, yanıt verilmeyince yayın açılmadı.

Bulunan, düzeltilmeyen hatalar:
- **Ekran paylaşımı onayı kapanmıyor:** istek 60 saniyede zaman aşımına uğruyor, Android'in onay penceresi ekranda kalıyor; uygulamayı yeniden kurmak da kapatmadı. Geç verilen onay yayını başlatmaz.
- **Paylaş penceresinden sonra donma:** pencere kapanınca ana ekran yarım çizili kaldı; uygulama yeniden başlayınca düzeldi. Bir kez görüldü, nedeni bilinmiyor (6.4.0).
- **Gereksiz mobil veri uyarısı:** bilgisayar telefonun erişim noktasındayken her aktarımda ve eşitlemede "Mobil veri kullanılsın mı?" soruluyor.
