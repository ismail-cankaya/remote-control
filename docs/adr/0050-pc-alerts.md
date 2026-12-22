# ADR-0050: Bilgisayar uyarıları

- **Durum:** Kabul
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (disk, pil, biten iş; ayrı ayrı açılır); ayrıntılar öneridir

## Bağlam
Kullanıcı bilgisayarın diski dolduğunda, pili azaldığında ya da bir işi bittiğinde telefonuna bildirim gelmesini istiyor. Telefon uygulaması kapalıyken de gelmeli; aracı bir sunucu yok.

## Karar
1. **Telefon dinler:** en az bir uyarı açıksa Android'de küçük bir ön plan servisi bilgisayara `GET /alerts` ile bağlanır. Yanıt, uyarı çıkana ya da 4 dakika dolana dek bekletilir. Kalıcı, sessiz bir bildirimi vardır; uyarıların hepsi kapanınca servis durur.
2. **Bilgisayar üretir:** disk ve pile dakikada bir, yalnız dinleyen telefon varken bakılır.
   - Disk: yalnız sabit diskler; boş yer 10 GB'ın ve diskin %10'unun küçüğünün altına inince. Yer %20 payla açılana dek yinelenmez.
   - Pil: şarj olmazken %20 ve %10'da birer kez.
3. **Kaçan uyarı:** ajan son bir günün en çok 50 uyarısını bellekte tutar. Telefon ulaşınca gördüğü son numaradan sonrasını alır.
4. **Ayar telefondadır**, bilgisayar ve uyarı türü başına; hepsi varsayılan kapalıdır. Bu bilgiler eşleşmiş telefona zaten açıktır (`system.info`), bilgisayarda ayrıca izin gerekmez.
5. **Biten iş** (1.9.1): İşlemler listesinde zile dokunulan işlemin bitişi izlenir ve yalnız o telefona bildirilir. Hangi işin önemli olduğunu uygulama tahmin etmez. İzleme ajanın belleğindedir; bilgisayar yeniden başlayınca düşer.
6. Adres ve token, otomatik yedekteki gibi Android Keystore ile şifreli dosyadadır; eşleştirme silinince silinir.

## Değerlendirilen Alternatifler
- **Bulut bildirimi (FCM):** pili daha az kullanır; aracı sunucu ve hesap gerektirir.
- **Belirli aralıkla bakmak (15 dk):** kalıcı bildirim gerektirmez; biten iş için geçtir.
- **Kontrol WebSocket'i:** kumanda oturumu uygulama açıkken yaşar; arka planda gereğinden fazlasını taşır.

## Sonuçlar
- Olumlu: uygulama kapalıyken ve VPN ile evden uzakta da çalışır.
- Olumsuz: telefon uzun süre hareketsiz kalınca Android ağı kısar, uyarı gecikebilir; "pil kısıtlaması yok" izni bunu azaltır.
- Etkilenen projeler: `windows-agent`, `mobile-app`, `rc_ui`, `rc_core`, `protocol`.
