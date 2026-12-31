# mobile-app — Kod Açıklaması

## Özet

- **Ne yapar:** Tek APK'da iki rol ([ADR-0007](../../docs/adr/0007-kotlin-android-agent-in-single-apk.md)):
  - **Kumanda** (Flutter): telefondan PC'yi kontrol eder (Faz 1+).
  - **Ajan** (Kotlin, `android/`): telefonu PC'den kontrol edilebilir kılan foreground service (Faz 4+).
- **Şu anki kapsam (Faz 4, sürüyor):** Kumanda: PC ajanını ağda bulur (mDNS), QR veya elle kod + SAS ile eşleşir; cihaz panelinden PC'yi yönetir (güç, sistem bilgisi, ses, işlemler, dosyalar) ve kendi adını değiştirir (ekranlar ve durum `rc_ui`'de). Ajan: "Bu cihaz" sekmesinden açılır; PC'den bu telefonun sistem eylemleri, sesi, bilgisi ve dosyaları yönetilir. Kimlik `io.rcontrol.mobile`, `minSdk 29`, etiket "Uzaktan Kontrol".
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
  lib/agent_channel_gateway.dart                  # AgentChannel (platform kanalı), AgentControl, ChannelAdminGateway, sağlayıcılar
  lib/agent_header.dart                           # "Bu cihaz" başı: ajan aç/kapa, İzinler girişi
  lib/permissions_screen.dart                     # İzinler ekranı (beş izin, "Ver")
  android/app/src/main/kotlin/io/rcontrol/mobile/AgentChannel.kt # Flutter ↔ ajan kanalı
  android/app/build.gradle.kts                    # namespace/applicationId io.rcontrol.mobile, minSdk 29
  android/app/src/main/AndroidManifest.xml        # etiket "Uzaktan Kontrol"
  android/app/src/main/kotlin/io/rcontrol/mobile/ # MainActivity, DownloadsChannel
  android/app/src/main/kotlin/io/rcontrol/mobile/agent/ # AgentService, BootReceiver, KeystoreKeyMaterial, NsdAnnouncer, WakeGuard, AgentPrefs,
                                                  #   AndroidPlatform, SystemProbe, AudioControl, RcAccessibilityService, StorageRoots,
                                                  #   PermissionWatcher, MediaScanNotifier
  android/app/src/main/res/xml/accessibility_service_config.xml # erişilebilirlik: yalnız global eylemler
  android/agent-core/                             # Android ajanının saf Kotlin/JVM çekirdeği (Faz 4, ADR-0024)
    src/main/kotlin/io/rcontrol/agent/AgentCore.kt # çekirdeğin kurulumu (servis ve test ajanı ortak)
    src/main/kotlin/io/rcontrol/agent/discovery/  # MdnsTxt (_rcontrol._tcp TXT kaydı)
    src/main/kotlin/io/rcontrol/agent/protocol/   # Message, Codec, ErrorCodes, Limits
    src/main/kotlin/io/rcontrol/agent/server/     # AgentServer (Ktor/Netty TLS), HelloHandler, ConnectionContext, Router
    src/main/kotlin/io/rcontrol/agent/identity/   # Identity, KeyMaterial, FileKeyMaterial (JVM/test)
    src/main/kotlin/io/rcontrol/agent/pairing/    # Sas, PairingSession, PairingRouter, PairedStore, AdminApi
    src/main/kotlin/io/rcontrol/agent/device/     # Platform (arayüz), DeviceRouter, yetenek tablosu, AndroidMapping
    src/main/kotlin/io/rcontrol/agent/fs/         # FsOps, FsRouter, Root/Entry/Listing, fitListing
    src/main/kotlin/io/rcontrol/agent/transfer/   # FilesHandler (/files), UploadIndex, ActivityTracker, RefCountedActivity
    src/main/kotlin/io/rcontrol/agent/testagent/  # JVM test ajanı: Main, FakePlatform, LocalAdminServer
    src/test/kotlin/…                             # JUnit 5; ortak vektörler (-Drc.vectors)
  test/app_test.dart                              # kabuk, "Bu cihaz", manifest
  test/agent_channel_gateway_test.dart            # kanal: JSON çağrılar, hata, olaylar
  test/permissions_screen_test.dart
  ```
- **Bağımlılıklar:** `rc_core`, `rc_ui` (`path:`), `material_ui`, `flutter_localizations`.

## Detaylı

### `RcMobileApp` (`lib/app.dart`)

- `desktop-app`'teki `RcDesktopApp` ile aynı `MaterialApp` yapılandırması: başlık `appTitle`, `locale: tr`, `rc_ui` delegeleri, açık/koyu `buildRcTheme`. Kök `_Shell`: alt `NavigationBar` ile "Cihazlar" (`DevicesScreen(qrScanner: scanPairingQr)`) ve "Bu cihaz" (`ThisDeviceScreen(header: AgentHeader())`, `rc_ui`); iki sekme `IndexedStack` ile canlı (SAS onayı her sekmede sorulur).
- `mobileOverrides`: `AndroidDownloadSink` ve `mobileAdminGateway` (`adminGatewayProvider` → `ChannelAdminGateway`).
- `main()` uygulamayı `ProviderScope` içinde başlatır; sağlayıcıların varsayılanları gerçek bağımlılıklardır (`SecurePairedAgentStore`, `BonsoirAgentDiscovery`, `RcAgentGateway`). Testler `overrides` ile sahtelerini verir.

### Ajan kanalı ve "Bu cihaz" (Faz 4)

- **Kanal** (`AgentChannel.kt` ↔ `lib/agent_channel_gateway.dart`): MethodChannel `io.rcontrol.mobile/agent`, EventChannel `io.rcontrol.mobile/agent/events`.
  - `admin` — argüman JSON `{method, params}`, sonuç JSON (§5.3 ile aynı ad/biçim). Ajan açıkken `AgentCore.admin`'e, kapalıyken `OfflineAdmin`'e (eşleşmiş liste ve iptal `paired.json`'dan; `admin.pairing.*` → `unavailable` "Önce ajanı açın"). `RpcException` → `PlatformException(code, message, data)` → Dart `RcRemoteException`.
  - `agent.status` → `{running, port, connections}` (+ başlatma hatasında `error`), `agent.setEnabled {enabled}` (`AgentPrefs.enabled` + servisi başlat/durdur), `agent.permissions` → beş izin `granted|denied` (`PermissionWatcher.read`, ajan kapalıyken de), `agent.openPermission {name}`: erişilebilirlik ayarları; tüm dosyalar (`ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION`, Android 10'da depolama izni isteği); Rahatsız Etmeyin erişimi; pil muafiyeti isteği; bildirimler (Android 13+ izin isteği, öncesinde uygulama bildirim ayarları); açılamazsa uygulama ayrıntıları.
  - Olaylar JSON `{event, data}`: `admin.pairing.*` (ajan her açıldığında yeniden bağlanır), `agent.statusChanged` (çalışma/bağlantı sayısı değişimi), `agent.permissionsChanged` (`onResume`, izin isteği sonucu, erişilebilirlik hizmeti bağlanma/kopma).
- **Dart:** `AgentChannel implements AgentControl` (`status`, `setEnabled`, `permissions` → ad→bool, `openPermission`, `statusChanged`, `permissionsChanged`, `events`); `ChannelAdminGateway implements AdminGateway` (yalnız `admin.*` olayları; `settings()` null — yönetici onayı Windows'a özgü, ayar satırı gizli); `agentChannelProvider`, `agentControlProvider` (testlerde sahte), `mobileAdminGateway`.
- **`AgentStatusRow`** (Bu cihaz: açık mı, kaç kumanda bağlı) ve **`AgentAccessRows`** (Ayarlar → Bu telefona erişim: uzaktan kontrol anahtarı, "İzinler" → `PermissionsScreen`, ekran paylaşımı) — `agent_header.dart`; `agentStatusProvider` / `agentPermissionsProvider` kanal olaylarıyla yenilenir, kanal yoksa satırlar pasif kalır.
- **`PermissionsScreen`** — beş satır (erişilebilirlik hizmeti, tüm dosyalara erişim, Rahatsız Etmeyin erişimi, pil kısıtlamasından muaf, bildirimler): simge, ad, açıklama; verilmişse "Verildi", değilse "Ver" → `openPermission`. `permissionsChanged` gelince yenilenir.

### Bildirim paylaşımı (Faz 12, ADR-0039)

- **`RcNotificationListener.kt`:** Android'in bildirim dinleyicisi; yalnız anahtar açıkken `PhoneNotifications.hub`'a veri verir. `PhoneNotifications` uygulama adı/simgesi ve uygulama listesini (açılır simgesi olanlar) sağlar. Ayarlar `AgentPrefs.notificationSharing` (başta kapalı) ve `mutedNotificationApps`.
- **Kanal:** `agent.notificationSettings`, `agent.setNotificationSharing {enabled}` → `{enabled, access}`; `agent.notificationApps` → `[{package, label, muted}]`; `agent.setNotificationMuted {package, muted}`; erişim `agent.openPermission {name: "notificationAccess"}`.
- **`lib/notification_settings.dart`:** `NotificationShareRows` (anahtar; açıkken eksik Android erişimi ve uygulama listesi satırı) ve `NotificationAppsScreen` (aranabilir liste, uygulama başına anahtar). Erişim "beş izin" listesinde değildir: yalnız paylaşım açıkken gerekir.

### Gelen arama (2.3.0, ADR-0060)

- **`agent-core/calls`:** `CallNotice` ham bildirim ve ayırma kuralları (`ringing`: çalan arama mı; `stillRinging`: bilinen aramanın güncellemesi hâlâ çalıyor mu). `CallHub` çalan aramaları bellekte tutar, abonelere bildirir, bildirimi kalkanı 1 sn bekler, son arama bitince zili geri verir. `CallRouter` `call.subscribe|silence` (§5.17), her çağrıda izni denetler. Android tarafı `CallPort` arkasındadır.
- **`PhoneCalls.kt`:** süreç boyunca tek `CallHub`; bildirimi `CallNotice`'e çevirir. `RcNotificationListener` bildirim paylaşımından bağımsız olarak besler.
- **`CallSilencer.kt`:** sisteme "arama sesini kapat" isteği ve `RingerHold` (`agent-core`): normal kipi titreşime alır, sonra geri getirir. `callRingerHeld` ayarı süreç ölse de sonraki `refresh`'te dönmesini sağlar; Rahatsız Etmeyin açıkken beklenir (`onInterruptionFilterChanged`).
- **Ayar:** `AgentPrefs.callSharing` (kapalı gelir), kanal `agent.setCallSharing {enabled}`, `agent.notificationSettings` yanıtında `calls`; anahtar `NotificationShareRows`'ta.
- `CallNotice`, `CallHub` ve hatalar arayanı yazmaz. **Denenmedi (gerçek arama).**

### QR tarama (`lib/qr_scanner_page.dart`)

- `scanPairingQr(context)` tam ekran `QrScannerPage`'i açar; `mobile_scanner` yalnız QR biçimini arar ve `rcontrol://` ile başlayan **ilk** kodu döndürür (`isPairingQr`); başka QR'lar yok sayılır. Geri tuşu → null.

### İndirme hedefi (`lib/download_sink_android.dart`, Faz 3)
- `AndroidDownloadSink` (`rc_ui` `DownloadSink`): yarım dosyalar uygulama önbelleğinde `<cache>/partial/<partialFileName>.rcdl` (`path_provider`; aynı uzak dosya hep aynı yarım dosya → devam). `finish` → `io.rcontrol.mobile/downloads` kanalı `saveToDownloads {path, name}` → kaydedilen yer (`Download/RemoteControl/<ad>`); başarıda yarım dosya silinir, hatada kalır.
- `mobileOverrides` (`app.dart`) `downloadSinkProvider`'ı verir; `main.dart` `ProviderScope`'a geçirir. Yükleme kaynağı `rc_ui` varsayılanı (`file_picker`; Android seçilen dosyayı önbelleğe kopyalar — büyük dosyada bilinen sınırlama).
- **`GamepadChannel.kt` (Faz 13):** oyun kolunun telefon tarafı: `rc/gamepad` (`hasMotion`, `vibrate`, `keepScreenOn`) ve `rc/gamepad/motion` (yerçekimi ve istenirse jiroskop; yalnız dinlenirken çalışır).
- **`BluetoothInputChannel.kt` (Faz 14, ADR-0041):** telefonun Bluetooth klavye, fare ve kol olması: `rc/btinput` (`open`, `close`, `retry`, `requestPermission`, `openSettings`, `enableBluetooth`, `discoverable`, `connect`, `disconnect`, `answer`, `send`) ve `rc/btinput/state`. Yalnız Android çağrılarını yapar; kararlar `HidMachine`'dedir. `MainActivity` `onStart`/`onStop` ile görünürlüğü bildirir. Raporlar ve adresler günlüğe yazılmaz.
- **`ClipboardChannel.kt` (Faz 11):** kumanda telefonken kendi panosu; `rc/clipboard` kanalı, `TextClipboard` üzerinde. Android 13+'ta `write` → `notified: true` (kopyalamayı sistem bildirir). Uygulama odağı alınca ve öndeyken kopyalanınca Dart'a `changed` gider; `mark` metni okumadan kopyalamanın kimliğini ve yaşını verir (ADR-0043).
- **`DownloadsChannel.kt`:** `MediaStore.Downloads`'a `RELATIVE_PATH=Download/RemoteControl/`, `IS_PENDING=1` ile ekler, 64 KB tamponla akışla kopyalar, sonra `IS_PENDING=0`; hata olursa kaydı siler. Kendi dosyalarımızda aynı ad varsa `ad (1).uzantı` (Dart `uniqueFileName` ile aynı kural); başka uygulamanın aynı adlı dosyasında MediaStore adı kendisi değiştirir, dönen yol gerçek adı (sorgulanan `DISPLAY_NAME`) içerir. Kopyalama ayrı iş parçacığında; sonuç ana iş parçacığına gönderilir. `MainActivity.configureFlutterEngine` kanalı kaydeder. İzin gerekmez (minSdk 29).

### `agent-core` — protokol (`io.rcontrol.agent.protocol`, Faz 4)

- Saf Kotlin/JVM Gradle modülü (`:agent-core`); Android API'si kullanmaz. Bağımlılık: `kotlinx-serialization-json` 1.11.0; testler JUnit 5. Bayt kodu hedefi 17 (araç zinciri indirilmez; JDK 17+ ile derlenir).
- `Message` (sealed): `Request(id, method, params: JsonObject?)`, `Response(id, result)`, `ErrorResponse(id, RpcError)`, `Event(event, data: JsonObject?)`. Çözülen istekte/olayda eksik `params`/`data` boş nesnedir. Çözülemeyen mesaja yanıtta `id` 0 (Go ile aynı).
- `Codec.decode(raw)`: önce 1 MiB (`MAX_MESSAGE_BYTES`) ve derinlik 64 (`checkDepth`, Go ile aynı ham metin algoritması), sonra §2 sınıflandırma sırası. Hatalar `ProtocolException(code = invalid_message)`.
- `Codec.encode(m)`: Go `protocol.Encode` ile aynı alan sırası (`id, method, params` / `id, result` / `id, error{code, message, data?}` / `event, data`); geçersiz mesajı reddeder. Go'dan tek fark: `<`, `>`, `&` kaçışlanmaz (JSON olarak eşit).
- `ErrorCodes`: §3'teki tüm kodlar (`ALL` Go `AllCodes` ile aynı sırada).
- `VectorsTest`: `protocol/vectors/valid` (decode → encode → kanonik eşitlik → yeniden decode) ve `invalid` (`invalid_message`).

### `agent-core` — sunucu ve kimlik (`io.rcontrol.agent.server`, `.identity`, Faz 4)

- **Ktor 3.6.2 (Netty 4.2.20)**, yalnız `ktor-server-netty` + `ktor-server-websockets`. APK boyutu için hariç tutulanlar: Netty yerel kütüphaneleri (QUIC, epoll, kqueue), HTTP/3, marshalling/protobuf kodlayıcıları, `kotlin-reflect`, HOCON (`com.typesafe:config`). `netty-transport-classes-epoll/kqueue` açıkça eklenir (Ktor kanal türünü seçerken bu sınıfları sorar). Debug APK artışı ≈ 7,98 MB (sınır 8 MB, ADR-0024).
- `AgentServer(cfg, key, hello, router, files)`: `start()` dinlenen portu döner (0 → rastgele), `stop()` açık bağlantıları kapatır ve portu bırakır (Windows dışı sistemlerde `SO_REUSEADDR`). TLS, Ktor'un `sslConnector`'ı yerine `channelPipelineConfig` ile hattın başına eklenen `SslHandler`'dır; `SSLContext` doğrudan `KeyMaterial.keyManagers` ile kurulur (Android Keystore anahtarı dışa aktarılamaz). HTTP/2 kapalı.
- `/ws` bağlantı kuralları Go ajanıyla aynı: en fazla 1 MiB çerçeve (aşılırsa Ktor bağlantıyı kapatır); `hello` öncesi 10 sn (`ServerConfig.helloTimeout`); 15 sn'de bir ping, 15 sn içinde pong gelmezse kapanış (`ServerConfig.pingPeriod`; sessizce kopan kumandanın CPU kilidi bırakılır); ilk mesaj `hello` değilse veya `hello` öncesi geçersiz mesaj → `invalid_message` + kapanış; sürüm uyuşmazlığı → `unsupported_version` + kapanış; ikinci `hello` → `invalid_params`; eşleşmemiş bağlantıda `pairing.*` dışı → `unauthorized`. Kumandadan gelen yanıt/olay yok sayılır.
- İstekler `hello` dışında bağlantı başına en fazla 8 eşzamanlı eşyordamda işlenir (`pairing.confirm` 120 sn bekleyebilir). `Router.handle` hatası `RpcException(code, message, data?, closeAfter)`; diğer istisnalar `internal`.
- `ConnectionContext`: `clientId`/`paired`, `markPaired`, eşzamanlı `send`, `close`, `invokeOnClose`. `AgentServer.connections` açık bağlantılar (olay yayını, iptal).
- `AgentServer(…, activity: ActivityTracker? = null)`: bağlantı eşleşince (`hello` token'ı veya eşleştirme tamamlanınca) `holdWhileOpen` ile bir tutuş alınır, bağlantı kapanınca bırakılır (Android: CPU kilidi yalnız bağlı kumanda varken). `pairedCount: StateFlow<Int>` eşleşmiş açık bağlantı sayısı (bildirimdeki "N bağlı cihaz").
- `HelloHandler(identity: () -> Identity, findClient: (token) -> clientId?)`: §4 yanıtı (`paired`, geçersiz token'da `tokenRejected`).
- `FileKeyMaterial.loadOrCreate(dir, name)`: JVM/test kimliği — EC P-256 + kendinden imzalı sertifika `agent-identity.p12`'de (JDK `keytool` ile üretilir); `fingerprint` = SHA-256(DER).
- Testler: `AgentServerTest` (OkHttp istemcisi, parmak izi sabitlemeli, `127.0.0.1`, rastgele port), `FileKeyMaterialTest`.

### `agent-core` — eşleştirme (`io.rcontrol.agent.pairing`, Faz 4)

- `Sas`: §6 taahhüt ve 6 haneli SAS (ortak `vectors/sas` ile doğrulanır).
- `PairingSession(fingerprint, now, random)`: Go `pairing.Manager`'ın birebir karşılığı — `start()` → `PairingOffer(code, qrSecret, expiresAt)` (5 dk), oturuma ait 5 hatalı deneme (`unauthorized` + `remainingAttempts`), QR yolu (`claim`) yalnız sırrı, SAS yolu (`begin`) yalnız kodu kabul eder, aynı anda tek akış (`unavailable`). `PairingFlow.reveal(nc)` SAS'ı `AdminEvent.SasPending` ile bildirir; `confirm(timeout = 120 sn)` PC kararını bekler (karar önce gelebilir; ret → `unauthorized`, süre → `unavailable`, ikisinde de oturum biter); `abort()` bağlantı kopunca `cancelled`. Hatalar doğrudan `RpcException` (§5.1 tablosu). Olaylar `SharedFlow<AdminEvent>`.
- `PairingRouter(session, store, identity, now, next)`: `pairing.claim|begin|reveal|confirm`; diğer metotlar `next`'e. Bağlantı başına akış, bağlantı kapanınca iptal. Başarıda 32 baytlık token (base64url, 43 karakter) üretir, depoya ekler ve aynı bağlantıyı eşleşmiş yapar. `clientId` ≤ 64, `clientName` ≤ 200, `platform` `android|windows`.
- `PairedStore` / `JsonFilePairedStore(path)`: token'ın yalnız SHA-256 hex özeti; atomik yazma; aynı `clientId` yeniden eşleşince eskisinin yerini alır. `revoke` dinleyicileri (`AgentServer.closeClient`) açık bağlantıları kapatır. `clientIdForToken` = bul + `touch`.
- `AdminApi(session, store, identity, fingerprint, hostIp, port)`: `call(method, params)` — `admin.pairing.start|cancel|decide`, `admin.devices.list|revoke`; `events: Flow<Event>` (`admin.pairing.sasPending|completed|failed`). §7 QR URI'si. Telefonda platform kanalı (`AgentChannel`), JVM test ajanında yerel WebSocket (`LocalAdminServer`) kullanır.
- `OfflineAdmin(store)`: ajan kapalıyken `admin.devices.list|revoke` (aynı biçim, `devicesCall` ortak); `admin.pairing.*` → `unavailable` "Önce ajanı açın". Test: `OfflineAdminTest`.
- `server/Params.kt`: `string`, `optString`, `optBool`, `optLong` (yanlış tip → `invalid_params`).

### `agent-core` — cihaz metotları (`io.rcontrol.agent.device`, Faz 4)

- `Platform` arayüzü: Android'e özgü her şey (`identity`, `osVersion`, `permissions()`, `permissionChanges: Flow<Unit>`, `systemInfo()`, `globalAction`, `audioStreams`/`setStream` (0–100), `ringerMode`/`setRingerMode`, `mediaKey`). `app` modülü gerçeğini verir (Task 10); izin çalışırken geri alınmışsa `PermissionDeniedException(reason)` fırlatır. Enum'lar (`GlobalAction`, `Stream`, `RingerMode`, `MediaKey`) `wire` alanıyla protokol dizgisine eşlenir.
- `capabilities(Permissions)` / `capabilitiesResult`: ADR-0025 tablosu — `power.lock` ve `android.globalAction` erişilebilirliğe, `fs.read|write` tüm dosyalara erişime bağlı (`no_permission`); `audio.*` ve `system.info` her zaman `available`; `fs.recycle`, diğer `power.*`, `process.*` `unsupported`. Sonuçta `session: {active: true, user: null}` ve `permissions` (`granted|denied`).
- `DeviceRouter(platform, next)`: `device.info|capabilities`, `system.info` (platform nesnesi aynen), `power.lock` (= `lockScreen`), `android.globalAction`, `audio.get|set|mute|mediaKey|streams|setStream|ringerMode|setRingerMode`. `audio.get/set/mute` medya akışında; `mute` önceki seviyeyi hatırlar (yoksa açınca 50). Ayarlayan metotlar cihazın yuvarladığı gerçek değeri döner. İzin eksik → `permission_denied` + `data.reason` (`accessibility`, `notification_policy`); `SecurityException` da `permission_denied`. Diğer `power.*`/`process.*` → `unavailable`; tanınmayanlar `next`'e.
- **Pano (Faz 11, ADR-0038):** `clipboard.set` metni `Platform.setClipboard`'a verir (1 bayt–128 KiB, NUL yok; hassas işareti taşınır). `clipboard.get` → `unavailable` + `unsupported`: Android 10+ arka planda pano okutmaz. "Pano paylaşımı" anahtarı `Permissions.clipboard`'dır (`AgentPrefs.clipboardEnabled`, varsayılan açık); kapalıysa `permission_denied` + `clipboard_not_allowed`. Anahtar `agent.clipboardAllowed` / `agent.setClipboardAllowed` ile değişir ve `PermissionWatcher` yeni yetenekleri yayar.
- **Bildirimler (Faz 12, ADR-0039):** `NotificationHub` yalnız paylaşılabilen açık bildirimleri bellekte tutar; süzme `shareable()`'dadır. Android çağrıları ağ beklemez: her abonenin olayları kendi işinde gider, anahtar başına son olay bekler, 256'yı aşan bağlantı kapanır. Paylaşım kapanınca liste ve abonelikler biter. İçerik günlüğe ve `toString`'e yazılmaz.
- `RcNotificationListener` ve `PhoneNotifications` (`app`): sistem bağlar, ajan kapalıyken de yaşayabilir; paylaşım kapalıyken bildirim okunmaz. **Denenmedi (gerçek telefon).**
- `TextClipboard` (`app`): telefonun panosu; hassas işaret `android.content.extra.IS_SENSITIVE`. Okumada önce tanıma bakılır, metin ancak gerekince okunur. Bizim yazdığımız metin `RemoteControl` etiketlidir ve yeni kopyalama sayılmaz; aynı metnin 5 sn içindeki ikinci yazımı atlanır (iki yoldan gelebilir). **Denenmedi (gerçek telefon):** uygulama arka plandayken yazma.
- `broadcastCapabilityChanges(connections)`: `permissionChanges`'te yalnız eşleşmiş bağlantılara `device.capabilitiesChanged`.

### `agent-core` — dosya işlemleri (`io.rcontrol.agent.fs`, Faz 4)

- `FsOps(forbidden, roots, maxEntries = 10 000, onChanged, separator)`:
  - `clean(p)`: mutlak yol; `..`, `.`, ortada boş bileşen, NUL → `invalid_params` (sondaki ayırıcı kabul). JVM test ajanı Windows'ta çalışırsa yalnız sürücü harfli yollar.
  - `resolve(p)` bağları izleyerek gerçek yola (gezinme, indirme); `resolveEntry(p)` son bileşeni izlemeden: gerçek üst klasör + ad (silme, ad değiştirme, oluşturma). İki durumda da hem sözcüksel hem çözülmüş yol `forbidden` köklerine (ve onların gerçek yollarına) karşı denetlenir → `permission_denied`. Böylece `/sdcard` gibi takma adlar ve bağ zincirleri yasak klasöre ulaşamaz.
  - `list` (gizli = `.` ile başlayan; `maxEntries`'te `truncated`), `stat` (girdi + çözülmüş yol), `mkdir` (varsa `conflict`, üst yoksa `not_found`), `rename` (ad: `/` ve NUL yok, `.`/`..` değil, ≤ 255 bayt; hedef varsa `conflict`), `deletePermanent` (bağların içine inmez; yasak bir klasöre rastlarsa ona ve üst klasörlerine dokunmaz, `permission_denied`). Değişiklikten sonra `onChanged(paths)` (medya taraması, Task 10).
  - Girdi: `{name, type: file|dir|link, linkTarget, size, modified (saniyeye kesilmiş UTC), hidden, readOnly}`.
- `fitListing(l)`: Go `fitListing` ile aynı (ikili arama, 4 KB zarf payı, 1 MiB).
- `FsRouter(fs, allFilesGranted, next)`: `fs.roots|list|stat|mkdir|rename|delete`. "Tüm dosyalara erişim" yoksa her `fs.*` → `permission_denied` + `reason: all_files`. `fs.delete`: 1–500 yol; `permanent` `true` değilse isteğin tamamı `unavailable` + `reason: no_recycle` (hiçbir şey silinmez); kalıcı silmede yol başına `{path, ok, code?}`.

### `agent-core` — dosya aktarımı (`io.rcontrol.agent.transfer`, Faz 4)

- `FilesHandler(fs, store, index, activity, maxPerClient = 4, staleAfter = 24 sa, now)` (`HttpRoutes`): Go `transfer.Handler`'ın karşılığı, protocol/README.md §9.
  - Kimlik `Authorization: Bearer <token>` → `store.findByToken`; yok/iptal → 401 (aktarım sayılmaz).
  - `GET /files/download`: `fs.resolve` (bağları izler); tek aralık `a-b`, `a-`, `-n` → 206 + `Content-Range`; birden çok aralık → 200 tam; aralık dışı → 416 + `Content-Range: bytes */<boyut>`; `If-Range` ETag'le uyuşmazsa 200 baştan. Güçlü `ETag` = `"<boyut hex>-<mtime ns hex>"`, `Last-Modified`, `Content-Disposition: attachment; filename*=UTF-8''<Go PathEscape>`. Klasör → 400. Gövde 64 KB parçalarla `FileChannel`'dan akar.
  - `HEAD /files/upload?path[&overwrite]`: `Upload-Offset` = yarım dosya boyutu; `overwrite` verilirse çakışma ön denetimi (hedef var ve `overwrite=0`, hedef klasör ya da aynı hedefe başka kumandanın süren yüklemesi → 409). Aynı kumandanın süren yüklemesi varsa önce onun bitmesi beklenir (`sameClientWait`, 3 sn; Go ile aynı).
  - `PUT /files/upload?path&size&overwrite`: aynı hedefe tek yükleme (başka kumanda 409; aynı kumanda eskisinin bitmesini en çok 3 sn bekler); `Content-Range` başlangıcı yarım dosya boyutu değilse 409 + doğru `Upload-Offset`; devamda toplam boyut dizindekinden farklıysa 400; gövde boyutu aşarsa yarım dosya silinir, 400; eksikse 204 + `Upload-Offset`; tamamsa yarım dosya hedefe taşınır (üzerine yazmada atomik), 201 ve `fs.changed` (medya taraması). Bağlantı koparsa yarım dosya devam için kalır.
  - Yarım dosya: hedefin yanında gizli `.<ad>.rcpart`. Kumanda başına en fazla 4 süren aktarım (indirme + PUT), fazlası 429 (`unavailable`). Diğer yöntem 405, bilinmeyen uç nokta 404 (JSON `{code, message}`).
  - Her indirme/PUT `ActivityTracker.begin()` … `close()` arasında çalışır (iptal ve hata dahil); Task 9'da CPU/Wi-Fi kilidi buna bağlanır.
  - `cleanup()`: dizine kayıtlı, 24 saattir değişmemiş ve süren yüklemesi olmayan `.rcpart`'ları siler; kayıtsız dosyalara dokunmaz.
- `UploadIndex(path, now)`: yarım yüklemelerin kalıcı dizini (`{"<yarım dosya>": {size, created}}`), atomik yazma; bozuksa yok sayılır.
- Task 3'teki `FilesHandler` arayüzünün adı `HttpRoutes` oldu (`AgentServer`'ın ek uç noktaları).

### `agent-core` — Android eşlemeleri (`AndroidMapping`, Faz 4)

- `toPercent(v, max)` / `fromPercent(p, max)`: ses adımı ↔ 0–100, yuvarlayarak; 0 yalnız 0'dan, 100 yalnız en üst adımdan (1–99 hiçbir zaman sessize veya en üste çevrilmez); `max ≤ 100` için gidiş-dönüş aynı adım.
- `ringerFrom/ringerTo` (`RINGER_MODE_SILENT 0, VIBRATE 1, NORMAL 2`), `batteryHealth` (`BATTERY_HEALTH_*` → `good|overheat|dead|over_voltage|cold|unknown`; tanınmayan → null).
- `volumeRoot(appFilesDir, pkg)`, `forbiddenDirs(pkg, dataDir, volumes)`. Test: `AndroidMappingTest`.

### `agent-core` — Bluetooth girişi (`io.rcontrol.agent.btinput`, Faz 14)

- `HidMachine(port)`: Android'siz durum makinesi. Sıra: Bluetooth var mı → izin → açık mı → profil (5 sn yanıt yoksa `unsupported`) → kayıt (5 sn, yoksa `failed`) → `ready` → `connecting` (20 sn) → `connected`. Beklenmeyen kayıt silinmesi bir kez yeniden denenir.
- Girdi yalnız kullanıcının seçtiği bilgisayara gider. Kendiliğinden bağlanan bilgisayar son seçilen değilse ya da kullanıcı onu kestiyse `pending` olur ve `answer(true)` gelene kadar veri almaz; başkası bağlıyken gelen kesilir.
- `onHidden`, `disconnect`, `close`: önce boş raporlar, sonra ayrılma (kayıt 200 ms sonra silinir). `onVisible` kaydı yeniler ve kullanıcının bu oturumda seçtiği bilgisayara yeniden bağlanır.
- `HidPort`: Android tarafı; testte sahtesi (`HidMachineTest`).

### `agent-core` — kurulum, uyanık tutma, keşif (Faz 4)

- `AgentCore(dataDir, key, platform, roots, forbidden, onChanged, activity, host = "0.0.0.0", port = 47800, hostIp)`: `JsonFilePairedStore` (`paired.json`), `PairingSession`, `FsOps` (`dataDir` her zaman yasak), `PairingRouter → DeviceRouter → FsRouter`, `FilesHandler` (`uploads.json`) ve `AgentServer`'ı kurar. `start()` portu döner; iptal dinleyicisi bağlantıları kapatır, `admin` (`AdminApi`) hazır olur, yetenek değişimleri yayılır, yarım yüklemeler saatte bir temizlenir. `stop()` eşleştirmeyi iptal eder, sunucuyu durdurur. Android servisi ve JVM test ajanı bunu kullanır.
- `RefCountedActivity(onFirst, onLast) : ActivityTracker`: ilk tutuş `onFirst`, son tutuşun kapanması `onLast`; bir tutuşu iki kez kapatmak etkisiz; `active` sayaç. Test: `WakeGuardTest`.
- `MdnsTxt`: `SERVICE_TYPE = "_rcontrol._tcp"`, `record(id, name, fp)` → `v, id, name, platform=android, fp` (Go `discovery.TXT` ile aynı; `name=` dahil ≤ 255 bayt, UTF-8 karakter sınırında kırpılır), `instanceName` ≤ 63 bayt. Test: `MdnsTxtTest`.
- `AgentCoreTest`: veri klasörünün yasak olduğunu ve çekirdeğin başladığını doğrular (`Path` bir `Iterable<Path>` olduğundan `list + path` bileşenleri ekler; `listOf(path)` şart).

### `agent-core` — JVM test ajanı (`io.rcontrol.agent.testagent`, Faz 4)

- `application` eklentisi: `.\gradlew :agent-core:installDist` → `mobile-app/build/agent-core/install/rc-testagent-jvm/` (`bin/rc-testagent-jvm(.bat)`, `lib/`). Yalnız testler içindir; gerçek cihaza dokunmaz.
- `Main.kt`: Go `rc-testagent` ile aynı bayraklar (`--data` zorunlu, `--host`, `--port`, `--admin-port`, `--auto-approve`, `--fs-root`) ve aynı tek satırlık JSON hazır satırı (`port, adminPort, fingerprint, deviceId, deviceName, code, qrSecret, adminToken`); stdin kapanınca durur; çıktılar UTF-8. Çekirdeği gerçek bileşenlerle kurar: `FileKeyMaterial`, `JsonFilePairedStore`, `PairingSession`/`PairingRouter` → `DeviceRouter` → `FsRouter`, `FilesHandler`; iptal dinleyicisi bağlantıları kapatır. `--fs-root` yoksa "tüm dosyalara erişim" verilmemiş sayılır; yasak klasör ajanın veri klasörüdür (Android'deki kendi klasörünün eşi). `--auto-approve` SAS'ı 50 ms'de bir PC adına onaylar.
- `FakePlatform`: izinlerin hepsi verilmiş (dosyalar `--fs-root`'a bağlı), eylemleri yalnız kaydeder, ses bellekte; `system.info` Android biçiminde (`cpu.percent: null`, pil ayrıntılı, `model`).
- `LocalAdminServer`: `AdminApi`'yi `ws://127.0.0.1:<adminPort>/admin` üzerinden `Bearer` ile sunar (yanlışsa 401), olayları iletir. Telefonda bu kanal yoktur.

### Android ajan kabuğu (`io.rcontrol.mobile.agent`, Faz 4)

- `AgentService`: `connectedDevice` ön plan servisi. `AgentService.start(ctx)` / `stop(ctx)`. Başlayınca: `AndroidPlatform`, `KeystoreKeyMaterial`, `WakeGuard` (Wi-Fi kilitleri alınır), `AgentCore` (`noBackupFilesDir/agent`, 0.0.0.0:47800, QR host'u etkin ağın IPv4'ü), `NsdAnnouncer`. Bildirim "Uzaktan kontrol açık · N bağlı cihaz" (`pairedCount` ile güncellenir) + "Durdur" (ajanı kapatır, `AgentPrefs.enabled = false`). `AgentService.state: StateFlow<AgentState>` (`running, port, connections, core, error`) — Task 11 platform kanalı bunu okur. Başlatma hatasında servis durur, `error` dolar. Başlatma `StartGuard<AgentCore>` (agent-core) ile: çekirdek bağlamadan önce kaydedilir; başlatma sürerken "Durdur"/`onDestroy` işi iptal edip bekler ve oluşmuş çekirdeği kapatır (port açık kalmaz); başlatma sürerken ikinci başlatma isteği yok sayılır; iptal hata sayılmaz. `PermissionWatcher` başlatma işinden önce ana iş parçacığında kurulur (`onDestroy` ana iş parçacığında beklediği için iş Main'e geçmez). `PermissionWatcher.current` her okumada tazedir (agent-core `LivePermissions`): uygulama açılmadan sistem Ayarları'ndan verilen/geri alınan izin bir sonraki `fs.*` / `device.capabilities` isteğinde görülür ve değişiklik `device.capabilitiesChanged` olarak yayılır.
- `AgentPrefs`: `enabled` (kullanıcı açtıysa açılışta başlar), kalıcı `deviceId` (UUID).
- `BootReceiver`: `BOOT_COMPLETED` ve `MY_PACKAGE_REPLACED`'te `enabled` ise servisi başlatır.
- `KeystoreKeyMaterial.loadOrCreate(name)`: `AndroidKeyStore`'da EC P-256 (`PURPOSE_SIGN`, NONE/SHA-256/384/512), Keystore'un ürettiği kendinden imzalı sertifika (100 yıl); `KeyManagerFactory` Keystore girdisini doğrudan kullanır, anahtar dışa çıkmaz. Parmak izi = SHA-256(DER). Cihazda el sıkışma Task 14 demosunda doğrulanır.
- `WakeGuard`: `PARTIAL_WAKE_LOCK` `RefCountedActivity` ile (bağlı eşleşmiş kumanda veya süren aktarım varken); `WIFI_MODE_FULL_LOW_LATENCY` Wi-Fi kilidi ve çoklu yayın kilidi servis boyunca.
- `NsdAnnouncer`: `NsdManager` ile `_rcontrol._tcp` + `MdnsTxt` kaydı; servis durunca kaldırılır.
- `AndroidPlatform(ctx, prefs, permissions, storage)`: kimlik (`Settings.Global.DEVICE_NAME` yoksa üretici + model; sürüm paket bilgisinden), `osVersion` "Android <sürüm> (API <n>)"; aşağıdakileri birleştirir.
- `SystemProbe`: `system.info` — `cpu.model` (`Build.SOC_MODEL`, API 31+; yoksa boş), `cpu.percent` hep `null`; bellek `ActivityManager.MemoryInfo`; `disks` = `StorageRoots`'un `drive` kökleri (`StatFs`); `network` = IPv4'lü ağlar (`interfaceName`), hızlar cihazın toplam trafiğinden önceki çağrıya göre ve yalnız varsayılan ağda; `battery` yapışkan `ACTION_BATTERY_CHANGED`'den `percent`, `charging` (şarj/dolu), `temperatureC`, `health`; `model` "<Üretici> <model>".
- `AudioControl`: akışlar `media→STREAM_MUSIC, ring, notification, alarm, call→STREAM_VOICE_CALL`; seviye `AndroidMapping` ile 0–100 ↔ adım (akışın en düşük adımının altına inilmez). Rahatsız Etmeyin nedeniyle `SecurityException` ve izinsiz "sessiz" → `PermissionDeniedException("notification_policy")`. Medya tuşları `dispatchMediaKeyEvent` (basma + bırakma).
- `RcAccessibilityService`: yalnız `performGlobalAction` (`back, home, recents, notifications, quickSettings, powerDialog, lockScreen`); olay dinlemez (`accessibilityEventTypes` yok), `canRetrieveWindowContent=false`. Bağlanma/kopma `PermissionWatcher.notifyChanged()`. Bağlı değilse eylem `PermissionDeniedException("accessibility")`.
- `StorageRoots`: birim kökleri `getExternalFilesDirs` → `AndroidMapping.volumeRoot` (minSdk 29'da `StorageVolume.directory` yok); kökler: "Dahili depolama", "SD kart" (`drive`, boyutlu), "İndirilenler", "Belgeler", "DCIM" (`pictures`). `forbidden()` = `AndroidMapping.forbiddenDirs` (iç veri + her birimde `Android/data|obb/<paket>`).
- `PermissionWatcher`: beş izin — erişilebilirlik (hizmet bağlı mı), tüm dosyalar (`isExternalStorageManager`; Android 10'da `WRITE_EXTERNAL_STORAGE`), `isNotificationPolicyAccessGranted`, `isIgnoringBatteryOptimizations`, `areNotificationsEnabled`. Değişince `changes` yayar (→ `device.capabilitiesChanged`). Kaynaklar: `ENABLED_ACCESSIBILITY_SERVICES` `ContentObserver`, hizmet bağlanma/kopma, `MainActivity.onResume`.
- `MediaScanNotifier`: `FsOps.onChanged` ve tamamlanan yüklemeler için `MediaScannerConnection.scanFile` (silinmiş yol kaydı kaldırır).

### Telefonu kamera yapma (2.4, ADR-0061)

- `agent-core` `camera` paketi: `camera.*` yöntemleri ve durum makinesi. Kamera yalnız telefondaki kullanıcı başlatınca açılabilir; uzaktan gelen `camera.start` tek başına kamerayı açmaz.
- `CameraService`: `camera` türünde ön plan servisi (`FOREGROUND_SERVICE_CAMERA`), sürekli bildirim ve **Durdur**. Görüntü ekran yayınıyla aynı WebRTC yolundan gider; ses yoktur.
- `lib/phone_camera.dart`: `PhoneCameraScreen` (bilgisayar seçimi, izin, başlat, durdur) ve **Bu cihaz** sayfasındaki satırı.
- Testler: `agent-core` kamera testleri, `test/phone_camera_test.dart`; `FakeCameraPort` (`rc-testagent-jvm --camera-fake`).

### Android yapılandırması

- `namespace` ve `applicationId`: `io.rcontrol.mobile` (şablonun ürettiği `io.rcontrol.rc_mobile` değiştirildi; Kotlin paketi de `io.rcontrol.mobile`).
- İzinler (`AndroidManifest.xml`): `INTERNET` (ajan bağlantısı), `CHANGE_WIFI_MULTICAST_STATE` (mDNS), `CAMERA` + `uses-feature camera required=false` (QR; kamerasız cihazda elle kod çalışır). Ajan (Faz 4): `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_CONNECTED_DEVICE`, `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, `WAKE_LOCK`, `ACCESS_WIFI_STATE`, `ACCESS_NETWORK_STATE`, `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`; Dosyalar: `MANAGE_EXTERNAL_STORAGE`, `READ/WRITE_EXTERNAL_STORAGE` (`maxSdkVersion=29`) + `requestLegacyExternalStorage`; `ACCESS_NOTIFICATION_POLICY` (sessiz kip). `AgentService` (`foregroundServiceType="connectedDevice"`, dışa kapalı), `RcAccessibilityService` (`BIND_ACCESSIBILITY_SERVICE` ile korunur), `BootReceiver`. Metinler `res/values/strings.xml`, bildirim simgesi `res/drawable/ic_stat_agent.xml`.
- `minSdk = 29` (Android 10) — tasarım §3. `mobile_scanner` derlemede Android SDK Platform 35'i ister (Gradle ilk derlemede kendisi kurar). `targetSdk`/`compileSdk` Flutter varsayılanı (36).
- `MainActivity.kt` — `FlutterActivity`; paket `io.rcontrol.mobile`. `configureFlutterEngine` `DownloadsChannel`'ı (Faz 3) ve `AgentChannel`'ı kaydeder; `onResume` ve izin isteği sonucu `PermissionWatcher.notifyChanged()`. Ajan kodu `agent` alt paketinde.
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
| 2026-12-17 | Faz 4 / Task 3 | Ktor/Netty TLS sunucusu, `hello`, bağlantı kuralları, `FileKeyMaterial`; uygulama `:agent-core`'a bağlı (Netty meta dosyaları paketten çıkarıldı) |
| 2026-12-17 | Faz 4 / Task 4 | Eşleştirme (QR + SAS), eşleşmiş cihaz deposu, `AdminApi`, `AgentServer.closeClient` |
| 2026-12-17 | Faz 4 / Task 5 | `Platform` arayüzü, `DeviceRouter`, yetenek tablosu ve `device.capabilitiesChanged` yayını |
| 2026-12-17 | Faz 4 / Task 6 | `FsOps` / `FsRouter`: yol kuralları, yasak klasörler (bağ ve takma adlar çözülerek), `fitListing`, Geri Dönüşüm yok |
| 2026-12-17 | Faz 4 / Task 7 | `/files` aktarımı (`FilesHandler`, `UploadIndex`, `ActivityTracker`); `HttpRoutes`; `FsOps.changed` |
| 2026-12-17 | Faz 4 / Task 8 | JVM test ajanı (`application`, `installDist`), `FakePlatform`, `LocalAdminServer`; `PairingSession.encode` |
| 2026-12-17 | Faz 4 / Task 9 | Ajan servisi, açılışta başlatma, Keystore kimliği, mDNS duyurusu, uyanık tutma; `AgentCore`, `RefCountedActivity`, `MdnsTxt`, `pairedCount` |
| 2026-12-17 | Faz 4 / Task 10 | Android platformu: sistem bilgisi, ses, erişilebilirlik eylemleri, depolama kökleri, izin izleme, medya taraması; `AndroidMapping` |
| 2026-12-17 | Faz 4 / Task 11 | Ajan platform kanalı (`AgentChannel`), "Bu cihaz" sekmesi (`AgentHeader`), `PermissionsScreen`; `OfflineAdmin`, `PermissionWatcher.read` |
| 2026-12-17 | Faz 4 / Son inceleme | WebSocket ping zaman aşımı (sessiz kopuşta kilit bırakılır) |
| 2026-12-17 | Faz 4 / Son inceleme | `StartGuard`: başlatma sırasında durdurmada sunucu kapanır; `AgentServer` sunucuyu bağlamadan önce kaydeder |
| 2026-12-17 | Faz 4 / Son inceleme | İzinler her okumada taze (`LivePermissions`) |
| 2026-12-18 | Faz 5 / Task 13 | `ChannelAdminGateway.settings()` null; `flutter_webrtc` (PC ekranı izleme; birleşik manifeste yalnız normal düzey `MODIFY_AUDIO_SETTINGS` eklenir, kamera/mikrofon istenmez) |
| 2026-12-18 | Faz 5 / ADR-0029 | `ChannelAdminGateway.setAllowHiddenIndicator` desteklenmiyor (telefon ajanında gösterge ayarı yok) |
| 2026-12-18 | Faz 6 / Task 1 | `screen/ProjectionHolder` (tek MediaProjection + VirtualDisplay), `ConsentActivity` (kilit üstünde onay), `ConsentClicker` (ADR-0031 dar pencere); servis türü `connectedDevice|mediaProjection`; erişilebilirlik dokunma + pencere içeriği; debug `SpikeActivity` ("RC Deneme") |
| 2026-12-18 | Faz 6 / Task 3 | `agent-core/screen`: `parseInput` (§10, Go ile aynı tuş kümesi) ve `GestureMapper` (dokunma, uzun basma, canlı vuruş, tekerlek, Geri/Ana ekran, düzenleme tuşları) |
| 2026-12-18 | Faz 6 / Task 4 | `agent-core/screen`: `ScreenPort`/`MediaSession` arayüzleri, `ScreenManager` (tek yayın, onay 60 sn, cevap 15 sn, ICE 10 sn toleransı, açık tut, döndürme → `screen.resized`), `ScreenRouter` (`screen.*`); yetenekler `screen.view`/`screen.control`; test ajanına `--screen-fake` (`FakeScreenPort`) |
| 2026-12-18 | Faz 6 / Task 6 | `app/screen`: `RcScreenCapturer` (ProjectionHolder'ın tek VirtualDisplay'ine WebRTC yüzeyi), `WebRtcStream` (`MediaSession`: H.264 donanım / VP8 yazılım, yalnız UDP, `input` DataChannel, bit hızı); `io.github.webrtc-sdk:android:150.7871.10` (flutter_webrtc ile tek kopya) |
| 2026-12-18 | Faz 6 / Task 7 | `AndroidScreenPort` (onay: erişilebilirlik bağlıysa etkinlik, değilse bildirim; döndürme dinleyicisi; ekran uyandırma kilidi ≤ 30 dk), `AgentService` ekran bildirimi ("Ekran paylaşılıyor · <kumanda>" / "beklemede", "Durdur" paylaşımı durdurur), `AgentPrefs` `keepSharing`/`autoConsent` (`ScreenSettings`), `AgentChannel` `agent.screenSettings`/`agent.setScreenSettings` |
| 2026-12-18 | Faz 6 / Task 8 | `agent-core` `TextOps` (`applyEdit`, `shouldClick`); `app` `GestureExecutor` (dokunma, uzun basma, canlı vuruş `continueStroke`, kaydırma, sistem eylemleri), `TextEditor` (odaktaki alana yazma/düzenleme, parola alanında bellek içi tampon), `ConsentClicker` yalnız `com.android.systemui` |
| 2026-12-18 | Faz 6 / Task 9 | "Bu cihaz"da `ScreenShareSettingsCard` ("Ekran paylaşımını açık tut", "Ekran kaydı onayını otomatik ver"; erişilebilirlik kapalıyken ikincisi devre dışı; kaydedilemezse geri döner); `AgentControl.screenSettings`/`setScreenSettings`, `ScreenShareSettings`; manifest testi `connectedDevice|mediaProjection` |
| 2026-12-18 | Faz 6 / Son inceleme | Vuruş süreleri sınırlı (60 sn Android sınırı), ekran olay döngüsü hataya dayanıklı + kapsam hata işleyicisi; onay beklemesi stop/bağlantı kapanınca iptal; `ConsentClicker` pencere paketini denetler; ajan kapanınca projeksiyon durur; uyandırma kilidi 20 dk'da yenilenir |
| 2026-12-21 | Faz 7 / Task 2 | `ScreenManager`: aynı boyutlu ekran olayı yok sayılır (gereksiz `screen.resized`/yeniden kurulum yok); hareketler `gestureLock` altında, `end` süren hareketi bekler ve sonraki girişi uygulamaz; kurulumda kaçan projeksiyon kaybı dinleyici kurulunca denetlenir. `ScreenPort.requestConsent(auto, viewer)`; `AgentPrefs.autoConsent()` erişilebilirlik bağlıyken; `ConsentClicker` günlüğünde kumanda ve zaman; `WebRtcStream` DataChannel'ı kapatıp siler |
| 2026-12-21 | Faz 7 / Task 5 | `app/build.gradle.kts`: `key.properties` (şablon `key.properties.example`) varsa release imzası, yoksa release görevleri durur; R8 küçültmesi kapalı (ADR-0033 §7) |
| 2026-12-21 | Faz 7 / 409 + inceleme | `FilesHandler`: `busy` sahibi kumanda + `CompletableDeferred`; `waitFree` aynı kumandada eski yüklemeyi `sameClientWait` (3 sn) bekler, ayırma kilit altında ve zaman aşımı bloğunun dışında; başka kumanda hemen 409 |
| 2026-12-22 | Faz 8 / Task 8 | `ChannelAdminGateway.setAllowSas`: telefonda desteklenmez (ayar satırı zaten gizli) |
| 2026-12-22 | Faz 9 / Task 1 | `main` yazı tipi lisansını kaydeder |
| 2026-12-22 | Faz 9 / Task 2 | `main` → `runRcApp`; kök `RcApp` (kayıtlı mod ve tema) |
| 2026-12-22 | Faz 9 / Task 5 | eşleştirme onayı `PairingHost` ile her sayfada |
| 2026-12-22 | Faz 9 / Task 7 | `PhoneShell` kabuğu, Ayarlar sayfası |
| 2026-12-22 | Faz 9 / Task 9 | `network.metered` kanalı, `meteredProvider` ve `localPortProvider` override'ları |
| 2026-12-22 | Faz 9 / Task 11 | `AgentStatusRow`, `AgentAccessRows`, `ScreenShareSettingsGroup`; ajan durumu provider olarak |
| 2026-12-22 | Faz 9 / Task 13 | `PermissionsScreen` ortak ayar satırlarıyla |
| 2026-12-22 | Faz 9 / Task 14 | Sürüm 0.9.0 |
| 2026-12-22 | Faz 11 / Task 4 | `clipboard.set`, `clipboard.read`/`write` yetenekleri, `TextClipboard`, `AgentPrefs.clipboardEnabled` |
| 2026-12-22 | Faz 11 / Task 5 | Yerel pano: `LocalClipboard` ve `rc/clipboard` kanalı |
| 2026-12-22 | Faz 11 / Task 6 | Erişim ayarlarında **Pano paylaşımı** anahtarı (`clipboardAllowedProvider`) |
| 2026-12-22 | Faz 11 / inceleme | Pano aktarımı günlüğe kumanda adı ve karakter sayısıyla yazılır (metin yazılmaz) |
| 2026-12-22 | Faz 12 / Task 2 | `agent-core/notify`: `NotificationHub` (süzme, abonelik, sınırlı kuyruk), `NotificationRouter`, `notification.read` yeteneği; `ConnectionContext.invokeOnClose` kapanmış bağlantıda hemen çalışır |
| 2026-12-22 | Faz 12 / Task 3 | `RcNotificationListener`, `PhoneNotifications`, bildirim ayarı kanalı; `NotificationShareRows`, `NotificationAppsScreen` |
| 2026-12-22 | Faz 12 / inceleme | Sesli bildirim sessiz güncellemeyle kaybolmaz; okunamayan bildirim atlanır |
| 2026-12-22 | Faz 13 / Task 6 | `GamepadChannel`, `VIBRATE` izni |
| 2026-12-22 | Faz 14 / Task 3 | `HidMachine`, `BluetoothInputChannel`; Bluetooth izinleri (tarama ve konum yok). Gerçek telefonda denenmedi |
| 2026-12-22 | Faz 14 / Task 4 | `mobileOverrides`: `btInputDeviceProvider` |
| 2026-12-22 | Faz 14 / inceleme | `HidMachine`: kesme boş raporlardan 200 ms sonra, yeni bilgisayara eskisi kopunca bağlanır; Bluetooth kapanınca profil bırakılıp yeniden istenir; onay bekleyenin Caps Lock ışığı izlenir |
| 2026-12-22 | Pano eşitleme | `ClipboardChannel`: `mark`, `changed`; `MainActivity.onWindowFocusChanged`; `TextClipboard`: `copiedAt`, `listen`, yinelenen yazma; sürüm 1.4.1 |
| 2026-12-22 | Bilgisayara gönder | `SendTextActivity` (saydam, `sendTextMain` girişi, `rc/send_text` kanalı), `lib/send_text.dart` |
| 2026-12-23 | 1.4.3 | `AndroidFileOpener`, `openFile` kanalı ve `FileProvider` (yalnız `<cache>/view`); `main` önbellek temizliğini başlatır |
| 2026-12-23 | 1.6.0 | Bilgisayarın sesini çalma: `agent-core/audio` (akış, kuyruk), `PcAudioPlayer.kt`, `PcAudioChannel.kt` |
| 2026-12-23 | 1.6.1 | `PcAudioService.kt`: bilgisayarın sesi ön plan servisinde, bildirimden durdurulur |
| 2026-12-23 | 1.8.0 | Fotoğraf yedeği: `agent-core/backup`, `backup/PhotoBackupService.kt`, `PhotoLibrary.kt`, `BackupDb.kt` |
| 2026-12-23 | 1.8.1 | Ev ağında otomatik yedek: `backup/AutoBackup.kt` (JobScheduler, Keystore), `agent-core/backup/AutoBackup.kt` |
| 2026-12-23 | 1.8.2 | Yedekte videolar, yarım kalan liste ve geçmiş (`BackupDb` v2) |
| 2026-12-23 | 1.9.0 | Uyarı dinleyicisi: `agent-core/alerts`, `alerts/PcAlertService.kt`; ortak şifreli kayıt `SealedList` |
| 2026-12-23 | 1.10.0 | Bildirime yanıt: `notification.action`, **Bilgisayardan yanıt** ayarı |
| 2026-12-23 | 1.10.1 | Bildirimin yanıt dışındaki düğmeleri de bilgisayara gider |
| 2026-12-23 | 1.11.0 | Paylaş menüsünden dosya: `share/ShareService` |
| 2026-12-23 | 1.11.1 | Paylaş menüsünde çoklu dosya (`SEND_MULTIPLE`) |
| 2026-12-23 | 1.12.0 | Gelen görseli panoya koyma |
| 2026-12-23 | 1.12.1 | Telefon panosundaki görseli okuma |
| 2026-12-23 | 1.13.0 | Telefonumu bul: `android.ring`, alarm kanalından çalma |
| 2026-12-23 | 1.14.2 | Otomasyon bildirimi |
| 2026-12-23 | 1.14.3 | Bluetooth kumanda: ulaşılan ama klavyeyi reddeden bilgisayar ayırt edilir (`HidMachine.onLink`, `HidNotice.refused`) |
| 2026-12-23 | 1.15.0 | Bluetooth'la eşli bilgisayar listesi (`rc/btinput` `computers`) |
| 2026-12-23 | 1.15.1 | `rc/bttunnel`: RFCOMM köprüsü (`agent-core/bttunnel/Bridge.kt`, `BluetoothTunnelChannel.kt`) |
| 2026-12-23 | 1.15.2 | Uyarılar Bluetooth'tan (`AlertWatcher.tunnel`); telefon ajanının Bluetooth dinleyicisi (`agent/BluetoothListener.kt`) ve kısıtlı yerel kapısı (`AgentServer`) |
| 2026-12-23 | 2.0.0 | `DownloadsChannel`: `newFolder`, `saveToDownloads`'a isteğe bağlı `dir`; klasör `Download/RemoteControl/<klasör>` altına iner (ADR-0057) |
| 2026-12-23 | 2.1.0 | Ana ekran kısayolları (ADR-0058): `agent-core/quick/QuickClient.kt` (tek istek, 8 sn sınırı) ve `QuickStore`; `shortcuts/`: ortak iş ve ön plan servisi (`HomeShortcuts.kt`), araç (`ShortcutWidget.kt`), hızlı ayar düğmeleri (`ShortcutTiles.kt`), `rc/homeShortcuts` kanalı. OkHttp artık uygulamada da |
| 2026-12-23 | 2.3.0 | Gelen arama: `agent-core/calls`, `PhoneCalls.kt`, `CallSilencer.kt`, **Gelen aramaları paylaş** ayarı |
| 2026-12-23 | 2.4 | Kamera yayını, `CameraService`, telefonu kamera yapma ekranı |
| 2026-12-24 | 2.6.0 | `AddressPicker`: yedek ve uyarılar adresleri birlikte yoklar (ADR-0062) |
| 2026-12-24 | 5.6.1 | `parent` uyarısı: parola sıfırlandı, karartma kapatıldı |
| 2026-12-24 | 5.6.2 | Hızlı ayar düğmesi `ChildTile`, `QuickAction.CHILD` |
| 2026-12-24 | 5.6.6 | `parent` uyarısında `off` ve `account` |
| 2026-12-24 | 5.6.7 | `ApproveChannel.kt`: Keystore anahtarı ve parmak iziyle imza |
| 2026-12-24 | 5.6.9 | `alert_ask_new_app` bildirimi |
| 2026-12-24 | 5.6.14 | görev bildirimi |
| 2026-12-24 | 5.7.3 | `agent-core` `netguard/`: `GuardBridge` (bağlantı, durdu bildirimi), `GuardVault` (parola, onay anahtarları, günlük), `GuardRouter` (`netguard.*`); `alerts/AlertHub.kt`; uygulamada `BinderGuardEngine` (ADR-0087) |
| 2026-12-24 | 5.7.4 | `GuardInstaller.kt`: Güvenlik ağı motorunu indirme, imza denetimi, kurma; `guard.setup` ve `guard.install` (ADR-0088) |
| 2026-12-24 | 5.7.6 | `AgentServer.closeClient` ve `FilesHandler.cancelClient`: eşleştirme kaldırılınca süren istekler ve aktarımlar hemen biter |
| 2026-12-24 | 5.8.0 | `GuardInstaller.uninstall`: kaldırma onayı; Güvenlik ağı bildirimi kendi bölümünü açar (ADR-0089) |
| 2026-12-24 | 5.9.0 | `agent-core/child/ChildMode.kt`: izinli uygulama kararı ve süre; `mobile/child/`: kapatan ekran, çıkış, kanal; `child_mode_page.dart` (ADR-0090) |
| 2026-12-24 | 5.10.0 | `CallActions.kt`, `CallHub.act`: aramayı bildirimin düğmesiyle ya da arama hizmetiyle yanıtlama ve reddetme (ADR-0091) |
| 2026-12-24 | 5.11.0 | `BtInputService.kt`, `HidMachine.background`: Bluetooth klavye uygulama arkadayken de bağlı kalır (ADR-0092) |
| 2026-12-24 | 5.12.0 | `AppLanguage.kt`, `values-en/strings.xml`: bildirim, araç ve çocuk ekranı metinleri uygulamanın dilinde; `rc/language` kanalı (ADR-0093) |
| 2026-12-25 | 6.0.0 | `ApkInstaller.kt` (indirme, denetim, kurma; Güvenlik ağıyla ortak), `AppUpdater.kt`, `agent-core/update/UpdateManifest.kt` (ADR-0094) |
| 2026-12-25 | 6.1.0 | Klasör eşitleme: `agent-core/sync` (`planSync`, `LocalFolder`, `SyncRemote`, `SyncRun`, `SyncStore`), `sync/FolderSync.kt` (kayıt, zamanlama), `FolderSyncService`, `FolderSyncChannel`; ortak `backup/PinnedHttp.kt` (ADR-0095) |
| 2026-12-25 | 6.2.0 | Ekran kaydı (ADR-0096): `agent-core` `screen/RecordFrames`, `screen/EncoderTap` (kodlayıcıyı sarar), ekranın ayrı WebRTC fabrikası, bildirimde "KAYDEDİLİYOR" |
| 2026-12-25 | 6.3.0 | Misafir erişimi (ADR-0097): `server/Guest.kt`, `PairedStore.findSession`, `Connection.guest`, süre bitince `AgentServer.guestExpired`; misafire otomatik ekran onayı yok |
| 2026-12-25 | 6.4.0 | Sesli komut (ADR-0098): `voice/VoiceChannel.kt` (`rc/voice`), `SpeechRecognizer`; önce telefonda çalışan tanıma, sonra varsayılan hizmet |
| 2026-12-25 | 6.4.1 | Telefonun erişim noktasında yayın: `agent-core` `screen/LocalInterfaces` (sistemin bildirmediği yerel ağlar), `screen/HotspotNetworkDetector` (WebRTC'nin ağ listesine eklenir; ilk bağlantıdan önce kurulur, flutter_webrtc ve ajan aynı izleyiciyi kullanır) |
| 2026-12-27 | 6.4.3 | `agent/GuardInstaller.kt`: kurulan Güvenlik ağı motoru 1.1.0 |
| 2026-12-28 | 6.5.0 | Çocuk modu `digital_balance_phone` paketine taşındı (ADR-0099); uygulama `agent/RcChildMode.kt` ve `lib/child_mode.dart` ile bağlanır |
| 2026-12-30 | 7.1.0 | `GiveActivity`: hızlı ayar düğmesinden kişi seçme. `QuickClient` önce `balance.get` sorar |
| 2026-12-30 | 7.2.0 | `network_security_config`: şifresiz bağlantı yalnız 127.0.0.1'e açık |
| 2026-12-31 | 7.2.1 | `GET /files/preview` (`PreviewMaker`, `PhotoPreviews`) |
| 2026-12-31 | 7.4.2 | `PcAlertService`: ayar kilidi bildirimi, dokununca `LockPage` |
| 2026-12-31 | 7.4.3 | `lock/PhoneLock`, `LockRouter`: kilit, izin, kurtarma kodu. `AgentChannel` kilitliyken ayar değişikliğini reddeder. `AlertWatcher`: 24 saat ulaşılamayan kilitli telefon |
| 2026-12-31 | 7.4.4 | `PhoneLock.closed(işlev)`: kamera, ana ekran kısayolları ve dosya paylaşma da kapanır |
| 2026-12-31 | 7.4.5 | `PhoneLock` `app`: ana ekran kısayolları, Bilgisayarı ver ve paylaşma menüsü de kapanır |
| 2026-12-31 | 7.5.0 | `PhoneTimeRouter` (`balance.phone.*`), `RcPhoneTime`; sayaç digital-balance 1.5.0'da (`PhoneLimit`) |
| 2026-12-31 | 7.6.0 | `ApproveChannel`: yalnız parmak iziyle açılan anahtar, pencerede bilgisayarın adı |
| 2027-01-01 | 7.7.2 | `PhoneTimePort.set` parametreleri çözmeden Dijital dengeye geçirir. Günlere göre saatler ve eski kaydın taşınması digital-balance'taki `PhoneLimit`'tedir |
