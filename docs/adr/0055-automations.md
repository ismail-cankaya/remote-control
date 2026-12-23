# ADR-0055: Otomasyonlar

- **Durum:** Kabul
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (özellik, sürüm bölümü, "telefon ağdan çıkınca kilitle" örneği); ayrıntılar öneridir
- **Dayandığı:** ADR-0018, ADR-0019, ADR-0050

## Bağlam
Bilgisayar, bir koşul oluşunca kendiliğinden iş yapsın isteniyor. Serbest komut çalıştırma istenmiyor.

## Karar
1. **Kurallar PC'dedir.** Servis çalıştırır (`automations.json`), uygulama kapalıyken de işler. Yalnız o PC'deki uygulamadan (yönetim kanalı) eklenir; uzaktan kural eklenemez.
2. **Hazır liste.** Tetik ve eylem sabit seçeneklerdir, metin ya da komut girilmez. Bilgisayar başına en çok 20 kural. Başta kural yoktur.
3. **Bağlantı kuralları (1.14.0):** cihaz 2–120 dakikadır ağda yoksa kilitle, uyut ya da sesi kapat; geri gelince sesi aç ya da kapat. Uzaktan kilit açma yoktur.
4. **Saat ve pil (1.14.1):** seçilen günlerde bir saatte kilitle, uyut, kapat, sesi kapat ya da aç; prizde değilken pil seçilen yüzdeye inince uyut ya da kapat. Saat uykuda geçtiyse kural atlanır (en çok beş dakika gecikir). Otomatik kapatma iki dakika önceden kurulur ve bu PC'den ya da kumandadan iptal edilir.
5. **"Ağda" ne demek:** servis, cihazın son bağlandığı adresin donanım kimliğini (MAC) öğrenir ve 20 saniyede bir ARP ile sorar. Telefonda uygulamanın açık olması, telefonda yeni izin ya da ayar gerekmez.
6. **Yanlış alarm:** bilgisayarın ağı yokken ve uykudayken süre işlemez. Servis açıldığında cihaz zaten yoksa ya da kural cihaz yokken eklendiyse, kural ancak cihaz dönüp yeniden gidince çalışır. Bir gidişte bir kez çalışır.

7. **Geçmiş ve haber (1.14.2):** son 100 çalışma PC'de saklanır (`automations-history.json`) ve ayarlarda okunur; yapılamayanın nedeni yazılır. Telefon isterse `/alerts` üzerinden `rule` türüyle haber alır; başta kapalıdır.

## Değerlendirilen Alternatifler
- **Açık bağlantıya bakmak:** telefon uygulaması arka planda bağlantıyı kapatır; telefon evdeyken "gitti" sanılırdı.
- **Ping:** birçok telefon yanıt vermez.
- **Bluetooth yakınlığı:** eşleştirme ve yeni izin ister, menzili oynaktır.

## Sonuçlar
- Olumlu: telefon cepte evden çıkınca bilgisayar kilitlenir.
- Olumsuz: telefonun Wi-Fi'si kapanır ya da yönlendirici durursa da kural çalışır. Telefonun adresi, uygulama hiç bağlanmadan değişirse telefon yok sayılır. VPN ile bağlanan cihazda çalışmaz.
- Etkilenen projeler: `windows-agent`, `desktop-app`, `rc_core`, `rc_ui`.
