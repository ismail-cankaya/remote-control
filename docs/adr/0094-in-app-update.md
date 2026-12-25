# ADR-0094: Uygulama içinden güncelleme

- **Durum:** Kabul
- **Tarih:** 2026-12-25
- **Karar veren:** Kullanıcı (özellik); ayrıntılar öneri

## Bağlam
Her sürüm elle derlenip iki cihaza elle kuruluyor. İstenen: telefon ve bilgisayar yeni sürümü haber versin, tek dokunuşla kursun. Windows kurulum paketi imzasızdır ([ADR-0015](0015-no-paid-code-signing.md)); indirilen dosyanın gerçekten bizden geldiğini kanıtlayan bir şey gerekir. Depo herkese açık, ama henüz yayımlanmış bir sürüm yok.

## Karar
1. **Kaynak:** deponun GitHub sürüm sayfası. `releases/latest/download/update.json` sorulur. Sayfa yoksa (404) "Henüz yayımlanmış bir sürüm yok" yazar; bu bir hata değildir.
2. **İmza:** `update.json`, sürümü ve iki dosyanın SHA-256 özetini taşır; **sürüm APK'sının anahtarıyla** (ADR-0033) imzalanır (SHA256withRSA). Yeni anahtar üretilmez, yedeklenecek ikinci bir sır olmaz.
   - Telefon doğrulama anahtarını kendi imza sertifikasından alır.
   - Windows ajanına anahtarın yalnız açık yarısı derleme sırasında konur (`scripts/build.ps1`). `key.properties` olmadan derlenen kopya kendini güncellemez ve bunu yazar.
3. **Kurma koşulu:** imza doğru, sürüm kuruludan **yeni** ve dosyanın özeti bildirimdekiyle aynı olmalı. Telefonda ayrıca paket adı, sürüm ve APK imzası denetlenir. Biri tutmazsa dosya silinir, kurulmaz. Eski bir bildirim sürümü geri alamaz.
4. **Windows:** `rc-service install-update` yönetici onayıyla çalışır; bildirimi yeniden sorar, paketi yalnız yöneticinin yazabildiği `{app}\update` klasörüne indirir, denetler ve sessiz kipte başlatır. Kurulum bitince uygulamayı, güncellemeyi başlatan oturumda `rc-session` yeniden açar; kurulum paketi açsaydı uygulama yönetici haklarıyla açılırdı.
5. **Android:** indirme ve kurma kodu Güvenlik ağı motoruyla ortaktır (`ApkInstaller`). Son onayı Android sorar.
6. **Haber verme:** uygulama açıkken günde bir kez sorulur, Cihazlar sayfasının başında kart çıkar. Ayarlar → Hakkında'dan kapatılabilir. Kendiliğinden kurulmaz.
7. **Uzaktan güncelleme yoktur:** her cihaz kendini, başındaki kişinin onayıyla günceller (ADR-0044 ve 0088'deki gibi).
8. **Yayımlama** `installer/release.ps1` ile hazırlanır; GitHub sürümünü kullanıcı açar.

## Değerlendirilen Alternatifler
- **Yalnız SHA-256 dosyası:** GitHub hesabını ele geçiren dosyayla birlikte özeti de değiştirir.
- **Ayrı güncelleme anahtarı:** kaybedilebilecek ikinci bir sır; APK anahtarı zaten yedekli.
- **GitHub API'si:** imzasız bilgi verir ve saatlik istek sınırı var.
- **Kendiliğinden kurmak:** uzaktan yönetilen bilgisayar, kimse başında değilken kapanabilir.

## Sonuçlar
- APK anahtarı kaybolursa ya da değişirse güncelleme de durur; yeni sürüm iki cihaza bir kez elle kurulur.
- 6.0.0'dan eski kopyalar kendini güncelleyemez: ilk geçiş elledir.
- Bildirimi hiç göstermeyen biri (ör. ağı engelleyen) güncellemeyi geciktirebilir; yanlış dosya kurduramaz.
- Etkilenen projeler: `windows-agent`, `installer`, `desktop-app`, `mobile-app`, `rc_ui`, `protocol/vectors`.
