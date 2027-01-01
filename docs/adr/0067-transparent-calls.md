# ADR-0067: Şeffaf sesli ve görüntülü görüşme

- **Durum:** Kabul (4.0.0 ses, 4.1.0 görüntü, 4.2.0 ekran yayınıyla birlikte)
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (plan); ayrıntılar öneridir
- **Değişti:** madde 2 ve 8, 4.1.0 ve 4.2.0 eklerinin 2. maddeleri → [ADR-0116](0116-call-without-prompt.md)

## Bağlam
Yardım eden kişi, bilgisayar başındaki kişiyle konuşabilmeli. Bilgisayarın mikrofonu ise oradaki kişinin haberi ve kabulü olmadan hiçbir yoldan açılamamalı.

## Karar
1. **Ses doğrudan gider:** telefon ile masaüstü uygulaması arasında, `flutter_webrtc` ile. Servis sesi görmez; görüşmeyi başlatır, kabulü sorar, göstergeyi yönetir ve günlüğe yazar. STUN/TURN yoktur, yalnız yerel ağda çalışır.
2. **İstemek Yönetici Modu ister, kabul bilgisayardadır.** Yönetici Modu kabulü atlatmaz. Pencere kimin hangi ortamları istediğini yazar; 60 saniyede yanıt yoksa ret sayılır. Ret ya da yanıtsızlıktan sonra aynı cihaz 30 saniye bekler.
3. **Sıra değişmez:** kabul → gösterge → bilet → mikrofon. Servis tek kullanımlık bileti ancak gösterge açılınca verir. Masaüstü uygulaması mikrofonu yalnız biletin karşılığında gelen ortam listesine göre açar.
4. **Bitişte ters sıra:** gösterge, uygulama mikrofonu bıraktığını bildirene ya da bağlantısı kopana kadar açık kalır. 5 saniyede bildirmeyen uygulama kapatılır.
5. **Gösterge** "Mikrofon açık", yöneticinin adı ve **Bitir** düğmesini gösterir. Göstergeyi gizleme ayarı görüşmede geçersizdir. Gösterge ya da onu çizen yardımcı kapanırsa görüşme biter.
6. Kabul sorusu açıkken **uzaktan giriş kesilir**: klavye, fare, işaretçi ve ekran denetimi iletilmez. Yönetici kendi isteğini kabul edemez.
7. Kilit ekranında görüşme başlamaz; ekran kilitlenirse biter. Kilit durumu okunamazsa kilitli sayılır.
8. Ortamlar başta seçilir; sonra kapatılabilir, eklenmesi yeniden sorulur (4.2.0). Servis iki uçtan gelen SDP'nin yönünü kabul edilen ortamlarla karşılaştırır, fazlasını reddeder.
9. Aynı anda tek görüşme vardır. Bilgisayarın sesini dinleme görüşme boyunca durur; yoksa ses geri döner.
10. Hiçbir ses kaydedilmez. Günlüğe istek, kabul, kapatılan ortam ve bitiş nedeni yazılır.
11. Telefonda mikrofon izni yalnız **Ses gönder** seçiliyken sorulur; sürekli bildirimde **Bitir** vardır.

## Görüntü (4.1.0)
1. Dört ortam vardır: iki mikrofon, iki kamera. Hepsi tek tek ya da birlikte istenir.
2. **Ses ve görüntü bilgisayarda ayrı sorulur**; biri kabul edilip öteki reddedilebilir. İki sorunun toplam süresi 60 saniyedir. Yanıtlanmayan soru rettir.
3. Gösterge "Kamera açık" ya da "Kamera ve mikrofon açık" yazar. Mikrofon için geçerli sıra ve denetimlerin hepsi kamera için de geçerlidir.
4. **Açılamayan ortam görüşmeyi bitirmez**, yalnız o ortam kapanır ve iki tarafa nedeni yazılır. Bağlandıktan 8 saniye sonra hiç kare vermeyen kamera da açılamamış sayılır: kamera başka uygulamadaysa Android açılışta hata vermez.
5. **Kalite:** en çok 1280×720, 30 kare, 2,5 Mbit/sn. Zayıf bağlantıda WebRTC kareyi ve çözünürlüğü birlikte düşürür; kendi ölçümümüz yoktur.
6. Bilgisayarda birden çok kamera varsa görüşme penceresinden seçilir ve hatırlanır. Uygulamanın kendi sanal kamerası (ADR-0061) kendiliğinden seçilmez.
7. **Telefonun kamerasını aynı anda tek özellik kullanır.** "Telefonu kamera yap" açıkken görüntülü görüşme istenemez, görüşmede kamera açıkken de o başlatılamaz; ikisi de nedenini yazar.

## Ekran yayınıyla birlikte (4.2.0)
1. Görüşme ve ekran yayını ayrı bağlantılardır; biri biterken öteki sürer.
2. **Eklenen her ortam yeniden sorulur.** Sıra baştakiyle aynıdır: kabul → gösterge → ortam. Ret, görüşmeyi bitirmez; 30 saniye yeniden sorulamaz. Kapatılan ortam da ancak böyle açılır.
3. Ses kesilmesin diye bağlantı yeniden kurulmaz, aynı bağlantıda yeni teklif gider. Teklifi hep bilgisayar yapar ve önceki cevabı bekler.
4. **Tek şerit** bütün nedenleri yazar: "Mikrofon açık, ekranınız izleniyor". Ekranı başka cihaz izliyorsa adı ayrıca yazılır. "Göstergesiz bağlan" ile açılan yayın görüşme sürerken göstergesini geri açar, görüşme bitince eski hâline döner.
5. **Kabul penceresi yayında görünür ama uzaktan yanıtlanamaz.** Soru boyunca oyun kolu da boşta görünür: Steam gibi bir program kolu fareye çevirebilir.
6. Telefonda canlı ekranın üstünde küçük bir görüşme kutusu durur. Yalnız görüntü alanının içinde sürüklenir, yan panelle çakışmaz. Ortam ekleme ve görüşme isteme aynı yan panel düzenindedir.
7. Telefon, kamera ve mikrofon bildirimini kabulden önce, istek anında yeniler: Android bunları yalnız uygulama öndeyken kabul eder. Ortamın kendisi kabulden önce açılmaz.

## Deneme (2026-12-24)
Bu bilgisayarda ayrı bir deneme programıyla, iki uç aynı süreçte, gelen ses kısılarak:

| Seçim | Teklif / cevap yönü | Bilgisayarın / telefonun aldığı paket |
|---|---|---|
| Yalnız ses gönder | `recvonly` / `sendonly` | 97 / 0 |
| Yalnız ses al | `sendonly` / `recvonly` | 0 / 97 |
| İkisi | `sendrecv` / `sendrecv` | 96 / 96 |

Mikrofonun kapanması 35 – 39 ms sürdü. Yankı engelleme `flutter_webrtc`'nin Windows kaynağında açık gelir; hoparlörle gerçek yankı ve iki cihaz arasındaki bağlantı cihazda denenecek.

**Görüntü (4.1.0):** başında kimse yokken bilgisayarın kamerası açılmadı. Bağlantı, kaynak değiştirme, kare gelmeyen kaynağın bırakılması ve kalite sınırı gerçek kütüphaneyle, kare üretmeyen bir pencere kaynağıyla denendi. Gerçek kamera görüntüsü cihazda denenecek.

**Ortam ekleme (4.2.0):** aynı düzenle ekleme, kapatma ve yeniden açma art arda denendi. Bağlantı hiç kopmadı, yeniden anlaşma 47 – 352 ms sürdü, yönler her adımda doğruydu.

## Değerlendirilen Alternatifler
- **Sesi servisin yakalaması:** servis SYSTEM olarak çalışır; mikrofon izni ve Windows'un kendi mikrofon simgesi kullanıcıya görünmezdi. Yankı engellemeyi de biz yazardık.
- **Göstergeyi masaüstü uygulamasının çizmesi:** mikrofonu açan süreçle göstergeyi açan süreç aynı olurdu; biri çökerse öteki denetlenemezdi.

## Sonuçlar
- Olumlu: gösterge olmadan mikrofonun açıldığı yol yoktur; bu servis, yardımcı ve arayüz testlerinde ayrı ayrı denetlenir.
- **Sınır:** telefon Bluetooth klavye ve fare gibi bağlıysa (ADR-0041) Windows onu gerçek klavyeden ayıramaz; kabul penceresine basabilir. Bu bağlantı bilgisayarda elle eşlenmeyi gerektirir.
- **Sınır:** Windows'un güvenli masaüstü (UAC sorusu, Ctrl+Alt+Del) açıkken gösterge görünmez; kapanınca yine görünür.
- **Sınır:** telefondaki uygulama kapatılırsa görüşme biter.
- Ortamların kabulü servisin denetimindedir. Kullanıcının oturumunda çalışan başka programlar mikrofonu zaten kendileri açabilir; bu karar yalnız bu ürünü kapsar.
- Etkilenen projeler: `windows-agent`, `packages`, `desktop-app`, `mobile-app`, `protocol`.
