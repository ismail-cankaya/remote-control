# ADR-0044: Oyun kolu sürücüsünü uygulamadan kurma

- **Durum:** Kabul (kullanıcının isteği); ayrıntılar öneri
- **Tarih:** 2026-12-22
- **Karar veren:** Kullanıcı (kurulumda seçilerek ya da sonradan ayarlardan otomatik kurulum); ayrıntılar öneridir
- **Yerine geçtiği:** ADR-0040'ın 7. maddesi

## Bağlam
Kullanıcı: "Oyun kolu için gereken depoları indirmek manuel olmasın. Setup kısmında seçilerek otomatik kurulumlar yapılsın veya setupta indirilmemiş olsa bile ayarlardan indirilsin."

Kurulacaklar: usbip-win2 (çekirdek sürücüsü, BSD-2-Clause) ve VIIPER (tek dosyalık sunucu, GPL-3.0). usbip-win2'nin kurulum programı yönetici ister, USB 3 dağıtıcılarını yeniden başlatır ve sonunda bilgisayarın yeniden başlatılmasını gerektirir.

## Karar
1. **Tek kod, iki yer.** İşi `rc-service.exe install-gamepad-driver` yapar. Kurulum paketinde **seçilmemiş** gelen bir seçenek ve masaüstünde **Ayarlar → Bu PC'ye erişim → Oyun kolu sürücüsü → Kur** aynı komutu çağırır.
2. **Seçenek kapalı gelir**, çünkü çekirdek sürücüsüdür ve kol kullanmayana gerekmez.
3. **Sabit sürüm ve özet.** usbip-win2 0.9.8.1 ve VIIPER 0.10.1 yalnız resmî GitHub sürüm adresinden iner. SHA-256 özeti programın içindeki değerle, varsa Authenticode imzası Windows ile denetlenir. İkisi de sürücüye dokunulmadan önce denetlenir; biri tutmazsa hiçbir şey kurulmaz. İmzasız dosyada kanıt sabit özettir. Yeni sürüme geçmek bizim sürümümüzle olur.
4. **Uzaktan başlatılamaz.** Protokolde ve yerel yönetim kanalında bu işi başlatan metot yoktur. Ayarlardan başlatınca Windows yönetici onayı (UAC) çıkar. Telefondaki Oyun kolu sayfası yalnız PC'de nereden kurulacağını yazar.
5. **Kullanıcı ne olacağını bilir.** Onay penceresi iki programı, lisanslarını, USB kesintisini, yeniden başlatmayı ve mavi ekran olasılığını yazar. İndirme yüzdesi, kurulum adımı, reddedilen onay, internet yokluğu ve denetimden geçmeyen dosya ayrı ayrı gösterilir. Bilgisayar kendiliğinden yeniden başlatılmaz.
6. **VIIPER'ın yeri** `{kurulum klasörü}\drivers\viiper.exe`'dir; oraya yalnız yönetici yazabilir. Önceden elle kurulan `%LOCALAPPDATA%\VIIPER` çalışmaya devam eder.
7. **Kaldırma.** Remote Control kaldırılınca VIIPER silinir. usbip-win2 ayrı programdır, başka programlar da kullanabilir; Windows'un uygulama listesinden kaldırılır.
8. **Lisans.** İki program da paketimize konmaz, kullanıcının isteğiyle indirilir. Bildirim: `installer/THIRD-PARTY-NOTICES.txt` (kurulum klasörüne kopyalanır).

## Değerlendirilen Alternatifler
- **Dosyaları pakete koymak:** internetsiz çalışır; GPL-3 dağıtım yükümlülüğü getirir ve herkesin paketini büyütür.
- **En yeni sürümü indirmek:** özet denetlenemez ve denenmemiş çekirdek sürücüsü kurulur.
- **Uygulama kabuğundan (PowerShell, winget) kurmak:** iki programın da winget kaydı doğrulanmadı.

## Sonuçlar
- Olumlu: elle indirme yok; dosyanın doğruluğu denetleniyor.
- Olumsuz: sürücü güncellemesi bizim sürümümüze bağlıdır; resmî adres kapanırsa kurulum çalışmaz.
- **İmza denetimi gerçek Windows'ta doğrulandı (2026-12-23):** resmî adresten inen iki dosyanın SHA-256 özeti koddakiyle aynı, `CheckSignature` ikisini de kabul ediyor, Authenticode durumu `Valid` (usbip-win2: Cloudyne Systems / GlobalSign EV; VIIPER: Peter Repukat / Certum). Wine'daki `TRUST_E_CERT_SIGNATURE` dosyadan kaynaklanmıyor. Kurulum paketi de derlendi.
- **Gerçek Windows'ta denenmedi:** sürücünün kurulması ve UAC.
- Etkilenen projeler: `windows-agent`, `desktop-app`, `packages/rc_ui`, `installer`.
