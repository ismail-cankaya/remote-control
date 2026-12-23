# ADR-0042: Ağ yokken bağlantının Bluetooth'tan yürümesi

- **Durum:** Kabul (2026-12-23; §4, §5, §6 ve §8 kullanıcının isteğiyle değişti)
- **Tarih:** 2026-12-22
- **Karar veren:** Kullanıcı

## Bağlam
İkinci Bluetooth yolu: ortak ağ yokken telefon ve PC uygulaması birbirine Bluetooth'tan bağlanır; komutlar, pano ve bildirimler çalışır. Bu, [ADR-0004](0004-lan-and-vpn-only-networking.md)'ün "yalnızca LAN + VPN" kararını genişletir: aracı sunucu yine yoktur, bağlantı yine doğrudandır.

- **Kanal:** klasik Bluetooth'un RFCOMM'u iki yönlü bayt akışıdır. Android'de `BluetoothSocket`, Windows'ta Winsock `AF_BTH` ile kullanılır. Kullandığımız `golang.org/x/sys` 0.51.0'da `SockaddrBth` var, hizmet duyurusu için gereken `WSASetService` yok; küçük bir sistem çağrısı bizde yazılır.
- **Windows sırası:** soket bağlanır, hizmet [`WSASetService`](https://learn.microsoft.com/en-us/windows/win32/bluetooth/bluetooth-and-wsasetservice) ile duyurulur, sonra bağlantı kabul edilir. [Soket seçenekleri](https://learn.microsoft.com/en-us/windows/win32/bluetooth/bluetooth-and-socket-options) kimlik doğrulamayı ve şifrelemeyi zorunlu kılabilir.
- **Belirsiz:** Windows servisinin (LocalSystem, oturum 0) RFCOMM dinleyip dinleyemediğine dair belge bulunamadı.
- **Hız:** Android–Windows için güvenilir ölçüm bulunamadı. Forumlarda yaklaşık 110–200 kb/s geçiyor; birimler belirsiz ve başka aygıtlara ait. Tasarım en kötü durumu, yaklaşık **15 KB/s**'yi varsayar; gerçek hız ölçülür.
- **Bugünkü sınırlar yavaş hatta uymaz:** ping yanıtı 10 sn'de, istek yanıtı 10 sn'de beklenir, tek mesaj 1 MiB olabilir. 15 KB/s'de 1 MiB yaklaşık 70 sn sürer ve bağlantı yanlışlıkla kopmuş sayılır.

## Karar
1. **Bluetooth yalnız bayt taşır; güvenlik aynen kalır.** Bugünkü TLS, sabitlenmiş parmak izi, token, WebSocket ve JSON hiç değişmeden RFCOMM'un içinden geçer. Bluetooth eşlemesi **güven sayılmaz**: eşlenmiş ama uygulamada eşleşmemiş aygıt bugünkü gibi yalnız `hello` ve `pairing.*` kullanabilir. Eşleştirme iptali, pano ve bildirim izinleri aynen geçerlidir.
2. **Köprü:** Dart'ın TLS'i ağ soketi ister. Kumanda tarafında yerel kod `127.0.0.1` üzerinde rastgele kapı açar, tek bağlantı kabul eder ve baytları RFCOMM'a kopyalar; `RcConnection` parmak izi denetimiyle buraya bağlanır. TLS uçtan ucadır, köprü içeriği göremez.

   | Yön | Kumanda ucu | Ajan ucu |
   |---|---|---|
   | Telefon → PC (komut, pano) | Kotlin köprüsü | Go'da RFCOMM `net.Listener`, aynı TLS ve HTTP sunucusu |
   | PC → telefon (bildirim, pano, komut) | `desktop-app` C++ runner köprüsü | Kotlin RFCOMM dinleyicisi → ajanın yalnız `127.0.0.1`'deki ikinci kapısı |

3. **İki kat:** RFCOMM'da kimliği doğrulanmış ve şifreli bağlantı zorunludur; güvensiz (insecure) soket açılmaz. İki aygıt önce işletim sisteminin Bluetooth ayarından eşlenir. Uygulama çevreyi taramaz, yalnız eşlenmiş aygıtlara bakar.
4. **İlk eşleştirme ağdan da Bluetooth'tan da yapılabilir (kullanıcı isteği).** Bluetooth'ta önce Windows'un Bluetooth onayı, sonra uygulamanın kodu ve SAS onayı istenir; kod onayı hiçbir yolda kalkmaz. Bilgisayar ağ adreslerini Bluetooth'tan telefona bildirir; kimlik parmak izi olduğu için Wi-Fi'de yeniden eşleştirme gerekmez. Ağda eşleşmiş bilgisayarın Bluetooth adresi bağlantı sırasında öğrenilir; kullanıcı ayrıca bir şey eklemez. Parmak izi tutmazsa hiçbir adres kaydedilmez.
5. **Varsayılan açık.** Kullanıcı ağ olmayınca kendiliğinden Bluetooth'a geçilmesini istedi. Bilgisayarda "Bluetooth'tan bağlantıya izin ver" ayarı kapatılabilir; kapatılınca dinleyici durur, açık Bluetooth bağlantıları kesilir.
6. **Açık özellikler:** cihaz bilgisi, güç ve ses gibi komutlar, işlem ve uygulama listesi, uygulama açma, kısayollar, sunum, fare ve klavye, metin panosu, bildirimler, uyarılar. Oyun kolu Bluetooth'ta ADR-0041'in koluna döner. **Kapalı:** ekran, dosyalar, fotoğraf yedekleme, bilgisayarın sesi, panoda görsel. Kapalı olanı **ajan** da reddeder (`transport_unsupported`); kumanda sayfayı gri gösterip "Wi-Fi gerekir" der.
7. **Yavaş hat kuralları:** Bluetooth'ta ping aralığı 30 sn, istek süresi 60 sn; tek mesaj en çok 256 KiB; uygulama simgeleri istenmez; bildirim geçmişi ve listeler sayfalanır; sistem bilgisi seyrek yenilenir. 128 KiB'a kadar pano sınırı korunur; JSON'da büyüyüp 256 KiB'ı aşan metin açık bir hatayla reddedilir. Sayılar ölçümden sonra kesinleşir.
8. **Ayrı sekme yoktur (kullanıcı isteği, 2026-12-23).** Cihazlar tek listedir; her bilgisayarın yanında hangi yoldan ulaşıldığı yazar ve bütün özellikler o bilgisayarın sayfasındadır. **Ağ önceliklidir.** Varsayılan **Otomatik**'tir: her bağlanışta önce bilinen ağ adresleri, hiçbiri açılmazsa Bluetooth denenir. "Ağ" Wi-Fi, kablo ve VPN'dir; arayüzde "Wi-Fi / ağ" yazar. Otomatikte Bluetooth'tayken ağ dakikada bir yoklanır; ağ açılınca bekleyen istek yokken geçilir. Parmak izi hatasında başka yola geçilmez (ADR-0034).
   - **Görünürlük (kullanıcı isteği):** cihaz sayfasının üst şeridinde kullanılan yol yazı ve simgeyle görünür. Şeride basınca seçenekler açılır: **Otomatik**, **Wi-Fi / ağ**, **Bluetooth**. Her yolun durumu yanında yazar: "Kullanılıyor", "Kullanılabilir", "Son denemede ulaşılamadı", "Eklenmedi" ya da "Bluetooth kapalı". "Kullanılabilir" bağlantı sözü değildir; Bluetooth arka planda ayrıca yoklanmaz.
   - **Elle değiştirme (kullanıcı isteği; aşağıdaki davranış öneridir):**
     - **Geçiş:** önce yeni yol açılıp doğrulanır, bekleyen istekler bitince geçilir, sonra eski yol kapanır. Yeni yol açılmazsa eskisinde kalınır ve nedeni gösterilir. Hiçbir istek yeni yolda kendiliğinden yinelenmez.
     - **Güvenlik:** elle geçişte parmak izi tutmazsa yeni yol kullanılmaz, uyarı gösterilir ve o yol kendiliğinden yeniden denenmez; daha önce doğrulanmış açık bağlantı sürer.
     - **Kayıp uyarısı:** ekran yayını ya da dosya aktarımı sürerken Bluetooth seçilirse bunların duracağı söylenir ve onay istenir.
     - **Seçim sürerken:** Bluetooth seçiliyse ağ gelse de kendiliğinden ağa dönülmez. Şeritte "elle seçildi" yazar.
     - **Seçilen yol koparsa:** aynı yol bir kez yeniden denenir. Açılmazsa seçim **Otomatik**'e döner, önce ağ sonra Bluetooth denenir ve kullanıcıya bildirilir. Seçim yüzünden bağlantısız kalınmaz.
     - **Süre:** seçim cihaz başınadır ve yalnız o oturum içindir, kaydedilmez. Kullanıcı Otomatik'i seçince, cihaz oturumu ya da uygulama kapanınca biter; sonraki bağlanış yine önce ağı dener. PC'de bildirimler için arka planda açık tutulan oturum da aynı oturumdur; pencere kapansa da seçim sürer.
9. **Sınır:** ajan başına en çok 3 Bluetooth bağlantısı; kimliğini bildirmeyen bağlantı bugünkü gibi 10 sn'de kapanır. Radyo kapanıp açılınca ve uykudan sonra dinleyici kendini yeniler; Bluetooth'suz PC'de ajan sorunsuz çalışır.
10. **Android arka plan:** telefon ajanı zaten `connectedDevice` türünde ön plan servisidir; dinleme orada yürür. İzin Android 12+'da yalnız `BLUETOOTH_CONNECT`'tir.
11. **Servis dinleyemezse** RFCOMM soketi `rc-session` yardımcı sürecinde açılır ve baytlar mevcut iç kanaldan servise aktarılır. TLS yine serviste biter. O durumda kimse oturum açmamışken Bluetooth çalışmaz.

## Değerlendirilen Alternatifler
- **BLE (GATT):** çoğu telefonda var ama küçük paketlere bölme ve sıralamayı bizim yazmamız gerekir, genellikle daha yavaştır.
- **Bluetooth ağ paylaşımı (PAN):** kod istemez: telefonda Bluetooth internet paylaşımı açılırsa ikisi arasında IP ağı oluşur ve bugünkü uygulama çalışabilir. Elle açılır, PC'nin internetini telefona yönlendirebilir. **Kodlamadan önce denenir**; kullanıcıya yeterse bu faz gerekmeyebilir.
- **Wi-Fi Direct ya da telefonun erişim noktası:** hızlıdır ama Bluetooth isteği değildir. Erişim noktası bugün de kullanılabilir.
- **Elle seçimi kalıcı kaydetmek:** kullanıcı seçimi unutunca ağ varken de yavaş Bluetooth'ta kalırdı; "her zaman önce Wi-Fi" isteğine uymaz.
- **Elle seçimi katı tutmak (yol koparsa beklemek):** öteki yol çalışırken bağlantısız kalınırdı.
- **TLS'i kaldırıp Bluetooth şifrelemesine güvenmek:** telefonla eşlenmiş her aygıta güven vermek olurdu, iptal ve parmak izi kaybolurdu. Reddedildi.

## Sonuçlar
- **Olumlu:** protokol, eşleştirme ve izinler tek kalır; ağsız yerde temel işler yürür.
- **Olumsuz:** üç dilde (Go, Kotlin, C++) yerel Bluetooth kodu; yalnız gerçek cihazda sınanabilir; Bluetooth açıkken pil tüketimi artar.
- **Risk:** servis oturumunda dinleme, telefonların arka plan kısıtları, Wi-Fi ve Bluetooth'un aynı radyoyu paylaşması. İlk ikisi Faz 15'in başında denenir.
- **Etkilenen projeler:** `windows-agent`, `mobile-app`, `desktop-app`, `packages/rc_core`, `packages/rc_ui`, `protocol`.
