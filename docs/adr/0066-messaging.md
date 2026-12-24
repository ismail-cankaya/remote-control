# ADR-0066: Mesajlaşma

- **Durum:** Kabul (3.5.0; bildirimler 3.6.0)
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (plan); ayrıntılar öneridir

## Bağlam
Yardım eden kişi ile bilgisayar başındaki kişi ekran yayını açmadan yazışabilmeli. Mesaj, bağlantı koparken de kaybolmamalı ve iki kez görünmemeli.

## Karar
1. Mesajlar bilgisayarda, ADR-0064'ün veritabanında durur (`internal/messaging`). Yalnız düz metin; en çok 4000 karakter; 30 gün saklanır.
2. **Her kumandanın ayrı konuşması vardır.** Kumanda yalnız kendi konuşmasını okur. Bilgisayardaki uygulama hepsini görür.
3. **Sıra, veritabanının verdiği numaradır.** Olayların varış sırasına güvenilmez.
4. **Tekrar eleme:** gönderen her mesaja rastgele bir anahtar verir. Yanıt gelmezse aynı anahtarla yeniden gönderir; bilgisayar ikinciyi kaydetmez.
5. Gönderilemeyen mesaj, gönderenin güvenli deposunda bekler; uygulama kapansa da kaybolmaz.
6. Uygulama kapalıysa mesaj bilgisayarda bekler ve bildirilir (aşağıda).
7. Yönetici Modu istemez. Sıkı modda göndermek de okumak da ister; o sırada gelen mesajın metni yetkisiz cihaza olayla da gönderilmez.
8. Günlüğe yalnız "mesaj gönderildi" yazılır.
9. Eşleşme kaldırılınca konuşma silinir.

## Bildirimler (3.6.0)
1. Servis mesajdan 1,5 saniye sonra bakar: hâlâ okunmamışsa bildirir. Açık konuşma bu sürede okur.
2. **Bilgisayarda** bildirimi oturum yardımcısı (`rc-session`) gösterir; masaüstü uygulaması kapalı olabilir. Kumanda başına tek bildirim durur, okununca kalkar. Tıklayınca uygulama `--chat=<clientId>` ile açılır; zaten açıksa istek ona iletilir.
3. **Telefonda** var olan `/alerts` dinleyicisi (ADR-0050) kullanılır; yeni bir bağlantı ya da Google hizmeti yoktur. Varsayılan kapalıdır, konuşma sayfası açmayı önerir.
4. **Bir kez:** bilgisayar son bildirilen mesajı veritabanında, telefon kendi deposunda tutar. Yeniden başlatmada yinelenmez.
5. **Metin görünmez:** Windows oturumu kilitliyken, telefonun kilit ekranında ve telefona giden bildirimde sıkı mod açıkken. Kilit durumu okunamazsa kilitli sayılır.

## Değerlendirilen Alternatifler
- **Bildirimi masaüstü uygulamasının göstermesi:** kapalıyken çalışmaz.
- **WebRTC veri kanalı:** ekran yayını olmadan kurulmaz; kapalı uygulamaya mesaj bırakılamaz.
- **Mesajı telefonda da saklamak:** iki kopyanın uyuşması gerekir. Bilgisayar tek kaynaktır; telefonda yalnız gönderilmeyenler durur.
- **Saatle sıralamak:** iki cihazın saati farklı olabilir.

## Sonuçlar
- Olumlu: yayın açmadan yazışma; Bluetooth'ta da çalışır.
- Olumsuz: bilgisayar kapalıyken eski mesajlar okunamaz. Bilgisayarda uygulamayı açabilen herkes konuşmaları görür.
- Konuşma başına en çok 10.000 mesaj durur; aşınca en eskiler silinir.
- Etkilenen projeler: `windows-agent`, `packages`, `desktop-app`, `mobile-app`, `protocol`.
