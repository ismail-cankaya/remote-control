# mobile-app — Kod Açıklaması

## Özet

- **Ne yapar:** Tek APK'da iki rol ([ADR-0007](../../docs/adr/0007-kotlin-android-agent-in-single-apk.md)):
  - **Kumanda** (Flutter): telefondan PC'yi kontrol eder (Faz 1+).
  - **Ajan** (Kotlin, `android/`): telefonu PC'den kontrol edilebilir kılan foreground service (Faz 4+).
- **Şu anki kapsam (Faz 0):** Uygulama iskeleti — `rc_ui`'nin Türkçe "Cihazlar" ekranıyla açılır. Kimlik `io.rcontrol.mobile`, `minSdk 29`, etiket "Uzaktan Kontrol".
- **Çalıştırma:**
  ```powershell
  cd mobile-app
  flutter pub get
  flutter test
  flutter run                     # bağlı telefonda
  flutter build apk --debug       # build\app\outputs\flutter-apk\app-debug.apk
  ```
- **Klasör yapısı:**
  ```
  lib/main.dart                                   # runApp(RcMobileApp())
  lib/app.dart                                    # RcMobileApp: MaterialApp yapılandırması
  android/app/build.gradle.kts                    # namespace/applicationId io.rcontrol.mobile, minSdk 29
  android/app/src/main/AndroidManifest.xml        # etiket "Uzaktan Kontrol"
  android/app/src/main/kotlin/io/rcontrol/mobile/ # Kotlin kodu (Faz 4'te ajan servisi buraya)
  test/app_test.dart
  ```
- **Bağımlılıklar:** `rc_core`, `rc_ui` (`path:`), `material_ui`, `flutter_localizations`.

## Detaylı

### `RcMobileApp` (`lib/app.dart`)

- `desktop-app`'teki `RcDesktopApp` ile aynı `MaterialApp` yapılandırması: başlık `appTitle`, `locale: tr`, `rc_ui` delegeleri, açık/koyu `buildRcTheme`, ilk ekran `DevicesScreen`. Tekrar büyürse `rc_ui`'ye taşınacak.

### Android yapılandırması

- `namespace` ve `applicationId`: `io.rcontrol.mobile` (şablonun ürettiği `io.rcontrol.rc_mobile` değiştirildi; Kotlin paketi de `io.rcontrol.mobile`).
- `minSdk = 29` (Android 10) — tasarım §3. `targetSdk`/`compileSdk` Flutter varsayılanı (36).
- Derleme Android Studio'nun gömülü JDK'sını ve `GRADLE_USER_HOME=D:\dev\gradle` önbelleğini kullanır.

## Değişiklik Geçmişi

| Tarih | Faz/Adım | Değişiklik |
|---|---|---|
| 2026-12-11 | Faz 0 / Task 9 | Uygulama iskeleti; Android kimliği, minSdk 29, Türkçe etiket |
