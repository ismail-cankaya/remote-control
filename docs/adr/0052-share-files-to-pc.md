# ADR-0052: Paylaş menüsünden bilgisayara dosya

- **Durum:** Kabul
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (özellik); ayrıntılar öneridir

## Bağlam
Telefondan dosya göndermek için uygulamayı açıp klasöre gitmek gerekiyor. Metin için paylaş menüsünde zaten **Bilgisayara gönder** var (ADR-0043).

## Karar
1. **Aynı menü girdisi** dosyaları da alır; ikinci bir girdi eklenmez.
2. **Bilgisayara dokunulmadan dosya gitmez.** Tek bilgisayar eşleşmişse de sorulur: metnin tersine diskte iz bırakır. Her gönderimi kullanıcı başlattığı için ayrı bir açma/kapama ayarı yoktur.
3. **Hedef** bilgisayarın İndirilenler klasörüdür; aynı adda dosya varsa `ad (1)` olur, üzerine yazılmaz.
4. **Gönderimi Android ön plan servisi yapar** (`dataSync`); pencere kapansa da sürer, bildirimden durdurulur. Fotoğraf yedeğinin yükleyicisi kullanılır: bağlantı kopunca kaldığı yerden sürer (ADR-0049).
5. Boyutu kesin bilinmeyen kaynak önce önbelleğe kopyalanır, iş bitince silinir.
6. Yalnız `content://` adresleri alınır, bu uygulamanın kendi dosyaları alınmaz: başka uygulama özel dosyalarımızı göndertemesin.
7. Ölçülü ağda uygulamadaki ayar geçerlidir: açıksa sorulur.

## Değerlendirilen Alternatifler
- **Dart'taki aktarım kuyruğu:** pencere kapanınca motor biter, büyük dosya yarıda kalırdı.
- **Hedef klasör seçimi:** paylaşmayı yavaşlatır; klasör isteyen Dosyalar bölümünü kullanır.

## Sonuçlar
- Olumlu: protokol ve Windows tarafı değişmez.
- Olumsuz: Android 15'te bütün `dataSync` işleri günde 6 saatle sınırlıdır.
- Etkilenen projeler: `mobile-app`, `rc_ui`.
