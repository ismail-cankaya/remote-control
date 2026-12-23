# ADR-0059: Çalan medya kartı

- **Durum:** Önerildi (sürümü yapılırken kesinleşir)
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (özellik); ayrıntılar öneridir

## Bağlam
Telefonda yalnız medya düğmeleri var; ne çaldığı görünmüyor ve ileri sarılamıyor.

## Karar
1. Bilgi Windows'un medya oturumlarından (`GlobalSystemMediaTransportControlsSessionManager`) okunur; kullanıcı oturumunda çalışan yardımcı süreç okur, servis okumaz.
2. **Metotlar:** `media.get` (ad, sanatçı, süre, konum, durum, izin verilen işler), `media.control` (oynat, duraklat, önceki, sonraki, sar), `media.art` (kapak, en çok 256 KiB, küçültülmüş). Değişiklik `media.changed` olayıyla gelir.
3. **Yalnız kart ekrandayken** okunur. Ad ve kapak günlüğe yazılmaz, saklanmaz.
4. Konum sürekli gönderilmez: kumanda son konum ve zamandan hesaplar.
5. Bluetooth'ta kapak gönderilmez.

## Değerlendirilen Alternatifler
- **Oynatıcıya özel bağlantılar (Spotify vb.):** hesap ve anahtar ister, tarayıcıyı kapsamaz.
- **Pencere başlığını okumak:** süre, kapak ve sarma vermez.

## Sonuçlar
- Olumlu: tarayıcı dahil Windows'a kendini bildiren her oynatıcıda çalışır.
- Olumsuz: bildirmeyen oynatıcıda yalnız düğmeler kalır; WinRT çağrıları Go'da elle yazılır.
- Etkilenen projeler: `windows-agent`, `rc_core`, `rc_ui`, `protocol`.
