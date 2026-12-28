# Geliştirme Ortamı

Bu projeyi derlemek ve test etmek için gereken araçlar, kurulumları ve doğrulanmış sürümler.

## Doğrulanmış Sürümler (2026-12-11)

| Araç | Sürüm | Konum |
|---|---|---|
| Windows | 11 Pro for Workstations 25H2 (10.0.26200) | — |
| Go | 1.27.5 windows/amd64 | `C:\Program Files\Go` |
| Flutter | 3.50.2 stable (framework 7ba05ddf9b) | `D:\dev\flutter` |
| Dart | 3.14.2 (Flutter ile gelir) | `D:\dev\flutter\bin\cache\dart-sdk` |
| Visual Studio | Community 2026 18.10.3 + "Desktop development with C++", Windows SDK 10.0.26100.0 | `C:\Program Files\Microsoft Visual Studio\18\Community` |
| Android Studio | gömülü JDK (Android derlemesi bunu kullanır) | `C:\Program Files\Android\Android Studio` |
| Android SDK | platform `android-36.1`, build-tools `36.0.0`, platform-tools | `%LOCALAPPDATA%\Android\Sdk` |
| Git | sistem `core.longpaths = true` | — |
| FFmpeg | (Faz 5'te kullanılacak) | winget paketi |

## Ortam Değişkenleri (kullanıcı)

| Değişken | Değer | Neden |
|---|---|---|
| `Path` | `D:\dev\flutter\bin` eklendi | `flutter`, `dart` komutları |
| `PUB_CACHE` | `D:\dev\pub-cache` | Paket önbelleği proje ile aynı sürücüde — farklı sürücüde Kotlin eklentileri "different roots" derleme hatası verebiliyor |
| `GRADLE_USER_HOME` | `D:\dev\gradle` | Android derleme önbelleği C:'yi doldurmasın |

VS Code ayarı: `"dart.flutterSdkPath": "D:\\dev\\flutter"`.

## Kurulum Adımları

1. **Windows ayarları (yönetici):**
   - Geliştirici Modu: Ayarlar → Sistem → Geliştiriciler için → Geliştirici Modu → **Evet**. Flutter Windows eklentileri sembolik bağ ister.
   - Uzun yollar: `New-ItemProperty HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem -Name LongPathsEnabled -Value 1 -PropertyType DWORD -Force` ve `git config --system core.longpaths true`.
2. **Go:** resmi kurulum paketi veya `winget install --id GoLang.Go -e`.
3. **Ortam değişkenleri** (Flutter'dan önce):
   ```powershell
   [Environment]::SetEnvironmentVariable('PUB_CACHE', 'D:\dev\pub-cache', 'User')
   [Environment]::SetEnvironmentVariable('GRADLE_USER_HOME', 'D:\dev\gradle', 'User')
   ```
4. **Flutter:** VS Code → Flutter eklentisi → "Flutter: New Project" → "Download SDK" → `D:\dev` (SDK `D:\dev\flutter` olmalı; iç içe `flutter\flutter` oluşursa içeriği bir üst klasöre taşı) → "Add SDK to PATH". Proje oluşturma adımını Esc ile geç.
5. **Android:** Android Studio → SDK Manager → SDK Tools → "Android SDK Command-line Tools (latest)" → Apply. Sonra `flutter doctor --android-licenses` (hepsine `y`). Kullanıcı PATH'ine `%LOCALAPPDATA%\Android\Sdk\platform-tools` (adb).
6. **Telefon:** Geliştirici seçenekleri → USB hata ayıklama; bağlayınca "İzin ver". `adb devices` → `device`.
7. **Doğrula:** `go version`, `flutter doctor -v`.

## Açık Kalan Kurulum Adımları

Faz 0 sırasında henüz tamamlanmamış olanlar (kullanıcı yapacak):

- [ ] Geliştirici Modu — sembolik bağ testi "yönetici yetkisi gerekli" veriyor.
- [ ] Android SDK Command-line Tools + `flutter doctor --android-licenses`.
- [ ] `platform-tools` kullanıcı PATH'inde değil.
- [ ] Telefon `adb devices` listesinde görünmüyor.

## Proje Komutları

| Proje | Test | Derleme / çalıştırma |
|---|---|---|
| `packages/rc_core` | `dart test` | — (kütüphane) |
| `packages/rc_ui` | `flutter test` | — (kütüphane); ARB değişince `flutter gen-l10n` |
| `desktop-app` | `flutter test` | `flutter run -d windows` · `flutter build windows --debug` → `build\windows\x64\runner\Debug\rc_desktop.exe` |
| `mobile-app` | `flutter test` | `flutter run` (telefon) · `flutter build apk --debug` → `build\app\outputs\flutter-apk\app-debug.apk` |
| `windows-agent` | `go test ./...` | `.\scripts\build.ps1` → `bin\rc-service.exe`, `bin\rc-session.exe`; yönetici PowerShell: `rc-service.exe debug` (konsol), `install` / `uninstall`; log `%ProgramData%\RemoteControl\logs\service.log` |
| `installer` | — | `.\installer\build.ps1` (kök klasörden): sürüm denetimi + ajan + `flutter build windows --release` → `installer\stage\`; Inno Setup betiği varsa `installer\dist\RemoteControl-Setup-<sürüm>.exe` |

## Faz 1 Notları

- **`rc-service debug` yönetici ister** (Faz 1'den itibaren). Yöneticisiz çalıştırma veri klasörünü kullanıcı sahipli oluşturur ve servis onu güvenilmez sayardı.
- ⚠️ **Faz 0'dan kalan veri klasörünü bir kez silin:** Faz 0'da `debug` yöneticisiz çalıştığı için `C:\ProgramData\RemoteControl` klasörünün sahibi kullanıcınızdır; Faz 1 servisi bu klasörü bilerek reddeder (olay günlüğünde "Veri klasörü güvenli değil"). Yönetici PowerShell: `Remove-Item -Recurse -Force "$env:ProgramData\RemoteControl"` (yalnız eski log içerir).
- **Güvenlik duvarı:** `install` TCP 47800 için yalnız **Özel (Private)** ağ profilinde gelen kural ekler. Wi-Fi ağınız "Ortak" ise telefon bağlanamaz: *Ayarlar → Ağ ve İnternet → Wi-Fi → (ağ) → Ağ profili türü → Özel*.
- **`rc-testagent`** (geliştirme): `.\bin\rc-testagent.exe --data $env:TEMP\rc-test` — servis kurmadan ajanı çalıştırır, hazır olunca JSON satırı yazar.
- Servis başlamazsa: **Olay Görüntüleyicisi → Windows Günlükleri → Uygulama**, kaynak `RemoteControlAgent`.
- **Geliştirici Modu (Windows) zorunlu:** `desktop-app` artık eklenti kullanıyor (`flutter_secure_storage`); `flutter build windows`/`flutter run -d windows` sembolik bağlantı ister. *Ayarlar → Sistem → Geliştiriciler için → Geliştirici Modu: Açık* (`start ms-settings:developers`).
- **Android derlemesi** kullanıcı ortam değişkenlerini (`GRADLE_USER_HOME=D:\dev\gradle`) görmeli; değişkeni olmayan bir kabukta Gradle dağıtımını yeniden indirmeye çalışır. İlk derlemede Gradle **Android SDK Platform 35**'i kendisi kurar (`mobile_scanner` ister).
- **`rc_core` birlikte çalışma testi:** `cd packages/rc_core; dart test --tags interop --run-skipped` — iki gerçek ajanı sırayla başlatır: `go run ./cmd/rc-testagent` (Go PATH'te veya `C:\Program Files\Go\bin\go.exe`) ve JVM test ajanı (`:agent-core:installDist`; JDK 17+: `RC_JAVA_HOME`, yoksa Android Studio'nun `jbr`'si). Yalnız birini koşmak için `RC_INTEROP_AGENTS=go` veya `jvm`. Makinedeki `PATH`'teki `java` 1.8 olabilir; JVM ajanı için kullanılmaz.
- **Dijital denge motoruyla birlikte çalışma:** digital-balance'da `go build -o <yol>/db-testengine.exe ./cmd/digitalbalance-testengine`, sonra `$env:DIGITAL_BALANCE_ENGINE='<yol>\db-testengine.exe'` ile `windows-agent`'ta `go test ./...` ve `packages/rc_ui`'de `flutter test test/interop`. Değişken yoksa bu testler atlanır.
- **Elle IP ile ekleme / VPN:** mDNS VPN (Tailscale/OpenVPN) üzerinden çalışmaz; telefonda "Cihaz ekle" → PC'nin VPN IP'si + port 47800 + PC'deki 6 haneli kod. Güvenlik duvarı kuralı yalnız Özel profilde açık olduğundan VPN bağdaştırıcısının ağ profili de Özel olmalı.
