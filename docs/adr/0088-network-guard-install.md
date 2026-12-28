# ADR-0088: Güvenlik ağı motorunu uygulama kurar

- **Durum:** Kabul
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (uygulamadan kurma, dosya doğrulama); ayrıntılar öneri

## Bağlam
Motor ayrı indiriliyordu: dosyayı bulmak, yönetici penceresi açmak ve komut yazmak gerekiyordu. Dağıtım kuralı [network-guard ADR-0022](https://github.com/ismail-cankaya/network-guard/blob/feature/0.8-in-app-install/docs/adr/0022-install-from-app.md)'dedir.

## Karar
1. **Yer:** denetlenecek cihazın kendi ayarlarında, **Güvenlik ağı** sayfası. Uzaktan kurduran bir metot yoktur (ADR-0044'teki gibi).
2. **Windows:** `rc-service install-network-guard` yönetici onayıyla çalışır; dosyayı yalnız yöneticinin yazabildiği klasöre indirir, uygulamadaki sabit SHA-256 ile karşılaştırır, sonra `netguard.exe install`'ı çalıştırır. İndirme kodu oyun kolu sürücüsüyle ortaktır.
3. **Android:** APK uygulamanın kendi klasörüne iner. Paket adı, sürümü ve imzası bu uygulamanınkiyle eşleşmezse kurulmaz. Yükleme iznini ve kurma onayını Android sorar.
4. **Güncelleme:** kurulu sürüm uygulamanın istediğinden eskiyse aynı yerde önerilir. Daha yenisine dokunulmaz.
5. Sürüm `driversetup/guard.go` ve `GuardInstaller.kt` içindedir; bir test ikisinin aynı olduğunu denetler.

## Değerlendirilen Alternatifler
- **Kurulum paketine koymak:** motor yalnız denetlenecek cihaza kurulsun istendi. (6.5.1'de kurulum ekranına kaldırılabilir bir tik geldi: [ADR-0100](0100-plugins-in-setup.md).)
- **En yeni sürümü sormak:** doğrulama için ayrı bir imza anahtarı gerekirdi.

## Sonuçlar
- Uygulama derlenmeden önce o motor sürümü yayımlanmış olmalı; değilse "bulunamadı" yazar.
- Android uygulaması yeni bir izin bildirir (`REQUEST_INSTALL_PACKAGES`); yalnız **Kur**'a basılınca istenir.
- Uzaktan Kontrol'ü kaldırmak motoru kaldırmaz; o, Windows'un ve Android'in uygulama listesinden kaldırılır.
- Etkilenen projeler: `windows-agent`, `desktop-app`, `mobile-app`, `rc_ui`, `installer`.
