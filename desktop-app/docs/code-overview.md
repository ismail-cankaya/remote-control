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
  lib/this_device/       # "Bu cihaz": admin_gateway, this_device_screen, pairing_offer_card, paired_clients_list
  windows/runner/        # Flutter'ın ürettiği Win32 başlatıcı (pencere başlığı: main.cpp)
  test/app_test.dart                # kabuk: sekmeler, cihaz paneline geçiş
  test/this_device_screen_test.dart # eşleştirme kartı, SAS onayı, iptal (FakeAdmin ile)
  test/fake_admin.dart              # AdminGateway sahtesi: çağrıları kaydeder, olay yayınlar
  ```
- **Bağımlılıklar:** `rc_core`, `rc_ui` (`path:` ile, [ADR-0008](../../docs/adr/0008-shared-dart-packages.md)), `material_ui`, `flutter_localizations`, `flutter_riverpod`, `qr_flutter`.

## Detaylı

### `RcDesktopApp` (`lib/app.dart`)

- `MaterialApp`: başlık `RcLocalizations.appTitle` ("Uzaktan Kontrol"), `locale: tr`, `rc_ui` yerelleştirme delegeleri, açık/koyu tema `buildRcTheme`; kök `_Shell`: `NavigationRail` ile "Cihazlar" (`DevicesScreen`, QR tarayıcısız) ve "Bu cihaz" (`ThisDeviceScreen`). Sekmeler `IndexedStack` içinde canlı kalır: açık eşleştirme oturumu sekme değişince kaybolmaz ve SAS onayı hangi sekmede olunursa olsun sorulur.
- Uygulamaya özgü kod burada kalır; paylaşılabilecek her ekran/bileşen `rc_ui`'ye gider.
- `mobile-app`'teki `RcMobileApp` ile aynı yapılandırma tekrar ediyor (≈10 satır). Plan: tekrar büyürse `rc_ui`'ye `RcMaterialApp` olarak taşınır.

### "Bu cihaz" (`lib/this_device/`)

- **`AdminGateway` / `RcAdminGateway`** — `rc_core` `AdminClient` üzerinde ince katman (testlerde sahtesi). **`adminGatewayProvider`** (`FutureProvider`): `readAdminToken()` (`%ProgramData%\RemoteControl\admin.token` — yalnız yöneticiler ve etkileşimli oturum okuyabilir, [ADR-0019](../../docs/adr/0019-local-admin-channel.md)) → `ws://127.0.0.1:47801/admin`. Token okunamaz/bağlanılamazsa hata durumu → "Servis çalışmıyor veya bu kullanıcının yetkisi yok" + "Yeniden dene". Bağlantı koparsa (servis yeniden başladı) sağlayıcı kendini yeniler. Otomatik yeniden deneme kapalı.
- **`ThisDeviceScreen`** — "Yeni cihaz eşleştir" → `startPairing` → `PairingOfferCard`. Olaylar: `sasPending` → "Telefondaki kod ile aynı mı?" penceresi (SAS + istemci adı; Onayla/Reddet → `decide`); `completed` → kart kapanır, liste yenilenir, "<ad> eşleştirildi"; `failed` (telefon vazgeçti, süre doldu, ret) → açık SAS penceresi kapanır, "Eşleştirme tamamlanamadı".
- **`PairingOfferCard`** — QR (`qr_flutter`, beyaz zemin: koyu temada da okunur), "042 684" biçiminde kod, saniyelik geri sayım; süre dolunca kart kapanır. "Eşleştirmeyi durdur" → `cancelPairing`.
- **`PairedClientsList`** — `pairedClientsProvider` (`admin.devices.list`); "İptal et" → onay penceresi → `revoke` → liste yenilenir.

### İndirme hedefi (`lib/download_sink_windows.dart`, Faz 3)
- `WindowsDownloadSink` (`rc_ui` `DownloadSink`): yarım dosyalar `%LOCALAPPDATA%\RemoteControl\partial\<partialFileName>.rcdl`; `finish` kullanıcının İndirilenler klasörüne (`path_provider` `getDownloadsDirectory` → bilinen klasör, taşınmışsa yeni yeri) taşır, aynı ad varsa `ad (1).uzantı` (`uniqueFileName`); farklı sürücüde kopyala + sil. Testte kökler enjekte edilir.
- `desktopOverrides` (`app.dart`) `downloadSinkProvider`'ı verir; `main.dart` `ProviderScope`'a geçirir. Yükleme kaynağı `rc_ui` varsayılanı (`file_picker`).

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
