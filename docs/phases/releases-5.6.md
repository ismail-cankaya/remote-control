# 5.6 sürümleri — çocuklar için dijital denge

İsmail 2026-12-24'te planı onayladı ("Plan uygun başlayabilirsin", "Kur ve başla. Soru sormadan sen yönet süreci"). Geliştirme bulutta yapılır; ara kararlar planın önerilerine göre verilir ve ADR'ye yazılır.

## Çalışma kuralları

- Her sürüm kendi `feature/<sürüm>-<ad>` dalında; testler geçince `--no-ff` ile `release/5`'e. `test` ve `main` kullanıcının onayını ister. Force push yapılmaz.
- Özellik bitmeden arayüzde görünmez. Her karar için ADR, her sürüm için "Elle denenecekler".
- İmza anahtarı ve `key.properties` depoya girmez; depo herkese açıktır.
- Bulutta denenemeyen: Windows kurulum dosyası, gerçek Windows, gerçek telefon, Android uygulamasının paketlenmesi (Android SDK yok; kod yalnız tür denetiminden geçer).

## Sürümler

| Sürüm | Ne getirir | Dal | Derleme | ADR | Durum |
|---|---|---|---|---|---|
| 5.6.1 | Ortak hesapta sınır, parola isteyen karartma, ebeveyn parolası | `feature/5.6.1-shared-account-limits` | 87 | 0070 | 👀 |
| 5.6.2 | "Şimdi çocuk kullanıyor" | `feature/5.6.2-child-in-use-mode` | 88 | 0071 | 👀 |
| 5.6.3 | Her güne ayrı süre, okul gecesi, hafta sonu, tatil | `feature/5.6.3-per-day-limits` | 89 | 0072 | 👀 |
| 5.6.4 | Çocuk profilleri, yaşa göre hazır ayarlar | `feature/5.6.4-child-profiles` | 90 | 0073 | 👀 |
| 5.6.5 | Çocuk ekranı, "Ne görülüyor?" | `feature/5.6.5-child-screen` | 91 | 0074 | 👀 |
| 5.6.6 | Koruma rehberi, hizmet kapalı kaldı bildirimi | `feature/5.6.6-protection-guide` | 92 | 0075 | 👀 |
| 5.6.7 | Telefondan ara ver, devam et, süre ver | `feature/5.6.7-parent-quick-actions` | 93 | 0076 | 👀 |
| 5.6.8 | İzinli ve engelli uygulamalar | `feature/5.6.8-app-allow-list` | 94 | 0077 | 👀 |
| 5.6.9 | Yeni uygulama onayı | `feature/5.6.9-new-app-approval` | 95 | 0078 | 👀 |
| 5.6.10 | Uygulama kategorileri | `feature/5.6.10-app-categories` | 96 | 0079 | 👀 |
| 5.6.11 | Ödev modu | `feature/5.6.11-homework-mode` | 97 | 0080 | 👀 |
| 5.6.12 | Haftalık özet | `feature/5.6.12-weekly-summary` | 98 | 0081 | 👀 |
| 5.6.13 | Mola ve göz dinlendirme | `feature/5.6.13-breaks` | 99 | 0082 | 👀 |
| 5.6.14 | Kazanılan süre | `feature/5.6.14-earned-time` | 100 | 0083 | 👀 |
| 5.6.15 | Birden çok bilgisayarın özeti | `feature/5.6.15-multiple-computers` | 101 | 0084 | 👀 |
| 5.6.15 | Gözden geçirme düzeltmeleri | `fix/5.6.15-review-fixes` | 102 | 0076, 0082 | 👀 |

5.6.16 (telefonun kendi çocuk modu) [5.9.0](releases-5.8.md) olarak yapıldı; Samsung Kids denemesi orada.

## 5.6.1 — Ortak hesapta süre sınırı

- [x] **1.** Sınır motoru: ortak hesap, ebeveyn parolası, seçim, deneme sayacı
- [x] **2.** Kararan ekranda parola kutusu ve seçenekler
- [x] **3.** `balance.share`, `balance.password`, Yönetici Modu'nda ebeveyn parolası, denetim günlüğü
- [x] **4.** Uygulamada **Ortak hesap** anahtarı, ebeveyn parolası bölümü; sınır konamayan yerde açıklama
- [x] **5.** Telefona bildirim: parola sıfırlandı, karartma kapatıldı
- [x] **6.** Protokol (§5.18, §5.23, §13), ADR-0070, kılavuz, sürüm, test

### Sonuç
Testler: Go'nun Linux'ta koşan paketleri (`-race`) geçti, Wine'da `agent`, `authz`, `shade`, `alerts` geçti; `rc_core` 240 (1 atlandı), `rc_ui` 828, masaüstü 27, mobil 37, Kotlin `agent-core` 356.

Bulut ortamından kalan, bu sürümden önce de kalan testler: `rc_ui`'de 2 altın görüntü (yazı çizimi farkı), masaüstünde Windows yolu isteyen 2 test, Wine'da `TestProcessListReturnsProcesses`, `TestCallEndsWithItsConnections`, `TestShadeWindowCoversMonitors`.

- Kararan ekran gerçek Windows'ta **denenmedi**; pencere testi Wine'da da kalıyor.
- Android uygulamasındaki bildirim kodu yalnız tür denetiminden geçti; çözümlediği ileti `agent-core` testinde.
- Eklendi: eşleşmiş cihaz yokken "yalnız telefondan sıfırlansın" seçilemez, son cihaz silinirse geçersiz olur.

### Elle denenecekler
- [ ] Kendi hesabını ortak yap, 5 dakika koy; ekran kararsın, parolayla açılsın
- [ ] Dört seçeneğin her biri; **Ben kullanıyorum**'un kilitte, uykuda ve 30 dakika sonra bitmesi
- [ ] Yanlış parola, 5 yanlıştan sonra bekleme; bu sırada telefondan Yönetici Modu
- [ ] Ebeveyn parolası koyma, değiştirme, kaldırma, unutma; telefona gelen bildirim
- [ ] Yalnız PIN kullanan ve parolasız Windows hesabı; Microsoft hesabı
- [ ] Görev Yöneticisi'nden karartmayı kapatma: geri gelmesi ve bildirim
- [ ] Birden çok monitör, farklı ölçekleme, tam ekran oyun üzerinde parola kutusu
- [ ] Türkçe Q klavyede özel karakterli parola
- [ ] Kararan ekranda **Hesap değiştir** ve **Bilgisayarı kapat**

## 5.6.2 — "Şimdi çocuk kullanıyor"

- [x] **1.** Sayaç: ebeveyn kullanırken süre işlemez, sınır uygulanmaz
- [x] **2.** `balance.childOnly`, `balance.childOn`, `balance.childOff`; açılınca yerel Yönetici Modu kapanır
- [x] **3.** Uygulamada iki anahtar, tepsi menüsünde satır, telefonda hızlı ayar düğmesi
- [x] **4.** Protokol, ADR-0071, kılavuz, sürüm, test

### Sonuç
Testler: Go Linux paketleri ve Wine'da `agent`, `authz`, `shade`, `alerts` geçti; Kotlin 357; tepsi menüsü testi Wine'da geçti. Kalanlar 5.6.1'deki ortam testleriyle aynı.

- `flutter_window.cpp` bulutta derlenmedi (Flutter Windows başlıkları yok); telefon düğmesi yalnız tür denetiminden geçti.

### Elle denenecekler
- [ ] Ortak hesapta **Benim sürem sayılmasın**'ı aç; kendi kullanımında sürenin durduğunu gör
- [ ] Tepsi menüsünden aç, uyarıyı gör; yeniden tıklayınca sayfa açılsın ve parola sorulsun
- [ ] Telefonda hızlı ayarlara **Çocuk kullanıyor** düğmesini ekle ve aç; bilgisayar kapalıyken de dene
- [ ] Çocuk kullanırken yeniden başlat: açık kalsın
- [ ] Kararan ekranda **Ben kullanıyorum**: kapansın

## 5.6.3 — Güne göre süre ve tatiller

- [x] **1.** Sayaç: günlerin kendi süresi, tatil günlerinin hafta günü
- [x] **2.** `balance.save` `dayMinutes`, `balance.holidays`
- [x] **3.** Uygulamada üç gün düzeni, okul gecesi düğmesi, **Tatiller** bölümü
- [x] **4.** Protokol, ADR-0072, kılavuz, sürüm, test

### Sonuç
Sayaç testleri tatilden önceki günü, tek günlük tatili ve gece yarısını aşan saatleri kapsar. Kalanlar 5.6.1'deki ortam testleriyle aynı.

### Elle denenecekler
- [ ] Bugüne 1 saat, yarına 2 saat koy; gece yarısından sonra yeni sürenin geldiğini gör
- [ ] Okul gecesi düzenini doldur, saatleri değiştir, kaydet
- [ ] Bugünü tatil yap: cumartesinin süresi görünsün; tatili kaldır
- [ ] 5.5.0 ya da 5.6.1 telefonla sınırı değiştir: günlerin süresi kalsın

## 5.6.4 — Çocuk profilleri

- [x] **1.** Profil hesabı, Windows hesabına bağlama, süre ve sınırların profile işlemesi
- [x] **2.** `balance.kidSave`, `kidRemove`, `profile`; `childOn` ile çocuk seçimi
- [x] **3.** Uygulamada **Çocuklar**, kimin kullandığı sorusu, yaşa göre önerilen ayarlar
- [x] **4.** Protokol, ADR-0073, kılavuz, sürüm, test

### Sonuç
İki kardeşin aynı hesapta ayrı süresi, yetkisiz geçişin reddi ve yeniden açılış testlidir. Çocukların yaşı ve sayısı bilinmediğinden öneriler dört yaş aralığı için hazırlandı.

### Elle denenecekler
- [ ] İki çocuk ekle, ortak hesapta birini seç, süresini doldur, ekran kararsın; ötekine geçince açılsın
- [ ] Çocuk kullanırken başka çocuğa geç: Yönetici Modu istensin
- [ ] Önerilen ayarları uygula, sonra bir günü değiştir
- [ ] Ayrı standart hesabı profile bağla, sınır orada uygulansın
- [ ] Tepsi menüsündeki **Şimdi çocuk kullanıyor** iki çocukta sayfayı açsın

## 5.6.5 — Çocuk ekranı

- [x] **1.** Yerel kanalda başkasının kullanımını gizleme
- [x] **2.** **Sürem ve kurallarım** sayfası, ek süre isteği, **Ne görülüyor?**
- [x] **3.** Tepsi menüsünden açma
- [x] **4.** Protokol, ADR-0074, kılavuz, sürüm, test

### Sonuç
Gizleme serviste, sayfa uygulamada testlidir; tepsi menüsü Wine'da denendi. `flutter_window.cpp` burada derlenemedi.

### Elle denenecekler
- [ ] Çocuğun hesabında Dijital denge sayfasını aç: yalnız kendi kullanımı görünsün
- [ ] **Göster**'e bas, Yönetici Modu'nu aç: öteki hesaplar gelsin, süre dolunca yine gizlensin
- [ ] Tepsi menüsünde kalan süreye bas: **Sürem ve kurallarım** açılsın
- [ ] Çocukla sayfayı okuyun; anlaşılmayan cümle varsa not et

## 5.6.6 — Koruma rehberi

- [x] **1.** Hizmetin kapalı kaldığı süre: günlük ve telefon bildirimi
- [x] **2.** Sınırsız yeni hesap bildirimi, açık kapı listesi
- [x] **3.** **Koruma** sayfası ve adımlar
- [x] **4.** Protokol, ADR-0075, kılavuz, sürüm, test

### Sonuç
Uyku, yeniden başlatma, kapalı bilgisayar ve güncelleme ayrımı testlidir. Güvenli Mod denenemedi.

### Elle denenecekler
- [ ] Hizmeti 5 dakika durdur, başlat: telefona dakikasıyla bildirim gelsin
- [ ] Bilgisayarı gece kapat ya da uyut: bildirim gelmesin
- [ ] Yeni bir Windows hesabı aç: bildirim gelsin, **Koruma**'da görünsün; sonra sil
- [ ] **Koruma**'daki adımla Windows iznini şifre soracak yap; **Koruma** uyarısı kalksın
- [ ] Güvenli Mod'da aç: sınır çalışıyor mu, not et

## 5.6.7 — Telefondan hızlı işlemler

- [x] **1.** Ara ver, devam et, istek gelmeden süre ver
- [x] **2.** Her işlemde şifre ya da imza; bilgisayarda doğrulama
- [x] **3.** Telefonda parmak iziyle onay
- [x] **4.** Protokol, ADR-0076, kılavuz, sürüm, test

### Sonuç
Yinelenen, değiştirilen ve başka telefondan gelen imzalar testte reddedildi. Parmak izi penceresi ve Keystore burada yalnız tür denetiminden geçti.

### Elle denenecekler
- [ ] **Ara ver**: şifre sorsun, bilgisayar birkaç saniyede kararsın; **Devam et** ile açılsın
- [ ] Yönetici Modu açıkken de her işlem yeniden şifre sorsun
- [ ] **Parmak iziyle onayla**'yı aç, **Süre ver** → 15 dakika: parmak izi istesin
- [ ] Parmak izinden vazgeç: şifre sorulsun
- [ ] Telefona yeni parmak izi ekle: şifreye dönmeli
- [ ] Ara verilmişken bilgisayarı yeniden başlat: ekran yine kararsın

## 5.6.8 — İzinli ve engelli uygulamalar

- [x] **1.** Engelli uygulama ve yalnız izinliler; öne gelince karartma
- [x] **2.** Şifreyle o uygulamaya geçici izin
- [x] **3.** Uygulama listesi sayfası, yaşa göre öneri; çocuk sayfasında görünür
- [x] **4.** Protokol, ADR-0077, kılavuz, sürüm, test

### Sonuç
Seçim, geçici izin, sistem programları ve yardımcı kapalıyken davranış testlidir. Gerçek oyun ve Store uygulamasıyla denenemedi.

### Elle denenecekler
- [ ] Bir oyunu engelle: öne gelince birkaç saniyede kararsın, **Uygulamayı küçült** ile masaüstüne dönülsün
- [ ] Kararan ekranda şifreyle 30 dakika aç; yalnız o uygulama açılsın
- [ ] **Yalnız izin verdiklerim açılsın**: Dosya Gezgini, Ayarlar, Başlat menüsü ve bu program açık kalsın
- [ ] Store uygulaması (Hesap Makinesi) ve tarayıcıdan kurulan bir uygulama ile dene
- [ ] Tam ekran oyunda karartma görünsün

## 5.6.9 — Yeni uygulama onayı

- [x] **1.** Bilinen uygulamalar; sonradan gelen uygulama kapalı
- [x] **2.** Kararan ekranda **İzin iste**, telefona bildirim, yanıt
- [x] **3.** Uygulama listesi sayfasında üç durum, yaşa göre öneri
- [x] **4.** Protokol, ADR-0078, kılavuz, sürüm, test

### Sonuç
Bilinenler, istek, izin, ret ve hizmetin yeniden başlaması testlidir. Gerçek kurulum ve telefon bildirimi denenemedi.

### Elle denenecekler
- [ ] Çocuğun hesabı açıkken **Yeni uygulama izin ister**'i seç: bugünkü uygulamalar açılmaya devam etsin
- [ ] Yeni bir oyun kur ve aç: ekran kararsın, **İzin iste** çıksın
- [ ] Telefona bildirim gelsin; dokununca süre sayfası açılsın; **İzin ver** deyince ekran açılsın
- [ ] Başka bir uygulamada **Engelle** de: ekranda istek düğmesi kalmasın
- [ ] Uygulama güncellenince yeniden izin istemesin

## 5.6.10 — Uygulama kategorileri

- [x] **1.** Oyun, video, sohbet, ders; tahmin ve elle düzeltme
- [x] **2.** Kategoriye ortak süre
- [x] **3.** Kategori sayfası, sınır düğmesi
- [x] **4.** Protokol, ADR-0079, kılavuz, sürüm, test

### Sonuç
Tahmin, ortak sayım, düzeltmenin geçmişe uygulanması ve yeniden başlama testlidir. Tahmin listesi gerçek bir çocuk bilgisayarında denenmedi.

### Elle denenecekler
- [ ] **Oyunlar**'a kısa süre koy, iki ayrı oyunda böl: toplam dolunca uygulansın
- [ ] **Uygulama kategorileri**nde evdeki uygulamalara bak; yanlış tahminleri not et
- [ ] Bir uygulamanın kategorisini değiştir: bugünkü süre yeni kategoriye geçsin
- [ ] 5.6.9 telefonla bak: kategori sınırı "Oyunlar" uygulaması gibi görünsün

## 5.6.11 — Ödev saati

- [x] **1.** Gün ve saat seçimi; o saatlerde yalnız ders uygulamaları
- [x] **2.** Kararan ekranda bitiş saati; bugün atlama
- [x] **3.** Hesap sayfasında satır, çocuk sayfasında görünür
- [x] **4.** Uygulama kapatınca öteki Yönetici Modu oturumları kapanıyor (5.6.8'in eksiği)
- [x] **5.** Protokol, ADR-0080, kılavuz, sürüm, test

### Sonuç
Saatler, ardışık aralıklar, izinli oyun, kategori değişince açılma, atlama ve bitiş testlidir. Gerçek uygulamalarla denenemedi.

### Elle denenecekler
- [ ] Birkaç dakika sonrasına ödev saati koy: oyun kararsın, Word açılsın
- [ ] Kararan ekranda bitiş saati doğru olsun; bitince ekran kendiliğinden açılsın
- [ ] Tarayıcıyı Ders yap: ödev saatinde açılsın
- [ ] **Bugün uygulama** de: oyun açılsın, ertesi gün yeniden kararsın

## 5.6.12 — Haftalık özet

- [x] **1.** Yedi günün süresi, ek süreler, uygulamalar, kategoriler; önceki haftalar
- [x] **2.** Hizmetin kapalı kaldığı süre eksik olarak yazıyor
- [x] **3.** Telefonda sayfa; çocuk kendi özetini bilgisayarda görür
- [x] **4.** Protokol, ADR-0081, kılavuz, sürüm, test

### Sonuç
Toplamlar, gece yarısını kapsayan boşluk, önceki hafta ve gizlilik testlidir. Haftalarca birikmiş gerçek kayıtla denenmedi.

### Elle denenecekler
- [ ] Telefonda **Haftalık özet**: bugünün süresi ana sayfadakiyle aynı olsun
- [ ] Ek süre ver: o günün altında yazsın
- [ ] Hizmeti birkaç dakika durdurup başlat: "Kayıt eksik" görünsün
- [ ] Çocuk hesabında kendi özeti açılsın, ebeveyninki görünmesin

## 5.6.13 — Mola ve göz dinlendirme

- [x] **1.** 20-20-20 hatırlatması
- [x] **2.** Mola hatırlatması ve zorunlu mola; önceden uyarı, bitiş saati
- [x] **3.** Telefonda ayar, çocuk sayfasında görünür
- [x] **4.** Protokol, ADR-0082, kılavuz, sürüm, test

### Sonuç
Sayaç, ara verince sıfırlanma, film, kilitleme, şifreyle erteleme testlidir. Bildirimin tam ekran oyunda görünmesi denenemedi.

### Elle denenecekler
- [ ] Göz dinlendirmeyi aç: 20 dakika sonra bildirim gelsin, düğmesiz ve kısa olsun
- [ ] 30 dakikada bir zorunlu mola koy: bir dakika önce haber versin, ekran kararsın, saatinde açılsın
- [ ] Molada bilgisayarı kilitle ve aç: mola sürsün
- [ ] Şifreyle 30 dakika aç: mola yarım saat gelmesin

## 5.6.14 — Görevle kazanılan süre

- [x] **1.** Görev listesi: ad, süre, her gün ya da bir kez, eklendiği sınır
- [x] **2.** Çocuk bildirir, ebeveyn onaylar; telefona bildirim
- [x] **3.** Haftalık özette ek süre
- [x] **4.** Protokol, ADR-0083, kılavuz, sürüm, test

### Sonuç
Onaysız süre verilmemesi, aynı gün ikinci onay, ret, yeniden başlatma ve ertesi gün testlidir. Bildirimin gerçek telefonda görünmesi denenemedi.

### Elle denenecekler
- [ ] Çocuğa 20 dakikalık günlük görev yaz; çocuk hesabında tepsiden sayfayı aç, **Bitirdim** de: telefona bildirim gelsin, süre henüz artmasın
- [ ] Telefondan onayla: bilgisayarda "Ek süre verildi" çıksın, kalan süre 20 dakika artsın
- [ ] Süre dolup ekran kararmışken telefondan görevi onayla: ekran açılsın
- [ ] Reddet: çocuk sayfasında "Onaylanmadı" yazsın

## 5.6.15 — Birden çok bilgisayarın özeti

- [x] **1.** Bütün bilgisayarlarda bugün sayfası, aynı adlı çocukların toplamı
- [x] **2.** Ulaşılamayan ve desteklemeyen bilgisayar açıkça yazılır
- [x] **3.** Ortak süre araştırması (yapılmadı, ADR-0084)
- [x] **4.** ADR-0084, kılavuz, sürüm, test

### Sonuç
Toplama kuralı, ulaşılamayan bilgisayar ve satırın yalnız birden çok bilgisayarda görünmesi testlidir. İki gerçek bilgisayarla denenemedi.

### Elle denenecekler
- [ ] İki bilgisayar eşleşmişken Cihazlar sayfasında **Bütün bilgisayarlarda bugün** görünsün; ikisinin süreleri ve toplamı doğru olsun
- [ ] Bir bilgisayarı kapat: "Ulaşılamadı" yazsın, öbürü görünmeye devam etsin
- [ ] Hesaba dokun: o bilgisayarın Dijital denge sayfası açılsın

## 5.6.15 (derleme 102) — Gözden geçirme düzeltmeleri

5.6.1 – 5.6.15 birlikte denendi. Motor hataları önce kalan bir testle gösterildi, sonra düzeltildi (`internal/balance/review_test.go`).

**Dışarıda bırakan ya da yanlış kapatan**
- Hesap ara verilmişken ortak olmaktan çıkarılınca tek hesaplı bilgisayarda ekran parola kutusu olmadan karanlık kalıyordu; yalnız telefon açabiliyordu. Ara artık kendiliğinden biter.
- Yardımcı süreç uyarı gösteremediğinde zorunlu mola hiç gelmiyordu.
- Mola, ödev ve ara karartmasında parola kutusu bir an kayboluyordu.
- "Ara ver" ekranında girilen parola, arkadaki engelli uygulamayı da açıyordu.
- Hesap sınırlı bir profile bağlanınca, parolası sorulmadan açılmış Yönetici Modu kapanmıyordu.

**Sınır ve sayaç**
- Kategorisi sınırlı uygulamaya ayrı sınır konunca kategori sınırı siliniyordu.
- Listeden seçilen masaüstü uygulamasının kategorisi, uygulama dosyasından tanınınca geçmiyordu; süresi de kategoriye sayılmıyordu.
- Uykuda geçen süre moladan sayılmıyordu.
- Aynı hesabın ikinci oturumunda mola ekranı çıkmıyordu.
- Yalnız ödev saati olan hesapta saat dilimi düzeltilemiyordu.
- Haftalık özete bakmak, hesabı adsız kaydediyordu.

**Arayüz**
- Çocuk profilinin kullanım saatinde, hizmetin reddettiği kilit ve uyku seçenekleri çıkıyordu.
- Parmak izi iptal edilince ekrandaki liste eskisine dönüyordu.
- Bir uygulama için istenen süre, öbür uygulamanın karartmasında da "bekliyor" görünüyordu.
- İzinli ve engelli uygulamaların sırası yeniden başlatınca değişiyordu.

**Yeni testler**
- `TestRandomCombinations`: rastgele kural ve işlem dizileri, üç tür bilgisayar. Kararan ekranın her an açılabildiğine ve yeniden başlatmanın durumu değiştirmediğine bakar. Depoda 12 dizi koşar; bir kez 210 diziyle geçti.
- Interop: çocuk profili ve 5.6 kuralları gerçek Go hizmetine karşı.

**5.6'dan önce de kalan testler**

| Test | Neden | Kanıt |
|---|---|---|
| Wine `TestCallEndsWithItsConnections` | Bulut kabuğunun C yerelinde "ş" içeren klasör açılamıyor | `LC_ALL=C.UTF-8` ile geçiyor |
| Wine `TestProcessListReturnsProcesses` | En az 10 süreç bekler, Wine'da 7–8 var | 5 süreç daha açılınca geçiyor |
| Wine `TestShadeWindowCoversMonitors` | Wine başka masaüstündeki pencereyi görünmez sayıyor, pencereyi 2 saniyede kapatıyor | Kendi masaüstünden görünür; düz bir pencere de 2 saniyede kapanıyor |
| Masaüstü `file_opener_windows_test`, `download_sink_windows_test` | `\` Linux'ta klasör ayırıcı değil | Windows Dart'ıyla Wine'da ikisi de geçiyor |
| `phone_bluetooth_light.png` | Bu ortamın yazı çizimi farklı | Görüntüyü üreten commit'te de aynı oranla kalıyor |
| `pc_overview_light.png` | Görüntü eskiydi: Genel Bakış'a Dijital denge kartı eklenmişti | Bakılıp yenilendi, geçiyor |

Hiçbir test kapatılmadı ya da gevşetilmedi.

### Elle denenecekler
- [ ] Tek hesaplı bilgisayarda hesabı ortak yap, telefondan ara ver, sonra ortak hesabı kapat: ekran birkaç saniyede açılsın
- [ ] Oyun kategorisine sınır koy, sonra bir oyuna ayrı sınır koy: ikisi de listede kalsın
- [ ] Zorunlu mola açıkken bilgisayarı mola süresinden uzun uyut: dönünce mola hemen istenmesin

## Bulut ortamı

- Go (`go.mod`'daki sürüm) ve Flutter 3.50.2, resmî arşivden. Metin eklenince `packages/rc_ui` içinde `flutter gen-l10n`.
- Windows paketleri Linux'ta Wine 9 ve Xvfb ile koşar (`apt install wine64 xvfb`). Depo dışında bir sarmalayıcı:

  ```sh
  #!/bin/sh
  # winexec.sh; WT = saniye sınırı
  exec env -i LC_ALL=C.UTF-8 PATH=/usr/bin:/bin HOME=/tmp/wh WINEPREFIX=/tmp/wp WINEDEBUG=-all \
    timeout ${WT:-300} xvfb-run -a /usr/lib/wine/wine64 "$@" 2>/dev/null
  ```

  `env -i` gerekir, büyük ortam değişkenleri Wine'ı düşürüyor. Kullanımı (`windows-agent` içinde):

  ```sh
  GOOS=windows go test -exec /yol/winexec.sh ./internal/authz | tr -d '\r'
  ```

- `balance` testleri Linux'ta koşulur; Wine'da `TestLockWithoutHelper`, `TestRulePriority` ve `TestSystemReads` kalır.
- Gerçek servisle interop: `rc-testagent` Windows hedefine derlenir, `GO` değişkenine `go run` yerine onu Wine'da çalıştıran bir betik verilir (ilk iki bağımsız değişkeni atar, `/tmp/…` yollarını `Z:\tmp\…` yapar, yalnız `{` ile başlayan satırları geçirir). Wine UDP rotası seçemediği için `internal/netutil/netutil.go`, `go build -overlay` ile yalnız bu derlemede `127.0.0.1` döndürür.

  ```sh
  GO=/yol/go-wine.sh RC_INTEROP_AGENTS=go dart test --run-skipped -t interop \
    -N "dijital denge" test/interop/interop_test.dart
  ```
- Kotlin `agent-core`: Android SDK olmadan, yalnız o modülü içeren geçici bir Gradle projesiyle koşar (`LC_ALL=C.UTF-8`). Maven Central 429 verirse Google'ın yansısı kullanılır.
- Android uygulaması (`mobile-app/android/app`): SDK olmadan yalnız tür denetimi. Geçici bir Kotlin/JVM projesi; bağımlılıklar `org.robolectric:android-all`, Flutter gömme kütüphanesi (`download.flutter.io`), `webrtc-sdk` ve `androidx.lifecycle:lifecycle-common`; `R` ve `FileProvider` yerine üretilmiş taslak.
- `desktop-app/windows/runner/tray.cpp` ve testi mingw ile derlenip Wine'da koşar: `x86_64-w64-mingw32-g++ -std=c++17 -DUNICODE -D_UNICODE -DNOMINMAX -static tray.cpp test/tray_test.cpp -lshell32 -ladvapi32 -luser32 -lgdi32`.
