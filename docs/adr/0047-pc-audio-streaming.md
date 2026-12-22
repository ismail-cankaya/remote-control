# ADR-0047: Bilgisayarın sesini telefonda dinleme

- **Durum:** Kabul
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (özellik, PC'de izin, kapalı gelmesi, ara sürümler); ayrıntılar öneridir

## Bağlam
Kullanıcı bilgisayarda çalan sesi telefondan duymak istiyor. Ses, görüşme gibi özel içerik taşıyabilir; bu yüzden bilgisayarın başındaki kişinin izni ve bilgisi gerekir.

## Karar
1. **Yakalama:** oturum yardımcısı varsayılan çıkışı WASAPI geri döngüsüyle 48 kHz, 16 bit, iki kanal yakalar. Sürücü ya da ek program gerekmez. Mikrofon dinlenmez. Çıkış aygıtı değişirse yenisinden sürer. Dinleyen kalmayınca yakalama 3 saniyede durur.
2. **Taşıma:** kontrol kanalıyla aynı TLS dinleyicisinde `GET /audio/stream` (protokol §12). Ses sıkıştırılmaz: ev ağında 1,5 Mbit/sn önemsizdir, kodlayıcı bağımlılığı ve gecikmesi yoktur. Kontrol kanalı ses yüzünden beklemez.
3. **İzin:** varsayılan olarak her dinlemede PC ekranında "Evet / Hayır" sorulur (varsayılan düğme Hayır, 60 saniye). Verilen izin yayın boyunca ve bittikten sonra 2 dakika geçerlidir: kopan bağlantı soru sormadan döner. Reddedilen cihaz 30 saniye yeniden soramaz. **Sesi sormadan dinleme** ayarı (`allowAudio`) kapalı gelir ve yalnız PC'den değişir.
4. **Gösterge:** dinleme sürdükçe ekranın üstünde "Bilgisayarın sesi dinleniyor — <cihaz>" yazar; ekran göstergesiyle aynı pencereyi paylaşır.
5. **Bitirme:** eşleştirme iptal edilince ya da ayarla açılmış yayında ayar kapatılınca en geç birkaç saniyede biter. En çok üç cihaz aynı anda dinler.
6. **Telefon:** akışı Android tarafı okur ve çalar; Flutter yalnız başlatır ve durumu gösterir. Kısa bir bekleme kuyruğu (100 ms) ağ dalgalanmasını örter; kuyruk taşarsa eskiler atılır, gecikme birikmez. Başka uygulama ses odağını alırsa ya da kulaklık çıkarsa dinleme biter.
7. **Arka planda çalma** (1.6.1): çalan taraf `mediaPlayback` türünde ön plan servisidir; ekran kapanınca ve uygulama arka plana geçince ses sürer. Bildirimde **Durdur** vardır. Yalnız dinleme sürerken CPU ve Wi-Fi açık tutulur, en çok 12 saat. Kullanıcı başlatmadan hiç açılmaz, telefon yeniden başlayınca dönmez.
8. **Gecikme ve kalite** (1.6.2): bekletme Az (50 ms), Dengeli (120 ms) ya da Kesintisiz (400 ms); **Az veri kullan** 24 kHz tek kanal ister. Dinlerken değişirse yayın yeniden açılır, PC yeniden sormaz.

## Değerlendirilen Alternatifler
- **Ekran yayınındaki WebRTC bağlantısına ses izi eklemek:** ekran yayını olmadan dinlenemez, Opus kodlayıcı (cgo) ya da FFmpeg gerekir.
- **Kontrol kanalından göndermek:** 256 KiB'lık mesaj sınırı ve kuyruk yüzünden diğer komutlar gecikir.

## Sonuçlar
- Olumlu: yeni bağımlılık yok; ses gecikmesi düşük.
- Olumsuz: mobil veriyle dinlemek saatte yaklaşık 700 MB kullanır; **Az veri kullan** ile 170 MB.
- Olumsuz: korumalı içerik oynatan bazı uygulamalar yakalamayı engelleyebilir.
- Etkilenen projeler: `windows-agent`, `mobile-app`, `rc_ui`, `rc_core`, `protocol`.
