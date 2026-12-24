# ADR-0063: Yönetici Modu ve denetim günlüğü

- **Durum:** Kabul (3.0.0)
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (kapsam, Windows parolası, 10 dakika, 180 gün); ayrıntılar öneridir

## Bağlam
Eşleşmiş her cihaz her işlemi yapabiliyordu. Yönetici onayı yalnız ekran yayınına bağlıydı ve kilit, hizmet yeniden başlayınca siliniyordu. Bilgisayarda oturum açan her Windows kullanıcısı yerel yönetim kanalından ayar değiştirebiliyordu (ADR-0019).

## Karar
1. **Tek kapı:** her istek `authz` listesinden geçer. Metodun seviyesi listede yoksa istek çalışmaz. Seviyeler: herkes, eşleşmiş, yönetici.
2. **Yönetici Modu hizmette tutulur.** Uygulama yalnız ister ve gösterir. Boşta kalma süresi varsayılan 10 dakikadır (5, 10, 15, 30, 60); kumanda süreyi yalnız kısaltabilir.
3. **Süreyi yalnız gerçek dokunuş uzatır:** `elevation.touch` ve ekran yayınındaki giriş. Arka plandaki istekler saymaz. Süre, saat ayarından etkilenmeyen sayaçla ölçülür.
4. **Bağlantı kopunca** aynı cihaz 60 saniyede dönmezse kapanır. Hizmet yeniden başlayınca kapalıdır.
5. **Yerel yönetim kanalında** yetki o bağlantıya aittir ve bağlantıyla biter: aynı bilgisayardaki başka bir Windows kullanıcısına geçmez.
6. **Kilit cihaz başınadır:** 5 yanlışta 5 dakika. Yanlış sayısı ve kilit veritabanındadır.
7. **Yönetici Modu isteyenler:** cihaz ayarları, eşleşme ekleme ve kaldırma, otomasyon kuralları, ekranda yönetici denetimi. Ses, dosya, uygulama ve güç işlemleri istemez.
8. **Denetim günlüğü:** kim, ne zaman, hangi işlem, sonuç. Satırlar SHA-256 zinciriyle bağlıdır. Kayıt işlemden önce yazılır; yazılamazsa işlem yapılmaz. Parola, mesaj metni, pencere başlığı, ses ve görüntü yazılmaz.
9. **Bilgisayardaki onay sorusu açıkken** uzaktan fare ve klavye girişi iletilmez; kimse kendi isteğini onaylayamaz.

10. **Doğrulama (3.1.0):** 180 günü dolan satırlar baştan silinir, silinen son satırın özeti `audit_anchor`'da kalır. Yönetici cihazı son satırın özetini saklar ve onu yalnız sağlam doğrulamadan sonra yeniler; günlük baştan yazılırsa uyuşmaz.

## Değerlendirilen Alternatifler
- **Ayrı yönetici parolası:** ikinci bir parola ve sıfırlama yolu gerektirir.
- **Yetkiyi uygulamada tutmak:** değiştirilmiş bir uygulama atlatır.
- **Kilidi bellekte tutmak:** yeniden başlatma denemeleri sıfırlar.

## Sonuçlar
- Olumlu: yetki tek yerde; ekran onayı ile ayarlar aynı oturumu kullanır.
- Olumsuz: Windows hesabı yalnız PIN kullanıyorsa ya da parolasızsa parola yöntemi çalışmaz. Yönetici olarak `rc-service approval prompt` komutu onay sorusuna geçirir.
- Olumsuz: Windows yöneticisi veritabanını silebilir ya da saati ileri alıp kayıtların süresini doldurabilir. Bunlar engellenmez; telefondaki son özet silmeyi gösterir.
- Etkilenen projeler: `windows-agent`, `rc_core`, `rc_ui`.
