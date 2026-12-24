# ADR-0082: Mola ve göz dinlendirme

- **Durum:** Kabul (5.6.13)
- **Tarih:** 2026-12-24
- **Karar veren:** Öneri (plan onaylı)

## Bağlam
Günlük süre dolmasa da saatlerce aralıksız ekrana bakmak gözü yorar. 20-20-20 önerisi: 20 dakikada bir, 20 saniye, 6 metre (20 fit) uzağa bakmak.

## Karar
1. İki ayrı ayar: **göz dinlendirme hatırlatması** (20 dakikada bir) ve **mola** (15–240 dakikada bir, 1–60 dakika). İkisi de kapalı başlar.
2. Mola varsayılan olarak **hatırlatmadır**. **Zorunlu mola** ayrı seçilir: ekran mola boyunca karartılır, bir dakika önce haber verilir.
3. Sayılan şey aralıksız ekran başında olmaktır: dokunulmuyor ve ses gelmiyorsa sayılmaz, film izlemek sayılır. Mola kadar ara verilince sayaç baştan başlar.
4. Molada süre işlemez. Kilitlemek ya da başka hesaba geçip dönmek molayı kısaltmaz; bitiş saati ekranda yazar.
5. Ebeveyn şifresi molayı bitirir; seçilen süre boyunca (30 dakika, 1 saat, bugün) yenisi gelmez.
6. Zorunlu mola bir sınırdır: Yönetici Modu kuralları ve ortak hesap koşulu öteki sınırlardaki gibidir (ADR-0068, ADR-0070). Hatırlatma sınır değildir, yönetici hesabına da konabilir.

## Değerlendirilen Alternatifler
- **Gözün ekrana baktığını kamerayla ölçmek:** gizli izlemeye girer, reddedildi.
- **Mola boyunca kilitlemek:** açık oyunu ya da işi keser; karartma yeter.

## Sonuçlar
- Olumlu: süre koymadan da aralık verdirilebilir; ebeveyn kendi hesabında da kullanabilir.
- **Sınır:** sayaç bellektedir; bilgisayar ya da hizmet yeniden başlayınca baştan başlar. Uykuda geçen süre moladan sayılır (102. derleme).
- **Sınır:** dokunmadan sessiz okuyan biri bir dakikadan sonra sayılmaz.
- Etkilenen projeler: `windows-agent`, `rc_core`, `rc_ui`, `protocol`.
