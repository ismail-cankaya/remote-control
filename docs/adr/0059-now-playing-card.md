# ADR-0059: Çalan medya kartı

- **Durum:** Kabul
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (özellik); ayrıntılar öneridir

## Bağlam
Telefonda yalnız medya düğmeleri var; ne çaldığı görünmüyor ve ileri sarılamıyor.

## Karar
1. Bilgi Windows'un medya oturumlarından (`GlobalSystemMediaTransportControlsSessionManager`) okunur; kullanıcı oturumunda çalışan yardımcı süreç okur, servis okumaz.
2. **Metotlar:** `media.get` (ad, sanatçı, süre, konum, durum, izin verilen işler), `media.control` (oynat, duraklat, önceki, sonraki, sar), `media.art` (kapak, en çok 400 piksel ve 256 KiB JPEG).
3. **Yalnız kart ekrandayken**, 2 saniyede bir sorulur; değişiklik olayı yoktur. Kapak yeni parçada 10 saniye boyunca, sonra 30 saniyede bir yeniden okunur: çoğu oynatıcı kapağı addan sonra bildirir. Kapak ayrı iş parçacığında okunur; takılan oynatıcı kartı ve düğmeleri bekletmez. Ad ve kapak günlüğe yazılmaz, saklanmaz.
4. Oynatıcı konumu seyrek bildirir: ajan onu yanıt anına taşır, kumanda iki yoklama arasında saniye saniye ilerletir. Sarmadan sonra çubuk kısa süre yeni yerinde tutulur.
5. Bluetooth'ta kapak gönderilmez.
6. Süresi geçen komut sonradan çalışmaz: kumanda hata gördükten sonra parça atlamaz.

## Değerlendirilen Alternatifler
- **Oynatıcıya özel bağlantılar (Spotify vb.):** hesap ve anahtar ister, tarayıcıyı kapsamaz.
- **Değişiklik olayı (`media.changed`):** servis, yardımcı ve kumanda arasında abonelik ister; 2 saniyelik yoklama hedefi karşılar.
- **Pencere başlığını okumak:** süre, kapak ve sarma vermez.

## Sonuçlar
- Olumlu: tarayıcı dahil Windows'a kendini bildiren her oynatıcıda çalışır.
- Olumsuz: bildirmeyen oynatıcıda yalnız düğmeler kalır; WinRT çağrıları Go'da elle yazılır.
- Etkilenen projeler: `windows-agent`, `rc_core`, `rc_ui`, `protocol`.
