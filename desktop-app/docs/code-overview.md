# desktop-app — Kod Açıklaması

## Özet

- **Ne yapar:** PC'den diğer cihazları (Android telefon; Faz 8'de başka PC'ler) kontrol eden Windows uygulaması. Ayrıca "Bu cihaz" ayarlarıyla yerel `rc-service`'i yönetecek (Faz 1+).
- **Şu anki kapsam (Faz 2):** Sol gezinme: **Cihazlar** (`rc_ui` — keşif, eşleştirme, cihaz paneli: güç, sistem bilgisi, ses, işlemler) ve **Bu cihaz** (yerel servise telefon eşleştirme: QR + 6 haneli kod + geri sayım, PC tarafı SAS onayı, eşleşmiş kumandalar ve erişim iptali).
- **Çalıştırma:**
  ```powershell
  cd desktop-app
  flutter pub get
  flutter test
  flutter run -d windows              # geliştirme
  flutter build windows --debug       # build\windows\x64\runner\Debug\rc_desktop.exe (Geliştirici Modu gerekir: eklentiler sembolik bağlantı kullanır)
  ```
- **Klasör yapısı:**
  ```
  lib/main.dart          # runApp(ProviderScope(child: RcDesktopApp()))
  lib/app.dart           # RcDesktopApp + NavigationRail kabuğu
  lib/admin_gateway.dart # "Bu cihaz" yönetim kanalı: RcAdminGateway, desktopAdminGateway (ekran rc_ui'de)
  windows/runner/        # Flutter'ın ürettiği Win32 başlatıcı (pencere başlığı: main.cpp)
  test/app_test.dart                # kabuk: sekmeler, cihaz paneline geçiş
  test/fake_admin.dart              # AdminGateway sahtesi (uygulama testleri; ekran testleri rc_ui'de)
  ```
- **Bağımlılıklar:** `rc_core`, `rc_ui` (`path:` ile, [ADR-0008](../../docs/adr/0008-shared-dart-packages.md)), `material_ui`, `flutter_localizations`, `flutter_riverpod`.

## Detaylı

### `RcDesktopApp` (`lib/app.dart`)

- `MaterialApp`: başlık `RcLocalizations.appTitle` ("Uzaktan Kontrol"), `locale: tr`, `rc_ui` yerelleştirme delegeleri, açık/koyu tema `buildRcTheme`; kök `_Shell`: `NavigationRail` ile "Cihazlar" (`DevicesScreen`, QR tarayıcısız) ve "Bu cihaz" (`ThisDeviceScreen`). Sekmeler `IndexedStack` içinde canlı kalır: açık eşleştirme oturumu sekme değişince kaybolmaz ve SAS onayı hangi sekmede olunursa olsun sorulur.
- Uygulamaya özgü kod burada kalır; paylaşılabilecek her ekran/bileşen `rc_ui`'ye gider.
- `mobile-app`'teki `RcMobileApp` ile aynı yapılandırma tekrar ediyor (≈10 satır). Plan: tekrar büyürse `rc_ui`'ye `RcMaterialApp` olarak taşınır.

### "Bu cihaz" (`lib/admin_gateway.dart`; ekran `rc_ui`'de, Faz 4)

- Ekran (`ThisDeviceScreen`, `PairingOfferCard`, `PairedClientsList`), `AdminGateway` arayüzü ve `adminGatewayProvider` Faz 4'te telefonla ortak kullanılmak üzere `rc_ui`'ye taşındı (bkz. `packages/rc_ui/docs/code-overview.md`). Burada yalnız Windows'a özgü kanal kalır.
- **`RcAdminGateway`** — `rc_core` `AdminClient` üzerinde ince katman. **`desktopAdminGateway`** (`desktopOverrides` içinde `adminGatewayProvider.overrideWith`): `readAdminToken()` (`%ProgramData%\RemoteControl\admin.token` — yalnız yöneticiler ve etkileşimli oturum okuyabilir, [ADR-0019](../../docs/adr/0019-local-admin-channel.md)) → `ws://127.0.0.1:47801/admin`. Token okunamaz/bağlanılamazsa hata durumu → "Servis çalışmıyor veya bu kullanıcının yetkisi yok" + "Yeniden dene". Bağlantı koparsa (servis yeniden başladı) sağlayıcı kendini yeniler. Otomatik yeniden deneme kapalı.
- Faz 5: `settings()` → `AdminClient.settings()` (`admin.settings.get`; eski servis `unknown_method` dönerse null → ayar satırı gizli), `setElevationMethod` → `admin.settings.set`. Ekran yayını `rc_ui`'de; `flutter_webrtc` Windows eklentisi (libwebrtc ilk derlemede indirilir).

### İndirme hedefi (`lib/download_sink_windows.dart`, Faz 3)
- `WindowsDownloadSink` (`rc_ui` `DownloadSink`): yarım dosyalar `%LOCALAPPDATA%\RemoteControl\partial\<partialFileName>.rcdl`; `finish` kullanıcının İndirilenler klasörüne (`path_provider` `getDownloadsDirectory` → bilinen klasör, taşınmışsa yeni yeri) taşır, aynı ad varsa `ad (1).uzantı` (`uniqueFileName`); farklı sürücüde kopyala + sil. Testte kökler enjekte edilir.
- `desktopOverrides` (`app.dart`) `downloadSinkProvider`'ı verir; `main.dart` `ProviderScope`'a geçirir. Yükleme kaynağı `rc_ui` varsayılanı (`file_picker`).

### `windows/runner/clipboard.{h,cpp}` (Faz 11)
- Bu PC'nin panosu: `ReadClipboardText(allow_sensitive)`, `WriteClipboardText(text, sensitive)`. Kurallar `windows-agent/internal/clipboard` ile aynıdır. `flutter_window.cpp` `rc/clipboard` kanalını ayrı iş parçacığında, aynı anda tek iş olarak yürütür.

### Bildirim alanı simgesi ve uyarı (`runner/tray.{h,cpp}`, `lib/tray_windows.dart`, Faz 12, ADR-0039)

- `Tray`: kendi gizli üst düzey penceresi (`RemoteControlTray`), simge, **Aç**/**Çıkış** menüsü, uyarı (`NIIF_RESPECT_QUIET_TIME`: Rahatsız Etmeyin açıkken çıkmaz). `TaskbarCreated` gelince ve ekleme başarısızsa 2 sn'de bir simge yeniden eklenir. Uzun metin `CutText` ile vekil çift bölünmeden kesilir.
- **Kapatma:** simge açıkken `WM_CLOSE` tam ekranı bitirip pencereyi gizler ve Dart'a `hidden` der (izlenen ekran yayını durur); simge yokken uygulama biter. Kurulum programının kapatma isteği (`WM_ENDSESSION` + `ENDSESSION_CLOSEAPP`) uygulamayı bitirir.
- **Tek uygulama:** `ClaimSingleInstance` — ikinci kez açılan uygulama var olanın penceresini öne getirip çıkar; `--quit` (kaldırma programı) var olanı kapatır.
- **Windows açılınca başlat:** `HKCU\…\Run\RemoteControl` = `"<exe>" --hidden`. Gizli açılışta pencere, yansıtma kapalıysa ya da Dart 30 sn içinde simgeyi açmazsa görünür.
- `rc/tray` kanalı: `setActive {on}`, `notify {title, body, tag}`, `clear {tag}` (gösterilen uyarı bu etiketinse kaldırır, 2.3.0), `takeChat` (mesaj bildiriminden istenen kumanda, bir kez; 3.6.0), `autoStart`, `setAutoStart {on}`; Dart'a `clicked` (etiket: telefonun `deviceId`'si), `chat` (yeni istek var, `takeChat` ile alınır) ve `hidden`. İkinci süreç `--chat=<clientId>` değerini `WM_COPYDATA` ile iletir. Test: `tray_test` hedefi (`canli` argümanı görev çubuğunu kullanır).
- Test hedefi `clipboard_test` (`canli` argümanı panoyu değiştirir). Bulutta MinGW ile derlendi ve Wine'da geçti; `flutter build windows` ile derleme ve gerçek Windows **denenmedi**.

### Sanal kamera (`windows/virtual_camera/`, `runner/virtual_camera.{h,cpp}`, `lib/virtual_camera_windows.dart`, 2.4, ADR-0061)

- **`rc_camera.dll`**: Windows'un kamera hizmetinin yüklediği COM medya kaynağı. `dll.cpp` sınıf fabrikası, `activate.cpp` `IMFActivate` (paylaşım adı ve kullanıcı SID'i buradan geçer), `media_source.cpp` kaynak ve tek akış (NV12; 1280×720 ve 1920×1080, 30 kare). Yeni kare yoksa sonuncuyu, 2 sn'dir gelmediyse siyahı verir. Alıcı akışı `SetStreamState` ile değiştirince olay gönderilmez (Microsoft örneğiyle aynı).
- **`frame_share`**: paylaşılan bellek; üç kare yuvası, sıra numarasıyla kilitsiz okuma. `FrameReader` (DLL) belleği yalnız sistem, LocalService ve verilen kullanıcıya açar; `FrameWriter` (uygulama) bağlanana dek bekler ve alıcının istediği boya `nv12_scale` ile sığdırır.
- **`runner/virtual_camera`**: `VirtualCamera` görüntü izini `flutter_webrtc`'den kimliğiyle bulur, renderer olarak bağlanır; kamerayı ayrı iş parçacığında açar ve kapanana dek tutar. Kapanışta arayüz en çok 1 sn bekler.
- `rc/virtual_camera` kanalı: `status` → `{supported, installed}`, `start {trackId}` (hata: `no_track`, `denied`, `failed`, `cancelled`), `stop`. `installed` yalnız HKLM kaydına bakar; kaydı kurulum programı yapar.
- Test: `virtual_camera_test` hedefi (kayıt ve yönetici istemez): paylaşım, ölçekleme, `IMFSourceReader` ile kare okuma, durdurup sürdürme.

### `windows/runner/main.cpp`

- Flutter şablonu; yalnızca pencere başlığı `L"Uzaktan Kontrol"` olarak değiştirildi.

## Değişiklik Geçmişi

| Tarih | Faz/Adım | Değişiklik |
|---|---|---|
| 2026-12-11 | Faz 0 / Task 8 | Uygulama iskeleti oluşturuldu |
| 2026-12-11 | Faz 1 / Task 13 | "Bu cihaz" ekranı: QR/kod/geri sayım, SAS onayı, eşleşmiş kumandalar ve iptal; NavigationRail; ProviderScope |
| 2026-12-11 | Faz 1 / Son inceleme | Sekmeler IndexedStack ile canlı: eşleştirme/SAS onayı sekme değişiminde kaybolmaz |
| 2026-12-11 | Faz 2 / Task 10 | Cihaz paneli (rc_ui) uygulamada açılıyor; uygulama testi |
| 2026-12-15 | Faz 2 / Doküman tamamlama | Test dosyaları ve `FakeAdmin` açıklandı |
| 2026-12-16 | Faz 3 / Task 10 | `WindowsDownloadSink`, `desktopOverrides`; `path_provider` |
| 2026-12-17 | Faz 4 / Task 11 | "Bu cihaz" ekranı rc_ui'ye taşındı; `lib/admin_gateway.dart` (`RcAdminGateway`, `desktopAdminGateway`); `qr_flutter` bağımlılığı kalktı |
| 2026-12-18 | Faz 5 / Task 13 | `RcAdminGateway.settings/setElevationMethod` (yönetici kontrolü onay yöntemi); `flutter_webrtc` eklentisi kaydı |
| 2026-12-18 | Faz 5 / ADR-0029 | `RcAdminGateway.setAllowHiddenIndicator` |
| 2026-12-18 | Faz 6 / Task 11 | `test/android_screen_test.dart`: Android cihaz panelinde Ekran sekmesi, yan çubuklu görünüm (kod değişikliği yok; panel `rc_ui`'den) |
| 2026-12-22 | Faz 8 / Task 5 | `windows/runner/key_capture_logic` (yutma/iletme kararı; saf, `key_capture_logic_test` hedefiyle testli: işaretli giriş, AltGr'nin sahte Ctrl'si, yakalamadan önce basılı tuş, scancode düzeltmeleri) ve `keyboard_hook` (kendi iş parçacığında `WH_KEYBOARD_LL` + masaüstü değişimi olayı; tuşlar pencereye `WM_APP + 1`/`+ 2`) |
| 2026-12-22 | Faz 8 / Task 6 | `lib/desktop_shell_windows.dart` (`WindowsDesktopShell`, kanal `rc/desktop_shell`) ↔ `runner/flutter_window.cpp` (`startCapture`/`stopCapture`/`setFullscreen`; `key`/`deactivated`): pencere arkaya düşünce ve giriş masaüstü değişince yakalama yerel tarafta biter. `Win32Window::SetFullscreen` kenarlıksız tam ekran |
| 2026-12-22 | Faz 8 / Task 8 | `RcAdminGateway.setAllowSas` |
| 2026-12-22 | Faz 8 / inceleme | `KeyCaptureLogic`: `VK_PACKET` (Unicode metin girişi) yakalanmaz |
| 2026-12-22 | Faz 9 / Task 1 | `main` yazı tipi lisansını kaydeder |
| 2026-12-22 | Faz 9 / Task 2 | `main` → `runRcApp`; kök `RcApp` (kayıtlı mod ve tema) |
| 2026-12-22 | Faz 9 / Task 5 | eşleştirme onayı `PairingHost` ile her sayfada |
| 2026-12-22 | Faz 9 / Task 7 | cihaz sayfası ortak `DevicePage` ile (yan menülü kabuk Task 8) |
| 2026-12-22 | Faz 9 / Task 8 | `PcShell` kabuğu, Ayarlar sayfası |
| 2026-12-22 | Faz 9 / Task 9 | `WindowsDownloadSink.customDir`: seçilen indirme klasörü; kullanılamıyorsa İndirilenler |
| 2026-12-22 | Faz 9 / Task 12 | Günlük dışa aktarma: `runner/log_export.{h,cpp}` (`rc-service.exe export-logs` UAC ile, ayrı iş parçacığında), kanal metotları `canExportLogs`, `exportLogs` |
| 2026-12-22 | Faz 9 / Task 14 | İndirme klasörü `\` ile bitse de yolda tek ayırıcı; sürüm 0.9.0 |
| 2026-12-22 | Faz 11 / Task 5 | Yerel pano: `LocalClipboard` ve `rc/clipboard` kanalı |
| 2026-12-22 | Faz 11 / Task 6 | `RcAdminGateway.setAllowClipboard` |
| 2026-12-22 | Faz 11 / inceleme | Pano sonucu ortak nesnede (`ClipboardJob`), ileti veri taşımaz; geç kalan yazma yapılmaz |
| 2026-12-22 | Faz 12 / Task 5 | `runner/tray.{h,cpp}`, `WindowsTray`; tek uygulama, `--hidden`, `--quit`; pencere kapanınca saat yanına iner; kaldırma programı çalışan uygulamayı kapatır |
| 2026-12-22 | Faz 12 / inceleme | Simge penceresi kurulamazsa pencere görünür; `--quit` kilit açılamasa da iletilir |
| 2026-12-22 | Pano eşitleme ve kol kurulumu | Pano yazarken `RemoteControlClipboard` işareti; `RunServiceElevated`, `installGamepadDriver` kanalı, `WindowsDesktopShell.padDriverStatus`/`installPadDriver`; sürüm 1.4.1 |
| 2026-12-23 | 1.4.3 | `WindowsFileOpener`: önbellekteki dosyayı `Zone.Identifier` ile işaretleyip `ShellExecuteW` ile varsayılan uygulamada açar; `main` önbellek temizliğini başlatır |
| 2026-12-23 | 1.12.0 | Panodaki görseli okuma |
| 2026-12-23 | 1.14.0 | Otomasyon yönetim kanalı |
| 2026-12-23 | 1.15.2 | `rc/bttunnel`: eşli telefona RFCOMM köprüsü (`runner/bluetooth_tunnel.cpp`) |
| 2026-12-23 | 2.0.0 | `WindowsDownloadSink.createFolder` / `finishInFolder`: klasör indirme; silinen hedef klasör yeniden oluşturulmaz |
| 2026-12-23 | 2.3.0 | `rc/tray` `clear`: biten aramanın uyarısı kalkar |
| 2026-12-23 | 2.4 | Sanal kamera: `rc_camera.dll`, `rc/virtual_camera` kanalı |
| 2026-12-24 | 5.6.2 | Tepsi menüsünde işaretli "Şimdi çocuk kullanıyor" satırı |
| 2026-12-24 | 5.6.5 | Tepsi menüsündeki kalan süre satırı çocuk ekranını açar (`status` olayı) |
| 2026-12-24 | 5.7.4 | `installNetworkGuard` kanalı; `WindowsDesktopShell` Güvenlik ağı motorunun kurulumunu da verir (ADR-0088) |
| 2026-12-24 | 5.7.6 | `WindowsDownloadSink` karşıdan gelen adı kendisi de temizler |
| 2026-12-24 | 5.8.0 | `uninstallNetworkGuard`: kurma ile aynı yönetici onayı yolu (ADR-0089) |
| 2026-12-24 | 5.12.0 | `syncDesktopLanguage`: dili tepsiye ve servise iletir; `Tray::SetEnglish` (ADR-0093) |
| 2026-12-25 | 6.0.0 | `updater_windows.dart` ve runner'da `installUpdate` (ADR-0094) |
| 2026-12-25 | 6.3.0 | `RcAdminGateway.startPairing(guest:)`; misafir ekranları `rc_ui` |
| 2026-12-25 | 6.4.2 | Kapanıştaki çökme: `bonsoir_windows`, `pubspec.yaml`'da düzeltilmiş commit'e sabitlendi |
| 2026-12-28 | 6.5.0 | Dijital denge eklentisini kurma ve kaldırma: `WindowsBalanceInstaller`, runner'da `installDigitalBalance` / `uninstallDigitalBalance` (ADR-0099) |
| 2026-12-30 | 7.1.0 | Tepside **Birine ver** altında kişiler, başkasındayken **Geri al** (`rc/tray` `setStatus {people}`, `give`) |
| 2026-12-30 | 7.2.0 | `makeSparse`: yarım video seyrek dosyadır |
