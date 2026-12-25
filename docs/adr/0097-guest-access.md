# ADR-0097: Misafir erişimi

- **Durum:** Kabul
- **Tarih:** 2026-12-25
- **Karar veren:** Kullanıcı (süreli ve yalnız izleme); ayrıntılar öneri

## Bağlam
Bugün eşleşen her kumanda cihazın tamamını yönetir. Birine kısa süreliğine yalnız ekranı göstermek için tam yetki vermek gerekiyor, sonra da eşleşmeyi elle silmek unutuluyor.

## Karar
1. **Aynı eşleştirme, süreli kayıt.** "Misafir kodu" bir süreyle açılır (`admin.pairing.start {guestMinutes}`, 5 dk – 24 sa). QR, 6 haneli kod, doğrulama kodu ve cihazdaki onay aynıdır; onay penceresi bunun misafir olduğunu yazar. Süre kod açılınca değil, misafir bağlanınca başlar.
2. **Varsayılan kapalı.** Eşleşme deposu misafiri olağan aramalarda vermez: dosya, ses, uyarı, mesaj, otomasyon ve Güvenlik ağı yolları onu hiç görmez. Kontrol bağlantısında yalnız kısa bir izin listesi çalışır (`device.info`, `device.capabilities`, `screen.monitors/start/answer/configure/stop`). Sonradan eklenen bir metot, listeye yazılmadıkça misafire kapalıdır.
3. **Yalnız izleme, ajanda uygulanır.** Misafirin fare, klavye ve dokunma olayları ajanda atılır; kumandanın düğmeleri gizlemesi yalnız görünüştür. Kaydedemez, göstergeyi gizleyemez, yönetici kontrolü isteyemez. Göstergede adı "Ali (misafir)" diye yazar.
4. **Telefonda her yayını telefonun sahibi onaylar.** Otomatik ekran onayı misafire uygulanmaz.
5. **Süre bitince** yayın durur (`guest_expired`), kayıt silinir, bağlantı kapanır. Süre ajanın saatine göredir ve ajan yeniden başlasa da geçerlidir. Sahibi daha önce **Ayarlar → erişim** listesinden de bitirebilir.
6. **Yükseltme yok, düşürme yok.** Tam eşleşmiş cihaz misafir koduyla yetkisini kaybetmez (`already_paired`); misafir ancak normal kodla baştan eşleşerek tam yetki alır.
7. **Sıkı mod** açıkken bilgisayarda misafir kodu açılmaz.
8. Bilgisayarda misafirin bağlanması ve izlemeye başlaması denetim günlüğüne yazılır.

## Değerlendirilen Alternatifler
- **Kişi başına ayrıntılı izinler** (dosya evet, ses hayır…): istenen bu değil; yanlış ayar riski yüksek.
- **Tarayıcıdan bağlantıyla izleme:** misafirin uygulama kurması gerekmezdi, ama yeni bir web sunucusu ve sertifika uyarıları demek.

## Sonuçlar
- Olumlu: tam yetki vermeden ekran gösterilir; unutulan misafir kendiliğinden düşer.
- Olumsuz: misafirin de uygulamayı kurması ve aynı ağda (ya da VPN'de) olması gerekir. Aynı anda tek yayın vardır: misafir izlerken sahibi kendi kumandasından izleyemez, misafiri bitirmesi gerekir.
- **Sınır:** misafir gördüğü ekranda ne varsa görür (bildirimler, mesajlar dahil) ve kendi ekranını başka bir programla kaydedebilir.
- Etkilenen projeler: `windows-agent`, `mobile-app`, `rc_core`, `rc_ui`, `protocol`.
