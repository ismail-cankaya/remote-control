# desktop-app — Kod Açıklaması

## Özet

- **Ne yapar:** PC'den diğer cihazları (Android telefon; Faz 8'de başka PC'ler) kontrol eden Windows uygulaması. Ayrıca "Bu cihaz" ayarlarıyla yerel `rc-service`'i yönetecek (Faz 1+).
- **Şu anki kapsam (Faz 0):** Uygulama iskeleti — `rc_ui`'nin tema, Türkçe metinler ve "Cihazlar" ekranıyla açılır; `rc_core` bağımlılığı bağlı.
- **Çalıştırma:**
  ```powershell
  cd desktop-app
  flutter pub get
  flutter test
  flutter run -d windows              # geliştirme
  flutter build windows --debug       # build\windows\x64\runner\Debug\rc_desktop.exe
  ```
- **Klasör yapısı:**
  ```
  lib/main.dart          # runApp(RcDesktopApp())
  lib/app.dart           # RcDesktopApp: MaterialApp yapılandırması
  windows/runner/        # Flutter'ın ürettiği Win32 başlatıcı (pencere başlığı: main.cpp)
  test/app_test.dart
  ```
- **Bağımlılıklar:** `rc_core`, `rc_ui` (`path:` ile, [ADR-0008](../../docs/adr/0008-shared-dart-packages.md)), `material_ui`, `flutter_localizations`.

## Detaylı

### `RcDesktopApp` (`lib/app.dart`)

- `MaterialApp`: başlık `RcLocalizations.appTitle` ("Uzaktan Kontrol"), `locale: tr`, `rc_ui` yerelleştirme delegeleri, açık/koyu tema `buildRcTheme`, ilk ekran `DevicesScreen`.
- Uygulamaya özgü kod burada kalır; paylaşılabilecek her ekran/bileşen `rc_ui`'ye gider.
- `mobile-app`'teki `RcMobileApp` ile aynı yapılandırma tekrar ediyor (≈10 satır). Plan: tekrar büyürse `rc_ui`'ye `RcMaterialApp` olarak taşınır.

### `windows/runner/main.cpp`

- Flutter şablonu; yalnızca pencere başlığı `L"Uzaktan Kontrol"` olarak değiştirildi.

## Değişiklik Geçmişi

| Tarih | Faz/Adım | Değişiklik |
|---|---|---|
| 2026-12-11 | Faz 0 / Task 8 | Uygulama iskeleti oluşturuldu |
