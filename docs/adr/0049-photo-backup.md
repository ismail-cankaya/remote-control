# ADR-0049: Fotoğraf yedekleme

- **Durum:** Kabul
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (elle seçim, ev ağında otomatik, videolar); ayrıntılar öneridir

## Bağlam
Kullanıcı telefondaki fotoğrafların bilgisayara kopyalanmasını istiyor: önce elle, sonra ev ağında kendiliğinden, sonra videolarla.

## Karar
1. **Yalnız kopyalar.** Telefondan ya da bilgisayardan hiçbir şey silinmez, var olan dosyanın üzerine yazılmaz. Aynı adda farklı dosya varsa `IMG (1).jpg` adı verilir.
2. **Yükleme telefonun yerel (Kotlin) tarafındadır** (`agent-core/backup`): uygulama kapalıyken de çalışması gerekir. Var olan `/files/upload` kullanılır; parmak izine sabitlenmiş TLS, kaldığı yerden sürme aynıdır.
3. **Protokol ekleri:** `parents=1` eksik üst klasörleri açar (en çok 4), `modified` çekim zamanını dosyaya yazar, çakışmada `Existing-Size` ve `Existing-Modified` döner. Boyutu ve zamanı aynı olan dosya yedeklenmiş sayılır; uygulama silinip kurulsa da fotoğraflar ikinci kez gönderilmez. Yetenek adı `backup.photos`.
4. **Klasör:** varsayılan `Resimler\Telefon yedeği\yıl-ay`; bilgisayardan başka klasör seçilebilir.
5. **Kendi ızgaramız:** Android'in fotoğraf seçicisi konum bilgisini siler ve "yedeklenmeyenler" bilgisini veremez. Fotoğraf izni bölüm açılınca, düğmeyle istenir; "yalnız seçtiklerim" izni de yeterlidir.
6. **Ön plan servisi** (`dataSync`) ile sürer; bildirimi ilerlemeyi gösterir ve durdurur. Bağlantı koparsa üç kez yeniden denenir.
7. **Ev ağında otomatik** (1.8.1), varsayılan kapalı:
   - Yalnız açıldıktan sonra eklenen fotoğraflar gider; kamera dışındaki klasörler ayrı bir seçenektir.
   - "Ev ağı", açıldığı anda bağlı olunan Wi-Fi'ın ağ geçidi ve öneki olarak saklanır. Wi-Fi adını okumak konum izni isterdi. Yedek yalnız o ağda, Wi-Fi üzerinden (VPN ve mobil veri değil), aynı alt ağdaki bilgisayara ve sabitlenmiş parmak iziyle yapılır; başka evde aynı adres aralığı olsa da token yalnız o bilgisayara gider.
   - Android'in zamanlayıcısı 30 dakikada bir ve uygulama açılınca çalıştırır; sistem durdurursa sonra kaldığı yerden sürer.
   - Bilgisayarın adresi ve token'ı, uygulama açılmadan da gerektiğinden, Android Keystore anahtarıyla şifreli bir dosyada (yedeklere girmeyen klasörde) tutulur. Eşleştirme silinince kayıt da silinir.
8. **Videolar ve yarım kalanlar** (1.8.2): videolar yer kapladığından ayrı bir seçenektir, varsayılan kapalıdır ve izni açılınca istenir. Başlatılan yedeğin listesi telefonda saklanır; durursa **sürdür** düğmesi kalanı, dosyanın ortasından gönderir. HEAD'e `size` verilirse ajan diskte yer olup olmadığını gövde gelmeden söyler (`507`). Kopyalananlar geçmişte görünür.

## Değerlendirilen Alternatifler
- **Var olan aktarım listesi (Dart):** uygulama kapanınca durur, otomatik yedeğe uymaz.
- **Bilgisayarın telefondan çekmesi:** telefon ajanının açık olmasını gerektirir.

## Sonuçlar
- Olumlu: fotoğrafın aslı (konum dahil) ve zamanı korunur.
- Olumsuz: Android 15 ve sonrasında arka planda günlük 6 saat sınırı vardır; kalan sonra sürer. Bilgisayardaki uygulamanın da güncel olması gerekir.
- Etkilenen projeler: `windows-agent`, `mobile-app`, `rc_ui`, `rc_core`, `protocol`.
