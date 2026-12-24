# ADR-0067: Şeffaf sesli ve görüntülü görüşme

- **Durum:** Kabul (4.0.0 ses)
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (plan); ayrıntılar öneridir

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
8. Ortamlar başta seçilir, sonra yalnız kapatılır. Servis iki uçtan gelen SDP'nin yönünü kabul edilen ortamlarla karşılaştırır, fazlasını reddeder.
9. Aynı anda tek görüşme vardır. Görüşme ile ekran yayını birlikte açılmaz (4.2'ye kadar). Bilgisayarın sesini dinleme görüşme boyunca durur; yoksa ses geri döner.
10. Hiçbir ses kaydedilmez. Günlüğe istek, kabul, kapatılan ortam ve bitiş nedeni yazılır.
11. Telefonda mikrofon izni yalnız **Ses gönder** seçiliyken sorulur; sürekli bildirimde **Bitir** vardır.

## Deneme (2026-12-24)
Bu bilgisayarda ayrı bir deneme programıyla, iki uç aynı süreçte, gelen ses kısılarak:

| Seçim | Teklif / cevap yönü | Bilgisayarın / telefonun aldığı paket |
|---|---|---|
| Yalnız ses gönder | `recvonly` / `sendonly` | 97 / 0 |
| Yalnız ses al | `sendonly` / `recvonly` | 0 / 97 |
| İkisi | `sendrecv` / `sendrecv` | 96 / 96 |

Mikrofonun kapanması 35 – 39 ms sürdü. Yankı engelleme `flutter_webrtc`'nin Windows kaynağında açık gelir; hoparlörle gerçek yankı ve iki cihaz arasındaki bağlantı cihazda denenecek.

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
