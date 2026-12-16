# mobile-app — Kod Açıklaması

## Özet

- **Ne yapar:** Tek APK'da iki rol ([ADR-0007](../../docs/adr/0007-kotlin-android-agent-in-single-apk.md)):
  - **Kumanda** (Flutter): telefondan PC'yi kontrol eder (Faz 1+).
  - **Ajan** (Kotlin, `android/`): telefonu PC'den kontrol edilebilir kılan foreground service (Faz 4+).
- **Şu anki kapsam (Faz 2):** Kumanda: PC ajanını ağda bulur (mDNS), QR veya elle kod + SAS ile eşleşir; cihaz panelinden PC'yi yönetir (güç, sistem bilgisi, ses, işlemler) ve kendi adını değiştirir (ekranlar ve durum `rc_ui`'de). Kimlik `io.rcontrol.mobile`, `minSdk 29`, etiket "Uzaktan Kontrol".
- **Çalıştırma:**
  ```powershell
  cd mobile-app
  flutter pub get
  flutter test
  flutter run                     # bağlı telefonda
  flutter build apk --debug       # build\app\outputs\flutter-apk\app-debug.apk
  cd android; .\gradlew :agent-core:test   # ajan çekirdeği JVM testleri (JAVA_HOME = JDK 17+, ör. Android Studio jbr)
  ```
- **Klasör yapısı:**
  ```
  lib/main.dart                                   # runApp(ProviderScope(child: RcMobileApp()))
  lib/app.dart                                    # RcMobileApp: MaterialApp yapılandırması
  lib/qr_scanner_page.dart                        # QR tarayıcı (mobile_scanner), isPairingQr
  android/app/build.gradle.kts                    # namespace/applicationId io.rcontrol.mobile, minSdk 29
  android/app/src/main/AndroidManifest.xml        # etiket "Uzaktan Kontrol"
  android/app/src/main/kotlin/io/rcontrol/mobile/ # Kotlin kodu (Faz 4'te ajan servisi buraya)
  android/agent-core/                             # Android ajanının saf Kotlin/JVM çekirdeği (Faz 4, ADR-0024)
    src/main/kotlin/io/rcontrol/agent/protocol/   # Message, Codec, ErrorCodes, Limits
    src/test/kotlin/…                             # JUnit 5; ortak vektörler (-Drc.vectors)
  test/app_test.dart
  ```
- **Bağımlılıklar:** `rc_core`, `rc_ui` (`path:`), `material_ui`, `flutter_localizations`.

## Detaylı

### `RcMobileApp` (`lib/app.dart`)

- `desktop-app`'teki `RcDesktopApp` ile aynı `MaterialApp` yapılandırması: başlık `appTitle`, `locale: tr`, `rc_ui` delegeleri, açık/koyu `buildRcTheme`, ilk ekran `DevicesScreen(qrScanner: scanPairingQr)`. Tekrar büyürse `rc_ui`'ye taşınacak.
- `main()` uygulamayı `ProviderScope` içinde başlatır; sağlayıcıların varsayılanları gerçek bağımlılıklardır (`SecurePairedAgentStore`, `BonsoirAgentDiscovery`, `RcAgentGateway`). Testler `overrides` ile sahtelerini verir.

### QR tarama (`lib/qr_scanner_page.dart`)

- `scanPairingQr(context)` tam ekran `QrScannerPage`'i açar; `mobile_scanner` yalnız QR biçimini arar ve `rcontrol://` ile başlayan **ilk** kodu döndürür (`isPairingQr`); başka QR'lar yok sayılır. Geri tuşu → null.

### İndirme hedefi (`lib/download_sink_android.dart`, Faz 3)
- `AndroidDownloadSink` (`rc_ui` `DownloadSink`): yarım dosyalar uygulama önbelleğinde `<cache>/partial/<partialFileName>.rcdl` (`path_provider`; aynı uzak dosya hep aynı yarım dosya → devam). `finish` → `io.rcontrol.mobile/downloads` kanalı `saveToDownloads {path, name}` → kaydedilen yer (`Download/RemoteControl/<ad>`); başarıda yarım dosya silinir, hatada kalır.
- `mobileOverrides` (`app.dart`) `downloadSinkProvider`'ı verir; `main.dart` `ProviderScope`'a geçirir. Yükleme kaynağı `rc_ui` varsayılanı (`file_picker`; Android seçilen dosyayı önbelleğe kopyalar — büyük dosyada bilinen sınırlama).
- **`DownloadsChannel.kt`:** `MediaStore.Downloads`'a `RELATIVE_PATH=Download/RemoteControl/`, `IS_PENDING=1` ile ekler, 64 KB tamponla akışla kopyalar, sonra `IS_PENDING=0`; hata olursa kaydı siler. Kendi dosyalarımızda aynı ad varsa `ad (1).uzantı` (Dart `uniqueFileName` ile aynı kural); başka uygulamanın aynı adlı dosyasında MediaStore adı kendisi değiştirir, dönen yol gerçek adı (sorgulanan `DISPLAY_NAME`) içerir. Kopyalama ayrı iş parçacığında; sonuç ana iş parçacığına gönderilir. `MainActivity.configureFlutterEngine` kanalı kaydeder. İzin gerekmez (minSdk 29).

### `agent-core` — protokol (`io.rcontrol.agent.protocol`, Faz 4)

- Saf Kotlin/JVM Gradle modülü (`:agent-core`); Android API'si kullanmaz. Bağımlılık: `kotlinx-serialization-json` 1.11.0; testler JUnit 5. Bayt kodu hedefi 17 (araç zinciri indirilmez; JDK 17+ ile derlenir).
- `Message` (sealed): `Request(id, method, params: JsonObject?)`, `Response(id, result)`, `ErrorResponse(id, RpcError)`, `Event(event, data: JsonObject?)`. Çözülen istekte/olayda eksik `params`/`data` boş nesnedir. Çözülemeyen mesaja yanıtta `id` 0 (Go ile aynı).
- `Codec.decode(raw)`: önce 1 MiB (`MAX_MESSAGE_BYTES`) ve derinlik 64 (`checkDepth`, Go ile aynı ham metin algoritması), sonra §2 sınıflandırma sırası. Hatalar `ProtocolException(code = invalid_message)`.
- `Codec.encode(m)`: Go `protocol.Encode` ile aynı alan sırası (`id, method, params` / `id, result` / `id, error{code, message, data?}` / `event, data`); geçersiz mesajı reddeder. Go'dan tek fark: `<`, `>`, `&` kaçışlanmaz (JSON olarak eşit).
- `ErrorCodes`: §3'teki tüm kodlar (`ALL` Go `AllCodes` ile aynı sırada).
- `VectorsTest`: `protocol/vectors/valid` (decode → encode → kanonik eşitlik → yeniden decode) ve `invalid` (`invalid_message`).

### Android yapılandırması

- `namespace` ve `applicationId`: `io.rcontrol.mobile` (şablonun ürettiği `io.rcontrol.rc_mobile` değiştirildi; Kotlin paketi de `io.rcontrol.mobile`).
- İzinler (`AndroidManifest.xml`): `INTERNET` (ajan bağlantısı), `CHANGE_WIFI_MULTICAST_STATE` (mDNS), `CAMERA` + `uses-feature camera required=false` (QR; kamerasız cihazda elle kod çalışır).
- `minSdk = 29` (Android 10) — tasarım §3. `mobile_scanner` derlemede Android SDK Platform 35'i ister (Gradle ilk derlemede kendisi kurar). `targetSdk`/`compileSdk` Flutter varsayılanı (36).
- `MainActivity.kt` — `FlutterActivity`; paket `io.rcontrol.mobile`. `configureFlutterEngine` `DownloadsChannel`'ı kaydeder (Faz 3). Kotlin ajan kodu Faz 4'te bu pakete eklenecek.
- Derleme Android Studio'nun gömülü JDK'sını ve `GRADLE_USER_HOME=D:\dev\gradle` önbelleğini kullanır.

## Değişiklik Geçmişi

| Tarih | Faz/Adım | Değişiklik |
|---|---|---|
| 2026-12-11 | Faz 0 / Task 9 | Uygulama iskeleti; Android kimliği, minSdk 29, Türkçe etiket |
| 2026-12-11 | Faz 1 / Task 12 | ProviderScope, QR tarayıcı (mobile_scanner), INTERNET/CAMERA/multicast izinleri |
| 2026-12-11 | Faz 2 / Task 10 | Cihaz paneli (rc_ui) uygulamada açılıyor; uygulama testi |
| 2026-12-15 | Faz 2 / Doküman tamamlama | `MainActivity.kt` açıklandı |
| 2026-12-16 | Faz 3 / Task 10 | `AndroidDownloadSink`, `DownloadsChannel.kt` (MediaStore), `mobileOverrides`; `path_provider` |
| 2026-12-17 | Faz 4 / Task 2 | `:agent-core` modülü; kanonik protokol kodlayıcı ve vektör testleri |
