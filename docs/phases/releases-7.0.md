# 7.x sürümleri

Her sürüm bir öncekinin üstünde, kendi dalında yapılır. Hiçbiri yayımlanmadı.

| Sürüm | Ne getirir | Dal | Derleme | ADR | Durum |
|---|---|---|---|---|---|
| 7.0.0 | Denetlediklerim | `feature/7.0.0-supervised-people` | 136 | 0101 | 👀 |
| 7.1.0 | Bu bilgisayarı kime veriyorsunuz? | `feature/7.1.0-give-to-person` | 137 | 0102 | 👀 |
| 7.2.0 | Video inerken oynar | `feature/7.2.0-video-streaming` | 138 | 0103 | 👀 |
| 7.2.1 | Fotoğrafın önce küçük hali | `feature/7.2.1-photo-preview` | 139 | 0104 | 👀 |
| 7.3.0 | Hızlı tuşları düzenleme | `feature/7.3.0-quick-keys` | 140 | — | 👀 |
| 7.4.0 | Verdiğin hesapta ayar kilidi | `feature/7.4.0-settings-lock` | 141 | 0105 | 👀 |
| 7.4.1 | Kendi hesabını verirken kilit | `feature/7.4.1-own-account-lock` | 142 | 0106 | 👀 |
| 7.4.2 | İzin iste ve kurtarma | `feature/7.4.2-lock-permission` | 143 | 0107 | 👀 |
| 7.4.3 | Telefonda ayar kilidi | `feature/7.4.3-android-lock` | 144 | 0108 | 👀 |
| 7.4.4 | Seçili işlevleri kilitleme | `feature/7.4.4-lock-functions` | 145 | 0109 | 👀 |
| 7.4.5 | Uygulamanın tamamını kilitleme | `feature/7.4.5-lock-app` | 146 | 0110 | 👀 |
| 7.5.0 | Telefonda günlük süre | `feature/7.5.0-phone-daily-limit` | 147 | 0111 | 👀 |
| 7.5.1 | İki bilgisayarda ortak süre | `feature/7.5.1-shared-time` | 148 | 0112 | 👀 |
| 7.5.2 | Tarayıcı oyunları ve siteler | `feature/7.5.2-browser-sites` | 149 | 0113 | 👀 |
| 7.6.0 | Parmak iziyle onay | `feature/7.6.0-fingerprint-approval` | 150 | 0114 | 👀 |
| 7.6.1 | Canlı ekranda parmak izi | `feature/7.6.1-screen-fingerprint` | 151 | 0114 | 👀 |
| 7.7.0 | Kullanım saatleri sayfası | `feature/7.7.0-usage-hours` | 152 | — | 👀 |
| 7.7.1 | Tamamen kapalı gün | `feature/7.7.1-closed-days` | 153 | — | 👀 |
| 7.7.2 | Ödev saati ve telefon aynı sayfada | `feature/7.7.2-shared-hours-page` | 154 | — | 👀 |
| 7.7.3 | Dijital denge 1.8.0 kurulumu | `feature/7.7.3-balance-engine-1.8.0` | 155 | — | 👀 |
| 7.8.0 | Ekranı yakınlaştırma | `feature/7.8.0-screen-zoom` | 156 | — | 👀 |
| 7.8.1 | Gerçek fareyi takip | `feature/7.8.1-follow-pc-cursor` | 157 | [0115](../adr/0115-cursor-position.md) | 👀 |
| 7.9.0 | Sormadan görüşme | `feature/7.9.0-call-without-prompt` | 158 | [0116](../adr/0116-call-without-prompt.md) | 👀 |
| 7.9.1 | Görüşmeye sormadan ekleme | `feature/7.9.1-add-media-without-prompt` | 159 | [0116](../adr/0116-call-without-prompt.md) | 👀 |
| 7.10.0 | Kapatmadan önce şifre | `feature/7.10.0-password-for-shutdown` | 160 | [0117](../adr/0117-password-for-shutdown.md) | 👀 |
| 7.10.1 | Öteki kapatma yolları | `feature/7.10.1-block-other-shutdown-paths` | 161 | [0117](../adr/0117-password-for-shutdown.md) | 👀 |
| 7.10.2 | Dijital denge 1.9.0 kurulumu | `feature/7.10.2-balance-engine-1.9.0` | 162 | — | 👀 |

## 7.0.0 — Denetlediklerim

- [x] **1.** Kişi listesi: ekleme, düzenleme, silme. Ad zorunlu, yaş aralığı isteğe bağlı. Sınırı olan Windows hesapları da listede, ötekiler ayrı başlıkta
- [x] **2.** Yaşa göre okul günü ve hafta sonu süresi dolu gelir, kaydetmeden değiştirilir. Yaş yoksa sınır konmaz
- [x] **3.** Windows hesabı kişiye bağlanır. Sınırları, görevleri, bugünkü ve ek süresi, kaydı tek işlemde geçer (Dijital denge 1.3.0, `balance.adopt`)
- [x] **4.** Kişi silinince ne kaybolacağı yazar: sınırlar, kayıt, kendi hesabındaki sınır
- [x] **5.** Kişiye özel sözler kalktı: **Birine ver**, **Geri al**, **Bu hesabı başkası da kullanıyor**. Telefonun hızlı ayar düğmesi **Bilgisayarı ver**
- [ ] Dijital denge v1.3.0'ı yayımlama ([adımlar](https://github.com/ismail-cankaya/digital-balance/blob/feature/1.3.0-supervised-people/docs/release.md)). Yayımlanana kadar **Kur** ve **Güncelle** çalışmaz, kurulu motor çalışmayı sürdürür
- [ ] Gerçek bilgisayarda: 1.1.0'dan 1.3.0'a **Güncelle**, sınırlar ve profiller kalmalı
- [ ] Gerçek bilgisayarda: sınırı olan hesabı kişiye çevirme, kalan süre aynı kalmalı
- [ ] Gerçek bilgisayarda: iki hesapta tek toplam süre, süre dolunca kararma, kişiyi silme

Kişiyi seçerek bilgisayarı verme 7.1.0'dadır.

## 7.1.0 — Bu bilgisayarı kime veriyorsunuz?

- [x] **1.** Dijital dengenin en üstünde bilgisayarı kimin kullandığı yazar. **Birine ver** kişileri listeler, seçilenin süresi hemen başlar. Yeni kişi oradan da eklenir
- [x] **2.** İlk verişte ebeveyn parolası konur, ayrı bir ayar gerekmez. Verilmişken **Başkasına ver** ve **Geri al** görünür
- [x] **3.** Saatin yanındaki menüde **Birine ver** altında kişiler adıyla durur, başkasındayken **Geri al** görünür. 7.0.0'da orada kalmış olan "Kardeşime verdim" yazısı kalktı
- [x] **4.** Telefonun **Bilgisayarı ver** düğmesi birden çok kişi varsa kime verildiğini sorar
- [ ] Gerçek cihazda: telefondan, bilgisayardan, düğmeden ve tepsiden birer kez verme ve geri alma

Dijital denge motoru değişmedi (1.3.0).

## 7.2.0 — Video inerken oynar

- [x] **1.** Video ilk parçalar gelince başlar, gerisi arkada iner. Altında ne kadar indiği yazar, çubukta inen yerler görünür
- [x] **2.** İnmemiş yere atlayınca orası hemen istenir
- [x] **3.** Kapatınca inme durur. İnen parça bir gün saklanır, yeniden açınca oradan sürer
- [x] **4.** Bağlantı kopunca **Tekrar dene** kalınan yerden açar
- [x] **5.** Oynatıcının açamadığı tür bütünüyle iner ve başka uygulamada açılır. Yer yoksa video kaydedilmeden oynar
- [x] Windows'un video okuyucusuyla (Media Foundation) denendi: 60 saniyelik mp4, saniyede 2 MB, başlangıç ve iki atlama
- [ ] Gerçek cihazda: telefonda ve bilgisayarda uzun bir video, atlama, kapatıp yeniden açma, Bluetooth köprüsü

Yalnız izleyen cihazın güncellenmesi yeter.

## 7.2.1 — Fotoğrafın önce küçük hali

- [x] **1.** 256 KB'tan büyük fotoğrafın küçük hali hemen görünür, altta inme çubuğu durur. Aslı inince aynı yerde değişir, yakınlaştırma bozulmaz
- [x] **2.** Yan çekilmiş fotoğraf doğru yönde gelir
- [x] **3.** Karşıdaki cihaz eski sürümse ya da resim saydamsa eskisi gibi inmesi beklenir
- [ ] Gerçek cihazda: telefondaki ve bilgisayardaki büyük fotoğraf, Bluetooth köprüsüyle de

İki cihaz da güncellenmeli.

## 7.3.0 — Hızlı tuşları düzenleme

- [x] **1.** Ana sayfada tuşların üstünde **Düzenle** vardır. 2, 4 ya da 6 tuş seçilir, sıra tutup sürükleyerek ya da oklarla değişir
- [x] **2.** Diğerleri'nde artıya basınca o tuş ana sayfadaki son tuşla yer değiştirir. **Varsayılana dön** bugünkü dört tuşu getirir
- [x] **3.** Düzen bütün cihazlarda aynıdır. Cihazda olmayan işlevin yerine sıradaki gelir
- [ ] Gerçek telefonda: 6 tuş, sürükleme, uygulamayı kapatıp açma

Yalnız telefonda. Bilgisayardaki kutular değişmedi. Karar belgesi gerekmedi, yalnız telefondaki bir tercih eklendi.

## 7.4.0 — Verdiğin hesapta ayar kilidi

- [x] **1.** Bilgisayarın ayarlarında **Ayar kilidi** vardır. Standart hesaplar seçilir, **Onay iste** ile bilgisayara sorulur
- [x] **2.** Bilgisayarda ebeveyn parolasıyla bir kez onaylanır. Parola yoksa aynı pencerede Windows yöneticisiyle konur
- [x] **3.** Kilitli hesap ekrandayken uzaktan kontrol kapatılamaz, ayarlar ve eşleşmeler değişmez. Yalnız ebeveyn parolası açar, Windows parolası açmaz
- [x] **4.** Kilidi kuran cihaz hesapları yeniden sormadan değiştirir ve kilidi kaldırır. Bilgisayarda ebeveyn parolasıyla da kalkar
- [x] **5.** Kural serviste uygulanır, uygulamanın ekranına bağlı değildir. Her adım denetim günlüğüne yazılır
- [ ] Gerçek cihazda: standart hesapta kilitleme, reddetme, ebeveyn parolasıyla açma, başka hesaba geçme, telefonun eşleşmesini kaldırma

İki cihaz da güncellenmeli.

## 7.4.1 — Kendi hesabını verirken kilit

- [x] **1.** **Ayar kilidi** listesinde Dijital denge'den verilen hesap da vardır. Kilit **Birine ver** ile başlar, geri alınca biter
- [x] **2.** Kilitliyken Windows parolanız ayarları açmaz, ebeveyn parolası açar
- [x] **3.** Verilen hesap yöneticiyse sayfa uyarır ve standart hesap açmanın adımlarını yazar
- [x] **4.** Dijital denge'nin gerçek motoruyla otomatik denendi: verme, Windows parolasının geçmemesi, ebeveyn parolasıyla geri alma
- [ ] Gerçek cihazda: kendi hesabını verme, bilgisayarı yeniden başlatma, geri alma

Bilgisayar ve telefon güncellenmeli. Dijital denge 1.3.0 yeterli.

## 7.4.2 — İzin iste ve kurtarma

- [x] **1.** Kilitli ayara dokununca **İzin iste** çıkar. Telefona bildirim gelir, **10 dk izin ver** ya da **Reddet** seçilir
- [x] **2.** İzin sürerken ayarlar parolasız açılır. Kilidi kaldırmaya ve telefonun eşleşmesini silmeye yetmez
- [x] **3.** 12 haneli kurtarma kodu bir kez gösterilir, bilgisayarda kilidi kaldırır
- [x] **4.** Yedek yönetici eklenir. Kayıp cihazın yetkisi yedekten silinir
- [x] **5.** Kilit bilgisayarda kaldırılınca yönetenlere bildirim gider
- [ ] Gerçek cihazda: bildirim, izin süresinin bitmesi, telefon kapalıyken kodla açma, yedekten yetki silme

Bilgisayar ve telefon güncellenmeli.

## 7.4.3 — Telefonda ayar kilidi

- [x] **1.** Telefon da kilitlenir, telefonda bir kez onaylanır
- [x] **2.** Kilitliyken uzaktan kontrolü kapatma, paylaşım ayarları ve eşleşmeler izin ya da kurtarma kodu ister
- [x] **3.** İzin gelince yarım kalan işlem kendiliğinden sürer
- [x] **4.** Kilidin engelleyemedikleri sayfada açıkça yazar
- [x] **5.** Kilitli telefona 24 saat ulaşılamazsa ya da eşleşmesi kalkarsa yöneten telefona bildirim gelir
- [ ] Gerçek cihazda: ikinci telefonda onay, kilit, izin, kodla açma, bildirimler

İki telefon da güncellenmeli.

## 7.4.4 — Seçili işlevleri kilitleme

- [x] **1.** Kilit sayfasında altı işlev tek tek seçilir, sonradan onaysız değişir
- [x] **2.** Seçilen işlev kilitli cihazdaki uygulamada açılmaz, yerinde kimin kilitlediği ve **Aç** görünür
- [x] **3.** İzin, ebeveyn parolası ya da kurtarma kodu işlevi de açar, süre bitince yeniden kapanır
- [x] **4.** Sesli komut, ana ekran kısayolları ve telefondan dosya paylaşma da kilide uyar
- [ ] Gerçek cihazda: iki işlevi kilitle, öbürleri çalışsın

İki cihaz da güncellenmeli.

## 7.4.5 — Uygulamanın tamamını kilitleme

- [x] **1.** Kilit sayfasında **Uygulamanın tamamı** seçilir, sonradan onaysız değişir
- [x] **2.** Kilitli cihazda hangi sayfa açık olursa olsun yalnız **Uygulama kilitli** ekranı kalır
- [x] **3.** İzin verilince uygulama kaldığı sayfadan sürer, süre bitince yeniden kapanır
- [x] **4.** Bilgisayarda ebeveyn parolası, telefonda kurtarma kodu da açar
- [x] **5.** Yöneten cihaz ekranı görmeye ve ayarları değiştirmeye devam eder
- [ ] Gerçek cihazda: telefondan bilgisayarı, bilgisayardan telefonu kilitle

İki cihaz da güncellenmeli.

## 7.5.0 — Telefonda günlük süre

- [x] **1.** Telefonda çocuk modu parolası konup **Süreyi başka cihazdan ayarla** açılır
- [x] **2.** Eşli cihazda Dijital dengeden telefon seçilir: günlere göre süre, kullanım saatleri, her zaman açık uygulamalar
- [x] **3.** Kapanmadan 5 ve 1 dakika önce haber, sonra kapatan ekran. Arama ve seçilen uygulamalar açık kalır
- [x] **4.** Ek süre ve **Bugün sınır yok** uzaktan ya da telefonda parolayla verilir
- [x] **5.** Tarihi ileri almak ve telefonu yeniden başlatmak süreyi yenilemez
- [ ] Gerçek telefonda: kısa bir süre koy, dolmasını bekle, bilgisayardan süre ver. Bir gün pil tüketimine bak

İki cihaz da güncellenmeli. Dijital denge motoru değişmedi, yalnız ekran ve telefon paketleri 1.5.0 oldu.

## 7.5.1 — İki bilgisayarda ortak süre

- [x] **1.** Kişinin **Süre** sayfasında **Başka bilgisayar ekle**: bilgisayar ve oradaki kişi seçilir, günlük süre ikisinde aynı olur
- [x] **2.** İki bilgisayar geçen süreyi yarım dakikada bir kendi aralarında bildirir, kumanda kapalıyken de
- [x] **3.** Birinden verilen ek süre ikisinde de geçer
- [x] **4.** Süre bir bilgisayarda değişince öbürüne de yazılır. Ulaşılamazsa hangisinde değişmediği söylenir
- [x] **5.** Biri kaldırınca öbüründen de kalkar
- [ ] Gerçek iki bilgisayarda: birinde 5 dakika kullan, öbüründe kalan süre azalsın

Dijital denge motorunun 1.6.0 sürümünü ister. O sürüm yayımlanana kadar **Kur** 1.3.0 indirir ve bu bölüm görünmez.

## 7.5.2 — Tarayıcı oyunları ve siteler

- [x] **1.** Bilinen oyun, video, sohbet ve ders siteleri tarayıcıdan ayrı sayılır, kategori sınırlarına girer
- [x] **2.** Uygulama seçerken site adresi yazılır: süre, engel, istisna ya da kategori
- [x] **3.** Kapalı sitede ekran kararır ve **Sekmeyi kapat** düğmesi çıkar
- [x] **4.** Ödev saatinde ders siteleri açık, bilinen oyun ve video siteleri kapalıdır
- [x] **5.** Bilinmeyen ve seçilmeyen siteler kaydedilmez
- [x] **6.** Chrome ve Edge'de adres okuma ve sekme kapatma gerçek tarayıcıyla sınandı
- [ ] Gerçek kullanımda: Oyunlara 1 dakika koy, poki.com aç, ekran kararınca sekmeyi kapat. Firefox denenmedi

Dijital denge motorunun 1.7.0 sürümünü ister. O sürüm yayımlanana kadar **Kur** 1.3.0 indirir, siteler tarayıcıya sayılır.

## 7.6.0 — Parmak iziyle onay

- [x] **1.** Telefonda **Ayarlar > Uygulama > Parmak iziyle onay**. Yol: parmak izi veya telefon şifresi, ya da yalnız parmak izi
- [x] **2.** Her bilgisayar parolayı bir kez sorar, sonra Yönetici Modu isteyen işler parmak iziyle onaylanır
- [x] **3.** Bilgisayar anahtarı hangi parolanın tanıttığını hatırlar. Sınır ya da kilit sonradan konursa yeten parola bir kez daha sorulur
- [x] **4.** Ebeveyn parolası değişince eskisiyle tanıtılmış anahtarlar geçmez
- [x] **5.** Parmak izi okunmazsa ya da vazgeçilirse parola penceresi açılır
- [x] Eşleşme kaldırılınca telefonun anahtarı da silinir (önceden kalıyordu)
- [ ] Gerçek telefonda: süre değiştir, bir eşleşmeyi aç, Yönetici günlüğüne gir. Yanlış parmakla ve bilgisayar kapalıyken de dene

İki cihaz da güncellenmeli.

## 7.6.1 — Canlı ekranda parmak izi

- [x] **1.** Yayında yönetici izni gerekince parola yerine parmak izi sorulur, onaylanınca yayın aynı yerden sürer
- [x] **2.** Onay penceresi uygulamayı duraklatsa da yayın kapanmaz
- [x] **3.** Dijital dengede hızlı işlemi ya da Güvenlik ağını parolayla açmak telefonu tanıtır, sonraki onay parmak iziyledir
- [x] **4.** Dijital denge ve Güvenlik ağındaki eski parmak izi anahtarları **Ayarlar > Uygulama > Parmak iziyle onay**'ı da açar
- [x] **5.** Onay penceresinde bilgisayarın adı yazar
- [ ] Gerçek telefonda: canlı ekranda yönetici olarak açılmış bir pencereye dokun, parmak iziyle onayla

Yalnız telefonun güncellenmesi yeter, bilgisayar 7.6.0 olmalı.

## 7.7.0 — Kullanım saatleri sayfası

- [x] **1.** **Dijital denge > kişi > Kullanım saatleri** kendi sayfasında açılır: haftanın yedi günü, her günün saatleri çubukta
- [x] **2.** Güne dokununca **Saatli** ya da **Serbest** seçilir, birden çok aralık konur. Kesişenler birleşir
- [x] **3.** Bir gün öbür günlere kopyalanır: hafta içi, hafta sonu, hepsi ya da seçilen günler
- [x] **4.** Hazır **Okul düzeni** ve **Hepsi serbest**. Kopyalama, silme ve hazır düzen **Geri al** ile döner
- [x] **5.** Gece yarısını geçen aralık ertesi günün başında da görünür
- [x] **6.** Değişiklikler **Kaydet**'e kadar bekler, kaydetmeden çıkarken sorulur. Eski saatler korunur
- [ ] Gerçek bilgisayarda: yarın için iki aralık koy, aralarında ekranın karardığını gör

Yalnız ayarı yapan cihazın güncellenmesi yeter. En çok 20 farklı aralık kaydedilir, bir günü bütünüyle kapatmak 7.7.1'dedir.

## 7.7.1 — Tamamen kapalı gün

- [x] **1.** Günün sayfasında **Saatli** ve **Serbest** yanında **Kapalı**. O gün bilgisayar açılmaz, önceki geceden sarkan saat biter
- [x] **2.** Yedi günün hepsi kapatılamaz
- [x] **3.** En çok 60 farklı aralık (önce 20)
- [x] **4.** Motor 1.8.0'dan eskiyse **Kapalı** görünmez
- [x] **5.** Eski uygulama saatleri değiştirirse kapalı gün kapalı kalır
- [ ] Gerçek bilgisayarda: bugünü kapat, ekranın karardığını ve ne zaman açılacağını yazdığını gör. 15 dakika ver, açılsın

Motor değişti: digital-balance 1.8.0, kararı oradaki ADR-0013'te. Uygulamadaki **Kur** onu 7.7.3'ten sonra kurar.

## 7.7.2 — Ödev saati ve telefon aynı sayfada

- [x] **1.** **Ödev saati** haftalık sayfada açılır, aralığı olmayan günde **Ödev yok** yazar
- [x] **2.** Telefonun kullanım saatleri de gün gün konur, bir gün tamamen kapatılabilir
- [x] **3.** Telefondaki eski tek aralık güncellemeden sonra yedi güne de geçer
- [x] **4.** Telefondaki uygulama eskiyse saat görünür, değiştirmek için güncelleme istenir
- [x] **5.** Eski uygulama telefonun süresini değiştirince günlerin saatleri silinmez
- [x] **6.** Kapanan telefon ekranı ne zaman açılacağını yazar
- [ ] Gerçek telefonda: güncellemeden önce 08:00–21:00 koy, güncelle, yedi günde de aynı saati gör. Sonra bugünü kapat, ekran kapansın

Telefon ve onu yöneten cihaz güncellenmeli. Kararı digital-balance ADR-0014'te.

## 7.7.3 — Dijital denge 1.8.0 kurulumu

- [x] **1.** Dijital denge 1.8.0 GitHub'da yayımlandı (2027-01-01), indirilen dosyanın özeti derlemeyle aynı
- [x] **2.** **Kur** ve **Güncelle** artık 1.3.0 yerine 1.8.0'ı indirir
- [ ] Gerçek bilgisayarda: **Güncelle**'ye bas, sınırlar ve kişiler kalsın, kullanım saatlerinde **Kapalı** görünsün

Yalnız bilgisayarın güncellenmesi yeter. 7.5.1, 7.5.2 ve 7.7.1'in beklediği motor budur.

## 7.8.0 — Ekranı yakınlaştırma

- [x] **1.** Telefonda canlı ekran iki parmakla ya da **Yakınlaştırma** düğmeleriyle büyür, en çok 6 kat. **Sığdır** tamamını gösterir, **Doldur** boşlukları kapatır
- [x] **2.** **Alan seç**: çerçevelenen yer büyür ve sabit kalır
- [x] **3.** **Fareyi takip** ve **Sabit alan**. Touchpad'de takip, doğrudan dokunmada sabit alan seçili gelir. İkisinin seçimi ayrı hatırlanır
- [x] **4.** Sağ üstteki küçük harita görünen yeri gösterir, sürüklenince orası görünür
- [x] **5.** Büyütülmüşken dokunulan yer bilgisayarda aynı noktaya gider
- [x] **6.** İki parmakla kaydırma sürer. Parmakların arası açılırsa yakınlaştırma sayılır
- [x] **7.** Misafir de yakınlaştırır, tek parmağıyla görüntüyü sürükler
- [x] Touchpad'de imleç dikeyde de parmağı aynı oranda izler (önceden telefon dikken yavaştı)
- [ ] Gerçek telefonda: dik tutarken **Doldur**, küçük bir düğmeyi büyütüp dokun, iki parmakla sayfa kaydır

Yalnız telefonun güncellenmesi yeter. Görüntü bilgisayardan tam boy gelir, bilgisayarda bir şey değişmez.

## 7.8.1 — Gerçek fareyi takip

- [x] **1.** **Fareyi takip** açıkken bilgisayarın başındaki fareyi oynatınca da görüntü kayar
- [x] **2.** Touchpad imleci bilgisayardaki gerçek yerinden sürdürür
- [x] **3.** Fare başka ekrana geçince söylenir, **O ekrana geç** ile o ekran açılır
- [x] **4.** Yalnız izleyen misafir de fareyi takip edebilir
- [x] **5.** Bilgisayar eskiyse 7.8.0'daki gibi çalışır
- [ ] Gerçek cihazda: yakınlaştır, bilgisayarın kendi faresini oynat. İki ekran varsa fareyi öbürüne geçir

Telefon da bilgisayar da güncellenmeli.

## 7.9.0 — Sormadan görüşme

- [x] **1.** Bilgisayarda yeni ayar: **Sormadan görüşme**. Kapalı gelir, yalnız o bilgisayardan değişir
- [x] **2.** Ayar açık ve isteyenin Yönetici Modu açıkken görüşme sorulmadan başlar
- [x] **3.** Mikrofon ve kamera 5 saniyelik geri sayımdan sonra açılır. Görüşme uyarısı ve **Bitir** bu sırada da görünür, uyarı gösterilemezse görüşme başlamaz
- [x] **4.** Yönetici Modu kapalıyken istek şifre sormadan gider, bilgisayarda kabul sorulur
- [x] **5.** Bilgisayarda **Bitir**'e basılınca o cihaz 30 saniye yeniden isteyemez
- [x] **6.** Günlükte görüşmenin sorulmadan başladığı yazar
- [ ] Gerçek cihazda: sormadan başlayan görüşme, geri sayımda **Bitir**, kilitli ekran

Telefon da bilgisayar da güncellenmeli.

## 7.9.1 — Görüşmeye sormadan ekleme

- [x] **1.** Görüşme sırasında ses ve görüntü eklemek de aynı iki koşula bağlı: isteyenin Yönetici Modu ve bilgisayardaki **Sormadan görüşme** ayarı
- [x] **2.** Eklenecek olan 5 saniye şeritte yazar, sonra açılır. **Bitir** bu sırada görüşmeyi bitirir
- [x] **3.** Koşullar yoksa ekleme şifre istemeden gider ve bilgisayarda sorulur
- [x] **4.** Günlükte sorulmadan eklendiği yazar
- [x] **5.** Kullanım kılavuzunun görüşme bölümü yenilendi
- [ ] Gerçek cihazda: süren görüşmeye sormadan kamera ekleme

Telefon da bilgisayar da güncellenmeli.

## 7.10.0 — Kapatmadan önce şifre

- [x] **1.** **Dijital denge → Ebeveyn parolası** sayfasında **Kapatmadan önce şifre sor** ayarı. Kapalı gelir, telefondan da bilgisayardan da değişir
- [x] **2.** Ayar açıkken bütün ekran kararmışsa **Bilgisayarı kapat** ve **Hesap değiştir** şifre ister. Ebeveyn parolası yoksa seçilen Windows yöneticisinin şifresi sorulur
- [x] **3.** Doğru şifre yalnız o işi yapar. Süre eklenmez, ekran açılmaz
- [x] **4.** 5 yanlışta 5 dakika bekletir. Sayaç ekranı açma denemeleriyle ortaktır
- [x] **5.** Ayarı açmak ve kapatmak şifre ister. Şifresiz Windows hesabıyla açılamaz
- [x] **6.** Yalnız bir uygulama kararmışsa sorulmaz. Telefondan kapatma değişmedi
- [x] **7.** Günlükte ayarın değişmesi ve şifreyle kapatma yazar
- [ ] Gerçek cihazda: karartılmış ekrandan şifreyle kapatma ve hesap değiştirme

Dijital denge 1.9.0 gerekir. O kurulana dek ayar görünmez. Uygulamadaki **Güncelle** onu 7.10.2'den sonra indirir.

## 7.10.1 — Öteki kapatma yolları

Kapatma şifresi açıkken ve bütün ekran kararmışken:

- [x] **1.** Başlat menüsü açılınca odak karartma ekranına döner, kapatma seçenekleri kalkar
- [x] **2.** Ctrl+Alt+Del ve oturum açma ekranında kapatma, kilitleme ve kullanıcı değiştirme kalkar
- [x] **3.** Kasadaki düğmeye kısa basmak işe yaramaz
- [x] **4.** Windows'un eski ayarları önce diske yazılır. Süre gelince, doğru şifreden sonra, hizmet durup başlayınca ve kaldırılırken geri döner
- [x] **5.** Oturum kilitlenirse yalnız kapatma gizli kalır, başka hesaba geçilebilir
- [x] **6.** **Koruma** sayfasında nelerin engellendiği ve nelerin engellenemediği yazar
- [ ] Gerçek bilgisayarda: üç yolun kapanması ve ayarların geri dönmesi

Güç düğmesine basılı tutmak ve fişi çekmek engellenemez. Bunları yapan motordur, kararı digital-balance ADR-0016'da. Dijital denge 1.9.0 gerekir.

## 7.10.2 — Dijital denge 1.9.0 kurulumu

- [x] **1.** Dijital denge 1.9.0 GitHub'da yayımlandı (2027-01-01), indirilen dosyanın özeti derlemeyle aynı
- [x] **2.** **Kur** ve **Güncelle** artık 1.8.0 yerine 1.9.0'ı indirir
- [ ] Gerçek bilgisayarda: **Güncelle**'ye bas, sınırlar ve kişiler kalsın, **Ebeveyn parolası** sayfasında **Kapatmadan önce şifre sor** görünsün

Yalnız bilgisayarın güncellenmesi yeter. 7.10.0 ve 7.10.1'in beklediği motor budur.
