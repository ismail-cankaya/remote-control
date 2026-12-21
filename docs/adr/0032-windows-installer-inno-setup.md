# ADR-0032: Windows kurulum paketi Inno Setup 6 ile

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-21
- **Karar veren:** Kullanıcı

## Bağlam
Faz 7'nin hedefi günlük kullanıma hazır, kurulabilir bir Windows paketi: servis kaydı, ekran yardımcısı, FFmpeg, masaüstü kumanda uygulaması, Defender istisnası önerisi ve kaldırma. Bugün kurulum elle yapılıyor: `windows-agent\scripts\build.ps1` → yönetici PowerShell'de `rc-service install`; masaüstü uygulaması `flutter build windows` çıktısından çalıştırılıyor. Tasarım dokümanı aracı uygulayıcıya bırakmıştı (§11).

Kısıtlar:
- Kod imzalama yok ([ADR-0015](0015-no-paid-code-signing.md)).
- Servis SYSTEM olarak çalışır; kurulum yönetici yetkisi ister ([ADR-0005](0005-windows-agent-service-and-session-helper.md)).
- `rc-service install` zaten servisi kurtarma ayarlarıyla kaydediyor, olay günlüğü kaynağını ve güvenlik duvarı kurallarını (TCP + UDP) ekliyor; `uninstall` bunları siliyor.

## Karar
1. **Araç:** Inno Setup 6 (`ISCC` komut satırı derleyicisi). Betik `installer/remote-control.iss`, derleme `installer/build.ps1`; çıktı `installer/dist/RemoteControl-Setup-<sürüm>.exe` (git'e girmez).
2. **Yerleşim:** `%ProgramFiles%\RemoteControl\` altında `rc-service.exe`, `rc-session.exe`, `ffmpeg.exe` + `ffmpeg-LICENSE.txt`; masaüstü uygulaması `app\` alt klasöründe (`rc_desktop.exe` ve Flutter dosyaları). Veriler bugünkü gibi `%ProgramData%\RemoteControl\` (yapılandırma, kimlik, eşleşmeler, loglar) ve kullanıcı profilinde (masaüstü uygulamasının kumanda verisi) kalır.
3. **Kurma / güncelleme:** yalnız x64, yönetici yetkisi. Kurulu servis varsa durdurulur ve `rc-service uninstall` ile kaldırılır (geliştirme klasöründen kurulmuş servis de dahil), dosyalar kopyalanır, `rc-service install` çalıştırılır. Böylece servis yolu her zaman Program Files'ı gösterir; eşleşmeler ve kimlik `%ProgramData%`'da olduğu için korunur.
4. **Seçenekler:** Başlat menüsü kısayolu (her zaman), masaüstü kısayolu (isteğe bağlı), **Defender istisnası** (kurulum klasörü için `Add-MpPreference -ExclusionPath`; açıklamalı sayfada, varsayılan işaretsiz — ADR-0015'teki "kullanıcı onayıyla").
5. **Kaldırma:** servis durdurulur ve `rc-service uninstall` çalışır; kurulumda eklendiyse Defender istisnası silinir; `%ProgramData%\RemoteControl` için soru sorulur (varsayılan: koru — yeniden kurulumda eşleşmeler kalır).
6. **Sürüm:** paketin sürümü ajan sürümünden (`internal/version`) okunur; ajan sürümü ile masaüstü uygulamasının `pubspec.yaml` sürümü aynı tutulur ve `installer/build.ps1` uyuşmazlıkta durur.
7. İmzasız olduğu için SmartScreen uyarısı beklenir; kullanım kılavuzunda anlatılır.

## Değerlendirilen Alternatifler
- **WiX / MSI:** Windows'un yerel kurulum biçimi, grup ilkesiyle dağıtılabilir; ama XML yazımı ve özel eylemler (servisi yeniden kaydetme, Defender) ağır. Tek kullanıcılı kişisel proje için kazancı yok.
- **MSIX:** temiz kaldırma ve güncelleme sunar; ama SYSTEM servisi kurmak sınırlı ve paketin imzalanması zorunlu (ADR-0015 ile çelişir).
- **Zip + PowerShell betiği:** en basit, ama kaldırma, kısayol ve "Programlar ve Özellikler" kaydı elle yazılmalı; kullanıcı dostu değil.

## Sonuçlar
- Olumlu: tek `setup.exe`; güncelleme aynı paketi yeniden çalıştırmak; mevcut `rc-service install/uninstall` yeniden kullanılır; Defender istisnası açıkça kullanıcının seçimi.
- Olumsuz / maliyet: geliştirme makinesine Inno Setup kurulmalı (`winget install JRSoftware.InnoSetup`); imzasız paket SmartScreen uyarısı verir; Pascal Script'te küçük özel kod (servis durdurma, ProgramData sorusu).
- Etkilenen projeler: yeni `installer/`, `windows-agent` (sürüm, gerekirse `install` için kurulum dostu çıkış kodları), `desktop-app` (sürüm), `docs/` (kullanım kılavuzu).
