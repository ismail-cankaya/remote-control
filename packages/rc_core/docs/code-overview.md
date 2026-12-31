# rc_core — Kod Açıklaması

## Özet

- **Ne yapar:** Kumanda uygulamalarının (`desktop-app`, `mobile-app`) ajanlarla konuşmak için kullandığı ortak Dart katmanı. Arayüz içermez; Flutter'a bağımlı değildir (saf Dart).
- **Şu anki kapsam (Faz 2):** Protokol v1 mesaj zarfı (çözme/kodlama, derinlik ve boyut sınırları), SAS/taahhüt hesapları, sertifika sabitlemeli TLS WebSocket istemcisi, QR ve SAS eşleştirmesi, `device.info`, yerel yönetim kanalı istemcisi, PC kontrol istemcisi (`PcControl`: güç, sistem bilgisi, işlemler, ses, yetenekler); Faz 3: dosya işlemleri istemcisi (`FsClient`) ve devam ettirilebilir aktarım (`TransferClient`).
- **Çalıştırma:**
  ```powershell
  cd packages/rc_core
  dart pub get
  dart test        # vektörler + sahte ajanla istemci testleri
  dart test --tags interop --run-skipped   # gerçek Go ve JVM ajanlarına karşı (RC_INTEROP_AGENTS=go,jvm)
  dart analyze
  ```
- **Klasör yapısı:**
  ```
  lib/rc_core.dart                 # dışa açık API (yalnız buradan import edilir)
  lib/src/protocol/message.dart    # mesaj tipleri, kProtocolVersion, RcProtocolException
  lib/src/protocol/codec.dart      # decodeMessage / encodeMessage
  lib/src/protocol/error_codes.dart# RcErrorCode sabitleri
  lib/src/protocol/limits.dart     # kMaxMessageBytes, kMaxDepth
  lib/src/pairing/sas.dart         # computeCommitment, computeSas
  lib/src/client/channel.dart      # RpcChannel: istek/yanıt eşleştirme, olay akışı
  lib/src/client/connection.dart   # RcConnection: sabitlemeli wss:// bağlantı
  lib/src/client/errors.dart       # RcClientException ailesi
  lib/src/client/hello.dart        # ClientIdentity, hello, connectPaired, deviceInfo
  lib/src/client/paired_agent.dart # PairedAgent (kalıcı kayıt modeli)
  lib/src/client/pairing_uri.dart  # rcontrol://pair QR URI ayrıştırıcı
  lib/src/client/pairing_client.dart # pairWithQr, SasPairing
  lib/src/client/elevation.dart    # Yönetici Modu: ElevationApi, ElevationClient (iki kanal)
  lib/src/client/admin_client.dart # yerel yönetim kanalı istemcisi (desktop-app)
  lib/src/client/app_models.dart   # AppList, AppInfo, WindowInfo, simge ayrıştırma (Faz 10)
  lib/src/client/clipboard_models.dart # ClipboardContent, sınır ve satır sonu (Faz 11)
  lib/src/client/notification_models.dart # PhoneNotification, NotificationEvent (Faz 12)
  lib/src/client/call_models.dart         # PhoneCall, CallEvent (2.3.0)
  lib/src/client/pc_control.dart   # PcControl: Faz 2 PC metotları + Faz 4 Android metotları
  lib/src/client/fs_client.dart    # FsClient: Faz 3 fs.* metotları
  lib/src/client/fs_models.dart    # FsRoot(s), FsEntry, FsListing, DeleteResult
  lib/src/client/transfer_client.dart # TransferClient: /files indirme/yükleme
  lib/src/client/pc_models.dart    # Capabilities, SystemInfo, ProcessInfo, AudioState…
  test/client/*_test.dart          # bağlantı, eşleştirme, URI, yönetim ve PC kontrol testleri (sahte ajanla)
  test/pairing/sas_test.dart       # SAS vektörleri
  test/client/fake_agent.dart      # fixture sertifikalı betiklenebilir TLS ajanı
  test/fixtures/                   # YALNIZ TEST sertifikaları (gizli değil)
  test/interop/interop_test.dart   # gerçek Go ve JVM (Android çekirdeği) ajanlarıyla birlikte çalışma (varsayılan atlanır)
  test/protocol/vectors_test.dart  # ../../protocol/vectors ile sözleşme testleri
  test/protocol/error_codes_test.dart # RcErrorCode.all ↔ README §3
  ```
- **Ana akış:** WebSocket'ten gelen metin → `decodeMessage` → `RcRequest | RcResponse | RcErrorResponse | RcEvent` (sealed; `switch` ile eksiksiz işlenir). Gönderirken mesaj nesnesi → `encodeMessage` → metin.
- **Uygulama gözünden akış:** `RcConnection.connect` (parmak izi sabitli) → `hello` → eşleşmemişse `pairWithQr` / `SasPairing` ile token alınır ve `PairedAgent` olarak saklanır → sonraki açılışlarda `connectPaired` → `PcControl(conn)` üzerinden metot çağrıları; olaylar `conn.events`'ten gelir.

## Detaylı

### `src/protocol/message.dart`

- **Sorumluluk:** Protokolün dört mesaj türünü değer nesneleri olarak tanımlar.
- `const int kProtocolVersion = 1` — `hello` takasında kullanılacak (Faz 1).
- `sealed class RcMessage` ve alt sınıfları: `RcRequest(id, method, params)`, `RcResponse(id, result)`, `RcErrorResponse(id, RcError)`, `RcEvent(event, data)`. `sealed` seçildi çünkü Dart derleyicisi `switch` ifadelerinde tüm türlerin ele alındığını denetler; yeni bir mesaj türü eklenirse eksik kalan her yer derleme hatası verir.
- **Değer eşitliği:** `==`/`hashCode`, iç içe map/list'leri `package:collection` `DeepCollectionEquality` ile karşılaştırır. Testlerdeki "çöz → kodla → çöz aynı mesajı verir" kontrolü buna dayanır.
- `RcProtocolException` — geçersiz girdi için tek hata tipi; çağıran taraf bunu yakalayıp karşıya `invalid_message` döner.

### `src/protocol/codec.dart`

- **`decodeMessage(String raw)`** — `protocol/README.md` §2'deki sınıflandırma sırasını birebir uygular: kök nesne mi → `method`+`event` çakışması → istek → olay → yanıt (`result`/`error`'dan tam biri). Alan doğrulamaları küçük yardımcılarda: `_id` (tam sayı, 0…2^53−1), `_name` (boş olmayan string), `_object` (yoksa `{}`), `_error` (`code`/`message` string).
- `jsonDecode`, `1.5` için `double`, tam sayılar için `int` döndürür; bu yüzden `id is int` kontrolü ondalıklı id'leri ayıklar. Dart VM'de `int` 64 bit olduğundan 2^53−1 kayıpsızdır.
- **`encodeMessage(RcMessage)`** — kanonik biçim: istekte `params`, olayda `data` her zaman yazılır; hata `data`'sı yalnız varsa yazılır (`null` ise yazılmaz); bilinmeyen alanlar zaten modelde tutulmadığı için yazılmaz. Geçersiz mesaj (id aralık dışı, boş `method`/`event`/hata kodu) ve JSON'a çevrilemeyen değer (`DateTime`, `Object`) → `RcProtocolException`.
- **Değiştirilemez gövdeler:** Çözülen `params`/`data` her zaman `Map.unmodifiable` (alan eksik olsa da) — eskiden eksikse `const {}`, varsa değiştirilebilir map dönüyordu (Faz 0 küçük bulgusu).

### `src/protocol/limits.dart`

- `kMaxMessageBytes` (1 MiB), `kMaxDepth` (64). `checkDepth` ham metinde dize dışındaki `{`/`[` sayar ve `jsonDecode`'dan **önce** çalışır; Go'daki `checkDepth` ile aynı algoritma. Böylece 5000 derinlikli bir mesaj `==`/`hashCode`/`encodeMessage` içinde `StackOverflowError` (yakalanamayan `Error`) yerine tipli `RcProtocolException` üretir.

### `src/pairing/sas.dart`

- `computeCommitment(na)`, `computeSas(na:, nc:, fingerprint:, clientId:)` — `protocol/README.md` §6; `package:crypto` (`sha256`, `Hmac`). `test/pairing/sas_test.dart` Go ve Python başvurusuyla aynı vektörleri kullanır.
- **Bilinen sınırlama:** Web hedefinde (JavaScript) `int` 2^53 üstünde hassasiyet kaybeder; proje web hedeflemiyor.

### `src/protocol/error_codes.dart`

- `RcErrorCode` — protokoldeki 10 hata kodu `static const String` olarak (Faz 3: `notFound`, `conflict`); `RcErrorCode.all` tam listedir ve `test/protocol/error_codes_test.dart` README §3 tablosuyla birebir eşleştiğini denetler. Kod içinde string yerine bu sabitler kullanılır.

### `src/client/connection.dart` — `RcConnection`

- `connect(host, port, {pinnedFingerprint, timeout})` → `wss://host:port/ws`. `HttpClient(SecurityContext(withTrustedRoots: false))`: güvenilir kök olmadığı için **her** sertifika `badCertificateCallback`'e düşer (CA imzalı bir sertifika da parmak izi denetimini atlayamaz). Geri çağrı SHA-256(DER)'i kaydeder; sabit parmak izi verilmişse yalnız eşleşeni kabul eder. Uyuşmazlık → `RcPinMismatchException(expected, actual)`; diğer bağlantı hataları → `RcUnreachableException`.
- `request(method, [params])` 10 sn; `requestWithTimeout` (`pairing.confirm` 130 sn). Bağlantı kapanınca bekleyen tüm istekler `RcConnectionClosedException` ile biter. İstek/yanıt eşleştirmesi `channel.dart` (`RpcChannel`) içinde; yönetim istemcisi de aynısını kullanır.

### `src/client/channel.dart` — `RpcChannel`

- WebSocket'i dinler; giden isteklere artan `id` verir ve `Completer` tablosunda bekletir. Gelen `RcResponse`/`RcErrorResponse` aynı `id`'li bekleyeni tamamlar (hata → `RcRemoteException`); `RcEvent` yayın akışına (`events`) gider; çözülemeyen veya ikili mesaj yok sayılır.
- Varsayılan zaman aşımı 10 sn (`RcTimeoutException`); bağlantı kapanınca (`done`) bekleyen her istek `RcConnectionClosedException` ile biter. `RcConnection` ve `AdminClient` aynı sınıfı kullanır — eşleştirme mantığı tek yerde.

### `src/client/errors.dart`

`sealed RcClientException`: `RcRemoteException(code, message, data)` (+ `remainingAttempts`, `reason` = `data.reason`: `accessibility`, `notification_policy`, `all_files`, `no_recycle`, `no_session`), `RcTimeoutException`, `RcConnectionClosedException`, `RcUnreachableException`, `RcPinMismatchException`, `RcPairingException(reason)` — `commitment` | `revoked` | `protocol`. Arayüz Türkçe mesajı bu tiplere göre seçer.

### `src/client/hello.dart`, `paired_agent.dart`, `pairing_uri.dart`

- `ClientIdentity`, `hello()` → `HelloResult`; `connectPaired(agent, me)` sabit parmak izi + token ile bağlanır, `paired == false` ise `RcPairingException('revoked')`. `deviceInfo()` → `DeviceInfo`.
- `PairedAgent` (`toJson`/`fromJson`, `copyWith`). Birincil `host`/`port` + `altAddresses` (`AgentAddress` = `({host, port})`; ör. evde yerel IP, dışarıda Tailscale). `addresses` birincil önde tekrarsız liste; `withPrimary` (eski birincil ek adreslerin başına), `mergeAddresses` (birincil değişmez), `withKept` (elle eklenen), `withAddressName`, `inheritAddresses` (yeniden eşleştirme). `keptAddresses` sınırsızdır ve kendiliğinden düşmez; öğrenilenlerin son `maxLearnedAddresses` (5) tanesi tutulur; `keptAddresses` alanı olmayan eski kayıtta bütün adresler korunur (ADR-0062). `altAddresses` olmayan eski JSON okunur, bozuk ek adres atlanır (`test/paired_agent_test.dart`).
- `PairingUri.parse` — `rcontrol://pair?v=1&…`; şema/sürüm/port/`fp` (64 küçük hex)/`s` (43 base64url) denetimi, hata → `FormatException`.

### `src/client/pairing_client.dart`

- `pairWithQr(uri, me)` — QR'daki parmak izine sabitlenmiş bağlantı, `pairing.claim`.
- `SasPairing.begin` — sabitlemesiz bağlantı (parmak izi SAS ile doğrulanacak) → `pairing.begin` (taahhüt) → rastgele `Nc` ile `pairing.reveal` → `Na`'nın taahhüdü sabit zamanlı karşılaştırılır (uymazsa `commitment`) → `sas` bağlantıda görülen parmak iziyle hesaplanır. `confirm()` PC onayını bekler, `cancel()` bağlantıyı kapatır.

### `src/client/admin_client.dart`

`AdminClient.connect(port: 47801, token)` → `ws://127.0.0.1:47801/admin` (`Authorization: Bearer`); `startPairing` → `PairingOffer` (ayrıştırma `PairingOffer.fromResult`, `PairedClient.listFromResult` — telefondaki platform kanalı da kullanır), `cancelPairing`, `decide`, `listDevices` → `PairedClient`, `revoke`, `events` (`admin.pairing.*`). `readAdminToken()` → `%ProgramData%\RemoteControl\admin.token`.

### `src/client/pc_control.dart`, `pc_models.dart` — PC kontrolü
- `PcControl(RcConnection)`: `capabilities()`, `capabilityChanges` (olay `device.capabilitiesChanged`), `shutdown/restart({delaySeconds, force})` → `DateTime` (UTC; 0–600 dışı `ArgumentError`), `cancelPower()`, `powerState()` → `PowerPending?`, `sleep/hibernate/logoff({force})/lock`, `systemInfo()`, `processes()`, `killProcess(pid, {name})` (ad verilirse ajan PID başka işleme geçtiyse reddeder), `audio/setVolume(0–100)/setMuted`, `mediaKey(MediaKey)`. Android (Faz 4): `globalAction(GlobalAction)` (`name` = protokol `action`), `audioStreams()` → `List<StreamVolume>`, `setStream(AudioStream, 0–100)` → güncel liste (ayarlanan akış ajanın gerçek değeriyle), `ringerMode()` / `setRingerMode(RingerMode)` → `RingerMode`.
- Modeller: `Capabilities` (`of(Cap.x)`; tanınmayan durum ve eksik ad `unsupported`), `CapabilityState` (`available`, `noSession`, `noPermission`, `unsupported`), `Cap` sabitleri (Faz 3: `fsRead`, `fsWrite`, `fsRecycle`; Faz 4: `androidGlobalAction`, `audioStreams`, `audioRinger`), `SystemInfo` (`CpuInfo` — `percent` Android'de `null`, `MemoryInfo`, `DiskInfo`, `NetInfo`, `BatteryInfo?` — Android'de `temperatureC`, `health`, `activeWindow?`, `model?`), `Capabilities.permissions` → `AgentPermissions?` (Android'in beş izni; Windows'ta null), `GlobalAction`, `AudioStream`, `StreamVolume` (`listFromJson` tanınmayan akışı atlar), `RingerMode` (bilinmeyen kip `RcProtocolMismatchException`), `ProcessInfo`, `AudioState`, `PowerPending`/`PowerAction`, `MediaKey` (`name` = protokol anahtarı).
- Ayrıştırma sıkıdır: eksik veya yanlış tipli alan → yeni `RcProtocolMismatchException(detail)` (`errors.dart`).
- **Oyun kolu (Faz 13, `gamepad_client.dart`, `gamepad_models.dart`):** `GamepadClient` yalnız sinyalleşme (`status`, `start`, `answer`, `stop`, `stopped`); `PadReport.encode(seq)` ve `PadRumble.tryParse` DataChannel'ın ikili biçimidir (§11), Go ile ortak vektörle sınanır.
- **Pano (Faz 11, `clipboard_models.dart`):** `watchClipboard()` → `ClipboardMark` (kimlik, yaş) ve `clipboardChanges` (kimlikler) eşitleme içindir (ADR-0043). `clipboard({allowSensitive})` → `ClipboardContent` (`needsConsent`: hassas, metin gelmedi), `setClipboard(text, {sensitive})`. Metin en çok 128 KiB; hata iletisinde ve `toString`'de metin yoktur.
- **Bildirimler (Faz 12, `notification_models.dart`, §5.14):** önce `subscribeNotifications(true)`, sonra `notifications()`; `notificationEvents` yalnız abonelikten sonra gelir. Bozuk kayıt atlanır; `toString` içerik yazmaz.
- **Gelen arama (2.3.0, `call_models.dart`, §5.17):** `subscribeCalls(true)` o an çalanları döner, `callEvents` (`CallIncoming`, `CallEnded`) yalnız abonelikten sonra gelir; `silenceCall(id)`. Bozuk kayıt atlanır; `toString` arayanı yazmaz.
- **Uygulamalar (Faz 10, `app_models.dart`):** `apps({refresh})` → `AppList(apps, ready)` (`ready: false` = PC tarıyor), `appIcons(ids)` (1–24) → kimlik → PNG ya da null, `launchApp(id)`, `windows()` → `WindowInfo`, `activateWindow(id)`, `closeWindow(id)`. Bozuk kayıt ya da simge yalnız kendini düşürür; `AppSource` tanınmayan kaynakta `other`.
- Birlikte çalışma testi `rc-testagent` ile yetenekleri (yardımcı yok → `no_session`), gerçek sistem bilgisini, işlem listesini, ajan sürecinin korunmasını ve dry-run kapatma/iptali doğrular.

### `src/client/fs_client.dart`, `fs_models.dart` — dosya işlemleri (Faz 3)
- `FsClient(RcConnection)`: `roots()` → `FsRoots(separator, roots)` (`drive`, `desktop`, `documents`, `downloads`, `pictures` — Android DCIM; bilinmeyen `kind` → `FsRootKind.other`; boyutlar yalnız sürücülerde), `list(path, {showHidden=false})` → `FsListing(path, entries, truncated)`, `stat(path)` → `FsEntry` (`path` dolu), `mkdir`, `rename(path, newName)` → yeni tam yol, `delete(paths, {permanent=false})` → yol başına `DeleteResult(path, ok, code?)`.
- `FsEntry.isDir` klasörü ve klasöre giden bağlantıyı kapsar; `isLink` bağlantı. Bilinmeyen `type` → `RcProtocolMismatchException` (sessizce dosya sayılmaz).
- `unavailable` + `data.reason: "no_session"` → `RcNoSessionException` (`RcRemoteException`'ın alt türü; arayüz kalıcı silmeyi sorar). Diğer hatalar `RcRemoteException` olarak aynen.
- `join(dir, name)`: ayırıcı yolun biçiminden (`C:\…` → `\`, `/…` → `/`), belli değilse son `roots()` yanıtından.

### `src/client/transfer_client.dart` — `/files` aktarımı (Faz 3)
- `TransferClient(PairedAgent)`: kontrol kanalıyla aynı sabitleme (`pinnedHttpClient`, `connection.dart`'ta paylaşılır), `Authorization: Bearer <token>`. `close()` istemciyi kapatır.
- `download(remotePath, partial, {etag})` → `Transfer`: `partial` doluysa ve `etag` verildiyse `Range: bytes=<boyut>-` + `If-Range`; `206` sona eklenir (`Content-Range` başlangıcı denetlenir), `200` dosyayı baştan yazar (`restarted: true`), `416` baştan bir kez daha. ETag yoksa yarım dosyaya güvenilmez. Yazma `RandomAccessFile` ile, akış her parçada duraklatılır (geri basınç); eksik gövde → `RcConnectionClosedException`.
- `upload(local, remotePath, {overwrite})`: önce `HEAD …&overwrite=` → ofset (ve çakışmada gövde gönderilmeden `RcTransferConflict`; PUT'un erken 409'u gerçek istemcide görülemiyordu); ofset > 0 ise `Content-Range`; `201` tamam, `409`/`204` + `Upload-Offset` bir kez ajanın ofsetinden yeniden.
- **Boşta kalma:** `TransferClient(agent, {idleTimeout = 30 sn})` — yanıt başlığı veya indirme verisi bu süre gelmezse `RcConnectionClosedException` (RST'siz ağ kopuşunda askıda kalmaz; akış duraklatılmışken sayaç durur). Yüklemede de aynı süre: gövde parçası `idleTimeout` boyunca gönderilemezse (ajan okumayı bıraktı) dosya aboneliği kapatılır, istek kesilir → `RcConnectionClosedException`; iptal ise yalnız isteği keser ve gövde yazımının bitmesini bekler (hemen dönülürse ajan kopan PUT'u fark etmeden gelen HEAD 409 alıyordu; birlikte çalışma testi yakaladı).
- `Transfer.etag`: yanıt gelince dolar, aktarım hatayla bitse de kalır — kopan indirme bununla sürdürülür.
- `Transfer`: `progress` (yayın akışı, `TransferProgress(transferred, total)`, parça başına), `done` → `TransferResult(completed, etag, restarted)`; `cancel()` → `completed: false`, yarım dosya/parça kalır. Hatalar: HTTP hata gövdesi `{code,message}` → `RcRemoteException` (409 → `RcTransferConflict`), bağlantı hatası → `RcUnreachableException`, sertifika uyuşmazlığı → `RcPinMismatchException`, yarıda kopma → `RcConnectionClosedException`.
- **İki ajan (Faz 4):** tüm grup `RC_INTEROP_AGENTS`'taki her ajan için tekrarlanır (varsayılan `go,jvm`). Go: `go run ./cmd/rc-testagent`. JVM: `mobile-app/android`'de `:agent-core:installDist` (bir kez), sonra `java -cp <install>/lib/* io.rcontrol.agent.testagent.MainKt` (JDK: `RC_JAVA_HOME`, Android Studio JBR veya `JAVA_HOME`). Platforma özgü testler koşulla eklenir (`--run-skipped` atlananları da koşturur): Go'da PC kontrolü, JVM'de Android kontrolü (yetenekler, medya sesi, kilit, desteklenmeyen kapatma). Dosya testinde `fs.recycle` Go'da `no_session`, JVM'de `unsupported`; JVM'de `permanent:false` silme `unavailable` + `no_recycle`; iki ajanda kalıcı silme.
- Birlikte çalışma testi `rc-testagent --fs-root` ile: kök sınırı, 8 MiB indirme ve yüklemeyi ~3 MiB'de iptal edip sürdürür, SHA-256 karşılaştırır; var olan hedefe yükleme çakışma verir.

### `src/client/screen_client.dart`, `screen_models.dart` — ekran yayını sinyalleşmesi (Faz 5)
- `ScreenClient(RcConnection)`: `monitors()`, `start({monitor, quality, hideIndicator})` → `ScreenOffer` (30 sn süre: ajanın en kötü süresi ≈ 22 sn; `encoder` boşsa görüntü onaydan / ekran açılınca gelir), `answer(sdp)`, `configure({monitor?, quality?})` (yalnız verilen alanlar gönderilir), `elevate({password?})` (75 sn: PC sorusu 60 sn), `stop()`. Görüntü ve giriş WebRTC ile akar; bu sınıf WebRTC kurmaz.
- `events`: bağlantı olaylarından yalnız `screen.*` → `ScreenStopped(reason)`, `ScreenDesktopChanged(secure)`, `ScreenElevationRequired(ElevationReason, ElevationMethod)` (bilinmeyen neden `other`, bilinmeyen yöntem `password`), `ScreenElevated`; Android: `ScreenConsentPending(auto)`, `ScreenResized(width, height)`. `startTimeout` 75 sn (telefonda onay ≤ 60 sn).
- Hatalar `RcRemoteException`: `reason` (`busy`, `unsupported`, `not_streaming`, `bad_password`, `locked_out`, `rejected`, `timeout`, `no_session`), `remainingAttempts`, `retryAfter`.
- `AdminClient.settings()` / `setElevationMethod(m)` → `AgentSettings(elevationMethod)`.
- Birlikte çalışma (`interop_test`, yalnız Go, `rc-testagent --screen-fake`): yetenek `screen.view`, monitör, teklif SDP'si (`m=video`, `H264`), ikinci `start` → `busy`, bozuk cevap → `invalid_params`, yanlış parola → `bad_password` (kalan 4), doğru parola → `screen.elevated`, `stop` → `screen.stopped {client}`, ikinci `stop` → `not_streaming`, ayar değişikliği.

### `src/client/camera_client.dart`, `camera_models.dart` — telefon kamerası (2.4, ADR-0061)
- `CameraClient(RcConnection)`: `start()` → `CameraOffer`, `answer(sdp)`, `configure(...)`, `stop()`; `events` → `CameraStopped(reason)`, `CameraChanged(settings)`. Yetenek `camera.stream`: telefonda kamera başlatılmadıkça `available` olmaz.
- Birlikte çalışma testi yalnız JVM ajanıyla (`--camera-fake`).

### Testler — `test/protocol/vectors_test.dart`

- Depo kökündeki `protocol/vectors/valid` ve `invalid` dosyalarını okur (test çalışma dizini paket köküdür, yol `../../protocol/vectors`).
- Her geçerli vektör: tür doğru mu, kanonik kodlama doğru mu, gidiş-dönüş aynı mı. Her geçersiz vektör: `RcProtocolException` fırlatılıyor mu. Vektör sayıları (geçerli 32, geçersiz 21, SAS 3) da kontrol edilir; yeni vektör eklenince sayı güncellenir.
- Aynı vektörleri Go tarafı (`windows-agent/internal/protocol`) da çalıştırır — iki dilin protokolden sapması böylece yakalanır.

## Değişiklik Geçmişi

| Tarih | Faz/Adım | Değişiklik |
|---|---|---|
| 2026-12-11 | Faz 0 / Task 4 | Paket oluşturuldu; protokol v1 mesaj zarfı ve vektör testleri |
| 2026-12-11 | Faz 1 / Task 3 | Derinlik/boyut sınırları, kodlayıcı doğrulaması, değiştirilemez gövdeler, SAS/taahhüt |
| 2026-12-11 | Faz 1 / Task 10 | TLS sabitlemeli bağlantı, QR/SAS eşleştirme, yönetim istemcisi, Go ajanıyla birlikte çalışma testi |
| 2026-12-11 | Faz 2 / Task 1 | Vektör sayısı testi 20'ye güncellendi (Faz 2 protokol vektörleri) |
| 2026-12-11 | Faz 2 / Task 8 | PcControl istemcisi ve modelleri, RcProtocolMismatchException, PC kontrol birlikte çalışma testi |
| 2026-12-11 | Faz 2 / Son inceleme | killProcess listede görülen adı gönderir |
| 2026-12-15 | Faz 2 / Doküman tamamlama | Kapsam Faz 2'ye güncellendi; dosya bazlı klasör haritası, uygulama akışı, `RpcChannel` bölümü; vektör sayıları düzeltildi (20/21) |
| 2026-12-16 | Faz 3 / Task 1 | `notFound`, `conflict`, `RcErrorCode.all`; README §3 eşleşme testi; vektör sayısı 26 |
| 2026-12-16 | Faz 3 / Task 6 | `FsClient` ve dosya modelleri; `RcNoSessionException` |
| 2026-12-16 | Faz 3 / Task 7 | `TransferClient`, `RcTransferConflict`, `pinnedHttpClient`; dosya interop testi |
| 2026-12-16 | Faz 3 / Task 9 öncesi | `Transfer.etag` (hatada da), `idleTimeout` |
| 2026-12-17 | Faz 4 / Task 1 | `CapabilityState.noPermission`; `Cap.androidGlobalAction`, `audioStreams`, `audioRinger`; 32 geçerli vektör |
| 2026-12-17 | Faz 4 / Task 8 | Birlikte çalışma testleri Go ve JVM ajanına karşı (`AgentKind`, `RC_INTEROP_AGENTS`) |
| 2026-12-17 | Faz 4 / Task 11 | `PairingOffer.fromResult`, `PairedClient.listFromResult` (AdminClient ve mobil kanal ortak) |
| 2026-12-17 | Faz 4 / Task 12 | Android kontrol metotları (`globalAction`, `audioStreams`, `setStream`, `ringerMode`, `setRingerMode`), `cpu.percent` null, `model`, pil ayrıntıları, `AgentPermissions`, `FsRootKind.pictures`, `RcRemoteException.reason`; vektör testleri (`pc_models_test`) |
| 2026-12-17 | Faz 4 / Task 13 | Yüklemede boşta kalma süresi (Faz 3 ertelenen bulgu 2) |
| 2026-12-17 | Faz 5 / Task 1 | `Cap.screenView`, `Cap.screenControl`; vektör sayısı 40 |
| 2026-12-18 | Faz 5 / Task 10 | `ScreenClient` (`screen.*` sinyalleşme + `ScreenEvent` olayları), `screen_models.dart` (`ScreenQuality`, `ElevationMethod`, `ElevationReason`, `MonitorInfo`, `ScreenOffer`, `ScreenConfig`, `AgentSettings`), `RcRemoteException.retryAfter`, `AdminClient.settings/setElevationMethod`; Go ajanına karşı ekran birlikte çalışma testi |
| 2026-12-18 | Faz 5 / Son inceleme | `ScreenClient.startTimeout` 30 sn (ajanın en kötü süresinin üstünde) |
| 2026-12-18 | Faz 5 / ADR-0029 | `ScreenClient.start(hideIndicator)`, `ElevationReason.adminSession`, `AgentSettings.allowHiddenIndicator`, `AdminClient.setAllowHiddenIndicator` |
| 2026-12-18 | Faz 6 / Task 5 | `ScreenConsentPending`, `ScreenResized`; `startTimeout` 30 → 75 sn; JVM ajanına karşı Android ekran birlikte çalışma testi (`--screen-fake`) |
| 2026-12-21 | Faz 7 / Task 6 | Birlikte çalışma: kopan kumanda aynı kimlikle yeniden bağlanıp yayını "meşgul" almadan başlatır (Go, JVM) |
| 2026-12-21 | Faz 7 / Task 8 sonrası + inceleme | `PairedAgent.altAddresses`/`addresses`/`withPrimary`/`mergeAddresses` (çoklu adres). `RcConnection.connect(keepAlive:)` — `WebSocket.pingInterval` varsayılan 10 sn; pong gelmezse kanal kapanır, sessiz kopma fark edilir (`connection_test` veriyi yutan TCP aracıyla; birlikte çalışma testi ajanların pong verdiğini doğrular) |
| 2026-12-22 | Faz 8 / Task 3 | `ScreenClient.sendSas`, `AgentSettings.allowSas`/`deviceId`, `AdminClient.setAllowSas` |
| 2026-12-22 | Faz 9 / Task 3 | `PairedAgent.platform`, `osVersion`, `customName`, `displayName`, `withoutAddress`; eski kayıtlar okunur |
| 2026-12-22 | Faz 9 / Task 11 | `AgentSettings.port`, `appVersion` (0.9.0 öncesi ajanda null) |
| 2026-12-22 | Faz 9 / Task 14 | `PairedAgent.withExtra`: elle eklenen adres birincilin ardına |
| 2026-12-22 | Faz 10 / Task 2 | `app_models.dart`; `PcControl.apps`, `appIcons`, `launchApp`, `windows`, `activateWindow`, `closeWindow`; `Cap.appLaunch`, `Cap.windowControl` |
| 2026-12-22 | Faz 11 / Task 1 | `clipboard_models.dart`; `PcControl.clipboard`, `setClipboard`; `Cap.clipboardRead`, `clipboardWrite`; `AgentSettings.allowClipboard`, `AdminClient.setAllowClipboard` |
| 2026-12-22 | Faz 11 / inceleme | `sensitive` alanı olmayan pano metni reddedilir |
| 2026-12-22 | Faz 12 / Task 1 | `notification_models.dart`; `PcControl.notificationEvents`, `subscribeNotifications`, `notifications`, `dismissNotification`, `notificationIcons`; `Cap.notificationRead` |
| 2026-12-22 | Faz 13 / Task 2 | `GamepadClient`, `PadReport`, `PadRumble`, `PadButton`; `Cap.gamepadControl` |
| 2026-12-22 | Pano eşitleme | `ClipboardMark`, `PcControl.watchClipboard`, `clipboardChanges` |
| 2026-12-23 | 1.5.1 | `PcControl.sendKeys`, `Cap.inputKeys` |
| 2026-12-23 | 1.12.0 | `clipboardImage`, `setClipboardImage` |
| 2026-12-23 | 1.13.0 | `ring` |
| 2026-12-23 | 1.14.0 | `AutomationRule`, `Automations` |
| 2026-12-23 | 1.14.2 | `AutomationEntry` |
| 2026-12-23 | 1.15.0 | `PcControl.sendInput`, `input.send` yeteneği |
| 2026-12-23 | 1.15.1 | `PairedAgent.bluetoothAddress`, `connectPaired(bluetoothPort)`, `CapabilityState.needsNetwork` |
| 2026-12-23 | 1.15.2 | Değişiklik yok |
| 2026-12-23 | 2.0.0 | `FsClient.search` (`FsSearchResult`; istek süresi 35 sn, ajanın 20 sn sınırından uzun), `Cap.fsSearch` |
| 2026-12-23 | 2.2.0 | `PcControl.nowPlaying`, `controlMedia`, `mediaArt`; `NowPlaying` modeli |
| 2026-12-23 | 2.3.0 | `call_models.dart`; `PcControl.callEvents`, `subscribeCalls`, `silenceCall`; `Cap.callIncoming` |
| 2026-12-23 | 2.4 | `CameraClient` ve kamera modelleri, `Cap.cameraStream` |
| 2026-12-24 | 2.6.0 | `PairedAgent.keptAddresses`, `addressNames`, `maxLearnedAddresses` (ADR-0062) |
| 2026-12-24 | 5.6.1 | `BalanceList.parent`, `BalanceAccount.shared`, `BalanceApi.share` ve `password` |
| 2026-12-24 | 5.6.2 | `BalanceAccount.child`, `BalanceApi.childOnly` ve `child` |
| 2026-12-24 | 5.6.3 | `BalanceRule.dayMinutes`, `BalanceHoliday`, `BalanceApi.holidays` |
| 2026-12-24 | 5.6.4 | `BalanceAccount.kid/age/profile`, `BalanceList.kids` |
| 2026-12-24 | 5.6.5 | `BalanceAccount.private` |
| 2026-12-24 | 5.6.6 | `BalanceDoor`, `BalanceList.doors` |
| 2026-12-24 | 5.6.7 | `BalanceQuick`, `BalanceApi.quick` |
| 2026-12-24 | 5.6.8 | `BalanceGate`, `BalanceAppRule` |
| 2026-12-24 | 5.6.9 | `BalanceGateMode`, `BalanceAppRequest` |
| 2026-12-24 | 5.6.10 | `BalanceCategory` |
| 2026-12-24 | 5.6.11 | `BalanceHomework` |
| 2026-12-24 | 5.6.12 | `BalanceWeek`, `BalanceDay` |
| 2026-12-24 | 5.6.13 | `BalanceBreaks` |
| 2026-12-24 | 5.6.14 | `BalanceTask` |
| 2026-12-24 | 5.7.2 | `client/netguard.dart`: `netguard.*` isteklerini olduğu gibi iletir |
| 2026-12-24 | 5.10.0 | `PhoneCall.canAnswer/canDecline`, `answerCall`, `declineCall` (ADR-0091) |
| 2026-12-24 | 5.12.0 | `AgentSettings.language`, `AdminClient.setLanguage` (ADR-0093) |
| 2026-12-25 | 6.3.0 | Misafir (ADR-0097): `PairedAgent.guestUntil`, `PairedClient.guestUntil`, `Capabilities.guest`, `startPairing(guest:)` |
| 2026-12-28 | 6.5.0 | `BalanceChannel`: dijital dengenin istekleri çözülmeden iletilir; modeller `digital_balance_ui`'de (ADR-0099) |
| 2026-12-30 | 7.2.0 | `StreamFile`: inerken okunan dosya, yalnız 127.0.0.1'i dinleyen adres. `TransferClient.range` |
| 2026-12-31 | 7.2.1 | `TransferClient.preview` |
| 2026-12-31 | 7.4.0 | `LockClient`, `DeviceLock`, `ElevationStatus.lockedBy` |
| 2026-12-31 | 7.4.1 | `LockAccount.own`, `admin` |
| 2026-12-31 | 7.4.2 | `LockClient.permit`, `code`, `manager`, `ask`, `recover`; `ElevationStatus.permit` |
| 2026-12-31 | 7.4.3 | `DeviceLock.phone` |
| 2026-12-31 | 7.4.4 | `LockFunction`, `CapabilityState.locked`, `Capabilities.withLocked` |
| 2026-12-31 | 7.4.5 | `LockFunction.app`, `DeviceLock.known` |
| 2026-12-31 | 7.5.0 | `Cap.balancePhone` |
| 2026-12-31 | 7.6.0 | `ElevationKeyApi`, `ElevationStatus.key` |
