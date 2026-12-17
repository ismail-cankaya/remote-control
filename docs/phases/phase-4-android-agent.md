# Faz 4 — Android Ajanı (Panel + Dosya)

| | |
|---|---|
| **Branch** | `phase-4-android-agent` |
| **Durum** | ✅ Tamamlandı — merge edildi; elle demo 2026-12-17'de tamamlandı |
| **Projeler** | `mobile-app` (Kotlin ajan), `desktop-app`, `packages/rc_core`, `packages/rc_ui`, `protocol` |

## Amaç
Telefonun kontrol edilen taraf olması: PC'deki masaüstü uygulamasından telefona bağlanma, bilgi, sistem eylemleri ve dosyalar.

## Kabul Ölçütleri (faz sonu demo)
- [x] Kotlin foreground service; açılışta başlıyor; pil optimizasyonu muafiyeti isteniyor.
- [x] mDNS (`NsdManager`) duyurusu, TLS sunucu, eşleştirme (telefonda kod gösterilir, PC'de girilir).
- [x] Cihaz bilgisi (pil, depolama, ağ, model).
- [x] Erişilebilirlik ile: kilitle, güç menüsü, geri, ana ekran, son uygulamalar, bildirimler, hızlı ayarlar.
- [x] Ses seviyesi, sessiz/titreşim.
- [x] Dosyalar (tüm dosyalara erişim): gezinme, indir, yükle, sil, yeniden adlandır, klasör oluştur.
- [x] İzin durum ekranı (her izin için "ver" butonu).
- [x] Ekran kapalıyken bağlantı gecikmesiz kabul ediliyor; boşta 8 saatte belirgin ek pil tüketimi yok.

## Faz Başında Karara Bağlanacaklar

| Konu | Öneri | Durum |
|---|---|---|
| Ajan yapısı: saf Kotlin/JVM `agent-core` modülü + Android kabuğu; JVM test ajanıyla `rc_core` birlikte çalışma testleri; Ktor/Netty TLS sunucusu (ilk görev sivri uç denemesi); Keystore anahtarı; FGS türü `connectedDevice`; açılışta başlatma; Flutter ↔ ajan platform kanalı (`admin.*` ile aynı adlar), "Bu cihaz" ekranı `rc_ui`'ye taşınır | [ADR-0024](../adr/0024-android-agent-structure.md) | ✅ Kabul |
| Kontrol eylemleri: `no_permission` yetenek durumu, `android.globalAction`, `power.lock` Android'de, `audio.streams` / `audio.ringerMode`, Android `system.info` (`cpu.percent: null`, `model`), kumandada Kontroller bölümü, telefonda izin ekranı | [ADR-0025](../adr/0025-android-control-actions.md) | ✅ Kabul |
| Dosya kapsamı: "Tüm dosyalara erişim", kökler (dahili, SD, İndirilenler/Belgeler/DCIM), uygulamanın kendi klasörleri yasak, **Geri Dönüşüm yok → yalnız iki adımlı onaylı kalıcı silme** (alternatif: uygulamaya ait 30 günlük çöp klasörü), medya taraması | [ADR-0026](../adr/0026-android-file-access-scope.md) | ✅ Kabul — silme: yalnız iki adımlı onaylı kalıcı silme |
| Faz 3 ertelenen küçük bulgular: yüklemede boşta kalma süresi (PC → telefon yüklemelerinde de geçerli), kaldırılan indirmenin sahipsiz yarım dosyası | Task 13 | Plana alındı |

# Faz 4 Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Telefon kontrol edilen taraf olur.
- Açılışta başlayan Kotlin ajanı (foreground service) mDNS ile duyurulur.
- PC'deki masaüstü uygulaması telefonla kod + SAS ile eşleşir.
- PC'den telefonun bilgisi görülür, erişilebilirlik eylemleri ve ses yönetilir.
- Telefonun dosyalarında gezinilir; aktarım Faz 3 protokolüyle yapılır.
- Telefonda izin durum ekranı vardır.

**Architecture:** İki Gradle modülü, ortak bir "Bu cihaz" ekranı ve genişleyen kumanda paneli.

- **`mobile-app/android/agent-core`** — saf Kotlin/JVM modülü. İçinde:
  - kanonik JSON kodlayıcı, `hello`, eşleştirme (QR sırrı + SAS), eşleşmiş cihaz deposu, yönlendirici;
  - `device.*`, `system.info`, `audio.*`, `android.globalAction`, `power.lock` dağıtımı — Android'e özgü işler arayüzlerin arkasında;
  - `fs.*` ve `/files` aktarımı;
  - Ktor (Netty) TLS sunucusu: `/ws` ve `/files` 47800'de.
- **JVM test ajanı (`rc-testagent-jvm`)** — aynı modülden çıkar. `rc_core` birlikte çalışma testleri hem Go hem JVM ajanına karşı koşar.
- **`app` modülü** — Android kabuğu:
  - `AgentService` (`connectedDevice` FGS, kilitler, bildirim), açılış alıcısı, Keystore kimliği, `NsdManager`;
  - platform uygulamaları: pil/depolama/ağ, `AudioManager`, `RcAccessibilityService`, `StorageManager`, medya tarama;
  - Flutter'a `io.rcontrol.mobile/agent` kanalı.
- **"Bu cihaz" ekranı** `rc_ui`'ye taşınır. Masaüstü onu WS yönetim kanalıyla, telefon platform kanalıyla kullanır.
- **Kumanda paneli** Android ajanı için Kontroller bölümü kazanır.

**Tech Stack:**
- Kotlin 2.4.20, JVM 17.
- Ktor server (Netty motoru, `websockets`, `partial-content`); sürüm Task 3'te en son kararlı sürüme sabitlenir ve deftere yazılır.
- `kotlinx-serialization-json`, JUnit 5.
- Android API 29–35: `NsdManager`, `AccessibilityService`, `AudioManager`, `BatteryManager`, `StorageManager`, `MediaScannerConnection`, `KeyStore("AndroidKeyStore")`, `PowerManager`/`WifiManager` kilitleri.
- Dart/Flutter: mevcut paketler, yeni bağımlılık yok.

**Spec:**
- Bu dosyanın Amaç ve Kabul Ölçütleri bölümleri.
- ADR: [0007](../adr/0007-kotlin-android-agent-in-single-apk.md), [0011](../adr/0011-mdns-discovery-with-manual-fallback.md), [0012](../adr/0012-pairing-and-certificate-pinning.md), [0014](../adr/0014-android-idle-reachability.md), [0017](../adr/0017-sas-pairing-for-manual-code-entry.md), [0022](../adr/0022-file-transfer-protocol.md), [0024](../adr/0024-android-agent-structure.md), [0025](../adr/0025-android-control-actions.md), [0026](../adr/0026-android-file-access-scope.md).
- Sözleşme: [`protocol/README.md`](../../protocol/README.md).

## Global Constraints

- **Branch:** `phase-4-android-agent`.
- **Commit:** Conventional Commits; kapsam = proje (`feat(mobile-app): …`, `feat(rc_core): …`).
  - ⚠️ Hiçbir commit mesajında yapay zekâ / asistan imzası, `Co-Authored-By` veya "Generated with" yok.
  - ⚠️ Push ve merge yalnız kullanıcı onayıyla.
- **Her görevin commit'iyle güncellenenler:**
  - bu dosyadaki kutucuklar;
  - dokunulan projenin `docs/code-overview.md`'si (değişiklik günlüğü satırıyla);
  - protokol değiştiyse `protocol/README.md` ve vektörler.
- **Android:**
  - paket `io.rcontrol.mobile`, minSdk 29, targetSdk Flutter varsayılanı; root yok;
  - FGS türü `connectedDevice`;
  - mDNS `_rcontrol._tcp`, TXT alanları Windows ajanıyla aynı;
  - port 47800 — `/ws` ve `/files` aynı TLS dinleyicisinde.
- **Protokol:** sürüm `1` kalır.
  - Yeni yetenek durumu: `no_permission`.
  - Yeni metotlar: `android.globalAction`, `audio.streams`, `audio.setStream`, `audio.ringerMode`, `audio.setRingerMode`.
  - `system.info`: `cpu.percent` `null` olabilir; yeni alan `model`.
  - `fs.roots`: yeni tür `pictures`.
  - `fs.delete {permanent:false}` Android'de isteğin tamamı için `unavailable` + `data.reason: "no_recycle"`.
- **Android yetenek adları:** `power.lock`, `android.globalAction`, `system.info`, `audio.volume`, `audio.media`, `audio.streams`, `audio.ringer`, `fs.read`, `fs.write`, `fs.recycle` (her zaman `unsupported`). Diğer `power.*` ve `process.*` → `unsupported`.
- **Android dosya kuralları:**
  - `separator` `/`.
  - Yol mutlak olmalı; `..`, boş bileşen, NUL → `invalid_params`.
  - Yasak yollar (bağlar çözüldükten sonra) → `permission_denied`:
    - `/data/data/io.rcontrol.mobile`
    - `/data/user/0/io.rcontrol.mobile`
    - `<harici>/Android/data/io.rcontrol.mobile`
    - `<harici>/Android/obb/io.rcontrol.mobile`
  - Gizli = adı `.` ile başlayan girdi.
  - `fs.list` en fazla 10 000 girdi ve 1 MiB yanıt (Faz 3 `fitListing` kuralı).
- **Testler:**
  - ⚠️ Yalnız geçici klasörlerde dosya oluşturur ve siler.
  - JVM testleri gerçek telefona, Kotlin testleri kullanıcının dosyalarına dokunmaz.
  - Erişilebilirlik eylemleri ve ses testlerde sahte arayüzlerle.
- **Metinler:**
  - Arayüz metinleri Türkçe, yalnız `rc_ui` ARB (`rc_tr.arb`) üzerinden.
  - Android bildirim ve erişilebilirlik açıklama metinleri `res/values/strings.xml`'de, Türkçe.
- **Komutlar:**
  - JVM: `cd mobile-app/android && ./gradlew :agent-core:test`.
  - APK: `cd mobile-app && flutter build apk --debug`.
  - Dart tarafı Faz 3'teki gibi.

## Review Focus

1. **Yol takma adları ve bağlar** (→ Task 6)
   - `/sdcard`, `/storage/self/primary` ve `/storage/emulated/0` aynı yere çıkar.
   - Bunlardan biriyle veya bir sembolik bağla uygulamanın kendi klasörüne ulaşma → `permission_denied`.
   - Denetim gerçek yol çözümlemesinden sonra yapılır.
2. **İzin çalışırken geri alınır** (→ Task 5, Task 10) — kullanıcı bağlıyken erişilebilirliği veya tüm dosyalara erişimi kapatır:
   - yetenek `no_permission` olur ve `device.capabilitiesChanged` gönderilir;
   - çağrılar `permission_denied` döner;
   - ajan çökmez.
3. **Wake lock sızıntısı** (→ Task 9)
   - Aktarım veya bağlantı bitince, iptal edilince ya da bağlantı koparken CPU wake lock bırakılır (sayaç sıfıra iner).
   - Boşta kilit yok.
4. **Servis yaşam döngüsü** (→ Task 9)
   - Süreç öldürülünce, telefon açılınca ve uygulama güncellenince ajan geri gelir.
   - "Durdur" portu gerçekten kapatır.
   - Yeniden başlatmada "port meşgul" hatası yok.
5. **Kotlin ↔ Go protokol eşliği** (→ Task 2, Task 8)
   - Kanonik kodlayıcı çıktısı, hata kodları, SAS ve aktarım başlıkları Go ile aynı.
   - Aynı `rc_core` birlikte çalışma testleri iki ajana karşı da geçer.

---

### Task 1: Protokol — Android eklemeleri (ADR-0025, ADR-0026)

**Files:**
- Modify `protocol/README.md`:
  - §5 tablosuna `android.*`;
  - §5.2: `no_permission`, `permissions`, Android yetenek adları;
  - §5.4: `power.lock` Android'de;
  - §5.5: `cpu.percent` `null` olabilir, `model`, `battery.temperatureC` / `battery.health`;
  - §5.7: `audio.streams`, `audio.setStream`, `audio.ringerMode`, `audio.setRingerMode`;
  - yeni §5.9: `android.globalAction`;
  - §5.8: `pictures`, `no_recycle`.
- Create `protocol/vectors/valid/{capabilities_android_result,global_action_request,audio_streams_result,ringer_mode_result,system_info_android_result,fs_delete_no_recycle_error}.json`.
- Modify Go: `internal/protocol`, `internal/server` (`system.info` → `model: null`).
- Modify Dart `pc_models.dart`: `CapabilityState.noPermission`, yeni `Cap.*` adları.

**Interfaces — Produces:**
- `device.capabilities` → `{capabilities, session: {active, user}, permissions?: {accessibility, allFiles, notificationPolicy, batteryOptimization, notifications: "granted"|"denied"}}`. Android'de `session: {active: true, user: null}`.
- `android.globalAction {action: "back"|"home"|"recents"|"notifications"|"quickSettings"|"powerDialog"|"lockScreen"}` → `{}`. İzin yoksa → `permission_denied` (`data.reason: "accessibility"`).
- `audio.streams {}` → `{streams: [{stream: "media"|"ring"|"notification"|"alarm"|"call", volume: 0..100}]}`; `audio.setStream {stream, volume}` → aynı nesne.
- `audio.ringerMode {}` ve `audio.setRingerMode {mode: "normal"|"vibrate"|"silent"}` → `{mode}`. İzinsiz `silent` → `permission_denied` (`data.reason: "notification_policy"`).
- Dart: `CapabilityState.noPermission` (`'no_permission'`); `Cap.androidGlobalAction`, `Cap.audioStreams`, `Cap.audioRinger`.

- [x] **Adım 1:** README bölümlerini yaz.
- [x] **Adım 2: Başarısız testler** → FAIL:
  - Dart `test/protocol` vektör testi yeni dosyaları okur;
  - `CapabilityState.parse('no_permission') == noPermission`;
  - Go `TestSystemInfoHasModelNull`.
- [x] **Adım 3:** Uygula.
- [x] **Adım 4:** `go test ./internal/protocol ./internal/server` ve `dart test test/protocol test/client` → PASS.
- [x] **Adım 5: Commit** — `docs(protocol): Faz 4 Android yetenekleri, eylemler ve ses metotları`; `feat(rc_core)` ve `feat(windows-agent)` ayrı commit'ler.

### Task 2: `agent-core` — modül iskeleti ve kanonik protokol kodlayıcı

**Files:**
- Modify `mobile-app/android/settings.gradle.kts`: `include(":agent-core")`, `org.jetbrains.kotlin.jvm` 2.4.20, `kotlin("plugin.serialization")`.
- Create `mobile-app/android/agent-core/build.gradle.kts`.
- Create `src/main/kotlin/io/rcontrol/agent/protocol/{Message.kt,Codec.kt,Limits.kt,ErrorCodes.kt}`.
- Create `src/test/kotlin/io/rcontrol/agent/protocol/VectorsTest.kt`.

**Interfaces — Produces:**
- `sealed interface Message` — dört alt tür:
  - `Request(id: Long, method: String, params: JsonObject?)`
  - `Response(id: Long, result: JsonElement)`
  - `ErrorResponse(id: Long?, error: RpcError)`
  - `Event(event: String, data: JsonElement?)`
- `object Codec { fun decode(raw: String): Message; fun encode(m: Message): String }`:
  - çıktı Go `protocol.Encode` ile bayt bayt aynı kanonik biçim (§2 "Kodlayıcı");
  - `decode` önce `checkDepth` (64) ve `MAX_MESSAGE_BYTES = 1 shl 20` denetler;
  - hatalar `ProtocolException(code: String)`.
- `data class RpcError(val code: String, val message: String, val data: JsonElement? = null)`.
- `object ErrorCodes` — §3'teki tüm kodlar, `NOT_FOUND` ve `CONFLICT` dahil.

- [x] **Adım 1: Başarısız test** `VectorsTest`:
  - `protocol/vectors/valid/*.json`: her biri decode → encode → beklenen kanonik çıktı (vektör README'sindeki kural);
  - `invalid/*` → beklenen kodla `ProtocolException`;
  - `sas/*` Task 4'te;
  - vektör kökü `System.getProperty("rc.vectors")` — Gradle'da `test { systemProperty("rc.vectors", rootDir.resolve("../../protocol/vectors")) }`.
- [x] **Adım 2:** `./gradlew :agent-core:test` → FAIL (sınıflar yok).
- [x] **Adım 3:** Uygula.
- [x] **Adım 4:** Testler PASS; `flutter build apk --debug` hâlâ başarılı (modül eklemesi Flutter derlemesini bozmaz).
- [x] **Adım 5: Commit** — `feat(mobile-app): agent-core modülü ve protokol kodlayıcı`

### Task 3: `agent-core` — TLS sunucusu (Ktor/Netty), `hello` ve bağlantı kuralları (sivri uç dahil)

**Files:**
- Create `agent-core/src/main/kotlin/io/rcontrol/agent/server/{AgentServer.kt,Connection.kt,Hello.kt}`.
- Create `.../identity/{Identity.kt,KeyMaterial.kt,FileKeyMaterial.kt}`.
- Tests: `server/AgentServerTest.kt`, `identity/FileKeyMaterialTest.kt`.

**Interfaces — Produces:**
- `interface KeyMaterial { val keyManagers: Array<KeyManager>; val fingerprint: ByteArray }` — `fingerprint`: DER'in SHA-256'sı, 32 bayt.
- `FileKeyMaterial.loadOrCreate(dir: Path, deviceName: String)` — JVM/test için: EC P-256, kendinden imzalı, PKCS12 dosyası.
- `data class Identity(val deviceId: String, val deviceName: String, val platform: String = "android", val appVersion: String)`.
- `class AgentServer(cfg: ServerConfig, key: KeyMaterial, router: Router, files: FilesHandler?)`:
  - `suspend fun start(): Int` — dinlenen port; 0 verilirse rastgele;
  - `suspend fun stop()`;
  - `ServerConfig(host, port = 47800, helloTimeout = 10.seconds)`.
- `fun interface Router { suspend fun handle(conn: ConnectionContext, req: Message.Request): JsonElement }` — hata durumunda `RpcException` fırlatır.
- `ConnectionContext(paired: Boolean, clientId: String?, send: suspend (Message) -> Unit)`.

- [x] **Adım 1: Sivri uç (ilk adım):**
  - Ktor sürümünü sabitle.
  - En küçük `AgentServer` ile `flutter build apk --debug` çalıştır; APK boyut farkı (Task 2 APK'sına göre) **< 8 MB** olmalı.
  - Fark 8 MB'ı aşarsa veya Netty Android'de derlenmezse: dur, ADR-0024'teki yedek için kullanıcıya sor (durma koşulu).
- [x] **Adım 2: Başarısız testler** (JVM, `127.0.0.1`, rastgele port, parmak izi sabitlemeli Ktor istemcisi):
  - `first message must be hello` (→ `invalid_message` + kapanış);
  - `hello timeout closes after 10s` (sanal saat veya kısaltılmış `helloTimeout`);
  - `unsupported version`;
  - `oversized message closes` (1 MiB + 1);
  - `unpaired call is unauthorized`;
  - `hello returns identity and paired=false`;
  - `FileKeyMaterial reloads same fingerprint`.
- [x] **Adım 3:** FAIL.
- [x] **Adım 4:** Uygula.
- [x] **Adım 5:** PASS.
- [x] **Adım 6: Commit** — `feat(mobile-app): agent-core TLS WebSocket sunucusu ve hello`

### Task 4: `agent-core` — eşleştirme (QR sırrı + SAS) ve eşleşmiş cihaz deposu

**Files:**
- Create `.../pairing/{PairingSession.kt,Sas.kt,PairedStore.kt,AdminApi.kt}`.
- Tests: `pairing/{SasVectorsTest.kt,PairingSessionTest.kt,PairedStoreTest.kt}`.

**Interfaces — Produces:**
- `object Sas { fun commitment(na: ByteArray): ByteArray; fun code(na: ByteArray, nc: ByteArray, fingerprint: ByteArray, clientId: String): String }` (§6).
- `class PairingSession(clock: Clock, store: PairedStore)`:
  - `start(): PairingOffer(code, qrSecret, qrUri, expiresAt)`;
  - `cancel()`, `claim(...)`, `begin(...)`, `reveal(nc)`, `suspend fun confirm(timeout = 120.seconds)`, `decide(approve)`;
  - olaylar `Flow<AdminEvent>`: `sasPending`, `completed`, `failed(reason)`;
  - sınırlar Go ile aynı: 5 dk, 5 deneme, aynı anda tek SAS akışı (ikincisi → `unavailable`).
- `interface PairedStore { fun findByToken(token: String): PairedClient?; fun add(c: PairedClient, token: String); fun list(): List<PairedClient>; fun revoke(clientId: String); fun touch(clientId: String) }`:
  - `JsonFilePairedStore(path)` token'ın yalnız SHA-256 özetini saklar;
  - `revoke` dinleyicileri açık bağlantıları kapatır.
- `class AdminApi(session, store)`:
  - `suspend fun call(method: String, params: JsonObject): JsonElement` — `admin.pairing.start|cancel|decide`, `admin.devices.list|revoke`;
  - `val events: Flow<Message.Event>`;
  - hem JVM test ajanının yerel WS'si hem Android platform kanalı bunu kullanır.

- [x] **Adım 1: Başarısız testler:**
  - `SasVectorsTest`: `protocol/vectors/sas/*` dosyalarının üçü de;
  - `wrong code decrements remainingAttempts`;
  - `five failures end session`;
  - `expired session unauthorized`;
  - `qr path rejects code and code path rejects secret`;
  - `second SAS flow unavailable`;
  - `confirm waits for decide then returns token`;
  - `confirm times out after 120s → unavailable`;
  - `rejected → unauthorized and session ends`;
  - `store keeps only hash`;
  - `revoke closes open connection`.
- [x] **Adım 2:** FAIL.
- [x] **Adım 3:** Uygula; `pairing.*` yönlendiriciye bağlanır, başarıda bağlantı eşleşmiş sayılır.
- [x] **Adım 4:** PASS.
- [x] **Adım 5: Commit** — `feat(mobile-app): agent-core eşleştirme ve eşleşmiş cihazlar`

### Task 5: `agent-core` — cihaz metotları, yetenekler ve platform arayüzleri

**Files:**
- Create `.../device/{Platform.kt,DeviceRouter.kt,Capabilities.kt}`.
- Test: `device/DeviceRouterTest.kt` (sahte `Platform` ile).

**Interfaces — Produces:**
- `interface Platform` üyeleri:
  - `val identity: Identity`
  - `fun permissions(): Permissions`
  - `val permissionChanges: Flow<Unit>`
  - `fun systemInfo(): JsonObject`
  - `fun globalAction(a: GlobalAction)`
  - `fun audioStreams(): List<StreamVolume>`
  - `fun setStream(s: Stream, v: Int)`
  - `fun ringerMode(): RingerMode`
  - `fun setRingerMode(m: RingerMode)`
  - `fun mediaKey(k: MediaKey)`
- `Permissions(accessibility, allFiles, notificationPolicy, batteryOptimization, notifications: Boolean)`.
- Enum'lar protokol dizgileriyle eşlenir (ör. `GlobalAction.QUICK_SETTINGS ↔ "quickSettings"`).
- `fun capabilities(p: Permissions): Map<String, String>` — ADR-0025 tablosu:
  - `power.lock` ve `android.globalAction` erişilebilirlik iznine bağlı;
  - `fs.*` tüm dosyalara erişim iznine bağlı;
  - `audio.ringer` her zaman `available` (yalnız `silent` izin ister);
  - `fs.recycle` `unsupported`.
- `DeviceRouter`:
  - metotlar: `device.info`, `device.capabilities`, `system.info`, `power.lock`, `android.globalAction`, `audio.get|set|mute|mediaKey|streams|setStream|ringerMode|setRingerMode`;
  - diğer `power.*` ve `process.*` → `unavailable`;
  - `audio.get/set/mute` medya akışına uygulanır; `mute` medyayı 0'a indirir, önceki değer hatırlanır.

- [x] **Adım 1: Başarısız testler:**
  - `capabilities follow permissions` (her izin kombinasyonu için beklenen tablo);
  - `globalAction without accessibility → permission_denied reason accessibility`;
  - `silent without notification policy → permission_denied`;
  - `unknown action → invalid_params`;
  - `volume out of 0..100 → invalid_params`;
  - `permission change emits capabilitiesChanged to paired connections only`;
  - `power.shutdown → unavailable`;
  - `system.info passes platform object through`.
- [x] **Adım 2:** FAIL.
- [x] **Adım 3:** Uygula.
- [x] **Adım 4:** PASS.
- [x] **Adım 5: Commit** — `feat(mobile-app): agent-core cihaz metotları ve yetenekler`

### Task 6: `agent-core` — dosya işlemleri (`fs.*`)

**Files:**
- Create `.../fs/{FsOps.kt,FsRouter.kt,Roots.kt}`.
- Test: `fs/FsOpsTest.kt` (`@TempDir`).

**Interfaces — Produces:**
- `class FsOps(forbidden: List<Path>, roots: () -> List<Root>, maxEntries: Int = 10_000, onChanged: (List<Path>) -> Unit = {})`:
  - `resolve(p: String): Path`:
    - mutlak olmalı; `..`, boş bileşen, NUL → `InvalidPath`;
    - bağlar `toRealPath()` ile çözülür; oluşturma işlemlerinde üst klasör çözülür;
    - yasak köke eşit veya altında → `Forbidden`;
  - `list(p, showHidden): Listing`, `stat(p)`, `mkdir(p)`, `rename(p, newName): String`;
  - `deletePermanent(p)` — bağların içine inmez (`NOFOLLOW_LINKS`);
  - `roots(): Roots`.
- `fun fitListing(l: Listing, maxBytes: Int = MAX_MESSAGE_BYTES): Listing` — Faz 3 Go kuralı, 4 KB zarf payı.
- `FsRouter`:
  - `fs.*` metotları;
  - `fs.delete permanent:false` → `RpcException(UNAVAILABLE, data {reason:"no_recycle"})`;
  - `allFiles` izni yoksa her `fs.*` → `permission_denied`;
  - `onChanged` medya taraması içindir (Task 10'da bağlanır).

- [x] **Adım 1: Başarısız testler:**
  - `rejects relative, dotdot, empty component, NUL`;
  - `forbidden root and child`;
  - `forbidden through symlink` (geçici klasörde yasak köke bağ);
  - `alias path resolving into forbidden` (iki bağ zinciri);
  - `list hides dotfiles unless showHidden`;
  - `list types file dir link with linkTarget`;
  - `truncates at maxEntries`;
  - `fitListing under 1 MiB with long names`;
  - `mkdir existing → conflict`;
  - `rename with slash → invalid_params`;
  - `rename existing → conflict`;
  - `deletePermanent does not follow dir symlink`;
  - `recursive delete`;
  - `delete permanent:false → unavailable no_recycle`;
  - `onChanged called after mkdir/rename/delete`.
- [x] **Adım 2:** FAIL.
- [x] **Adım 3:** Uygula.
- [x] **Adım 4:** PASS.
- [x] **Adım 5: Commit** — `feat(mobile-app): agent-core dosya işlemleri`

### Task 7: `agent-core` — `/files` aktarımı

**Files:**
- Create `.../transfer/{FilesHandler.kt,Download.kt,Upload.kt,UploadIndex.kt}`.
- Test: `transfer/FilesHandlerTest.kt` (gerçek `AgentServer`, geçici kök).

**Interfaces:**
- **Consumes:** `FsOps.resolve`, `PairedStore.findByToken`.
- **Produces:**
  - `class FilesHandler(fs: FsOps, store: PairedStore, index: UploadIndex, activity: ActivityTracker, maxPerClient: Int = 4)`;
  - `interface ActivityTracker { fun begin(): AutoCloseable }` — Task 9 wake lock'u buna bağlar.
- **§9 ile birebir davranış:**
  - `GET /files/download`: `Range`, `If-Range`, güçlü `ETag` (boyut + mtime), UTF-8 `Content-Disposition`.
  - `HEAD /files/upload?path&overwrite` → `Upload-Offset` veya 409.
  - `PUT /files/upload?path&size&overwrite`: `Content-Range`; yanıt 201 veya 204.
  - `.rcpart` + kalıcı dizin; 24 saatlik temizlik.
  - 5. eşzamanlı aktarım → 429 (`unavailable`).
  - Son baytta boyut uyuşmazsa hedef oluşmaz.
  - Tamamlanınca `fs.onChanged` çağrılır.

- [x] **Adım 1: Başarısız testler** (Go `internal/transfer` testlerinin karşılıkları):
  - `download full and range`;
  - `if-range mismatch returns full 200`;
  - `416 out of range`;
  - `401 without/revoked token`;
  - `head returns real partial size`;
  - `put resumes from offset`;
  - `put stale offset → 409`;
  - `head overwrite=0 existing → 409`;
  - `second concurrent upload same target → 409`;
  - `fifth transfer → 429`;
  - `size mismatch leaves no target`;
  - `cleanup removes indexed parts older than 24h`;
  - `activity begin/close pairs balance` (iptal dahil her yolda).
- [x] **Adım 2:** FAIL.
- [x] **Adım 3:** Uygula.
- [x] **Adım 4:** PASS.
- [x] **Adım 5: Commit** — `feat(mobile-app): agent-core devam ettirilebilir dosya aktarımı`

### Task 8: JVM test ajanı ve iki ajanlı birlikte çalışma testleri

**Files:**
- Create `agent-core/src/main/kotlin/io/rcontrol/agent/testagent/Main.kt` — `application` eklentisi; `installDist` → `agent-core/build/install/rc-testagent-jvm/bin/rc-testagent-jvm(.bat)`.
- Create `.../testagent/{FakePlatform.kt,LocalAdminServer.kt}`.
- Modify `packages/rc_core/test/interop/interop_test.dart`.

**Interfaces — Produces:**
- CLI, Go `rc-testagent` ile aynı:
  - bayraklar: `--data`, `--host`, `--port`, `--admin-port`, `--auto-approve`, `--fs-root`;
  - stdout'a aynı hazır satır: `port, adminPort, fingerprint, deviceId, deviceName, code, qrSecret, adminToken`;
  - stdin kapanınca durur.
- `LocalAdminServer`: `AdminApi`'yi `ws://127.0.0.1:<adminPort>/admin` üzerinden Bearer ile sunar (yalnız test ajanında).
- Dart:
  - `startAgent(dataDir, {fsRoot, kind: AgentKind.go|jvm})`;
  - `RC_INTEROP_AGENTS` (varsayılan `go,jvm`) ile tüm grup her ajan için tekrarlanır.

- [x] **Adım 1: Başarısız test:** interop grubunu `for (final kind in agents) group('$kind', …)` biçimine çevir → JVM ajanı yokken FAIL.
- [x] **Adım 2:** `Main.kt` + `installDist`. Ardından `dart test --tags interop --run-skipped` **iki ajan için de** PASS olmalı:
  - kapsam: QR, SAS, `fs.*`, 8 MiB kesilip sürdürülen indirme/yükleme, çakışma, SHA eşitliği;
  - uyuşmazlıkta Kotlin düzeltilir (Go referanstır); her düzeltme kendi kırmızı testiyle `agent-core`'a girer.
- [x] **Adım 3: Commit** — `test(rc_core): birlikte çalışma testleri JVM ajanına karşı da` ve `feat(mobile-app): JVM test ajanı`

### Task 9: Android kabuğu — servis, açılış, kimlik, keşif, kilitler

**Files:**
- Create `mobile-app/android/app/src/main/kotlin/io/rcontrol/mobile/agent/{AgentService.kt,BootReceiver.kt,KeystoreKeyMaterial.kt,NsdAnnouncer.kt,WakeGuard.kt,AgentPrefs.kt}`.
- Modify `AndroidManifest.xml`:
  - izinler: `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_CONNECTED_DEVICE`, `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, `WAKE_LOCK`, `ACCESS_WIFI_STATE`, `ACCESS_NETWORK_STATE`, `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`;
  - servis: `foregroundServiceType="connectedDevice"`;
  - alıcı: `BOOT_COMPLETED` + `MY_PACKAGE_REPLACED`.
- Modify `app/build.gradle.kts`: `implementation(project(":agent-core"))`.
- Modify `res/values/strings.xml`.
- Tests:
  - `agent-core` `WakeGuardTest` — sayaç mantığı `agent-core`'da, `RefCountedActivity`;
  - `app/src/test` yalnız saf mantık.

**Interfaces — Produces:**
- `AgentService.start(ctx)`, `AgentService.stop(ctx)`.
- `AgentPrefs.enabled` — kullanıcı ajanı bir kez açtıysa açılışta başlar.
- `class RefCountedActivity(onFirst: () -> Unit, onLast: () -> Unit) : ActivityTracker` (`agent-core`):
  - Android'de `PARTIAL_WAKE_LOCK` alır ve bırakır;
  - kilit yalnız bağlı bir eşleşmiş bağlantı veya süren bir aktarım varken tutulur.
- Wi-Fi `WIFI_MODE_FULL_LOW_LATENCY` + multicast kilidi servis boyunca (ADR-0014).
- Bildirim: "Uzaktan kontrol açık · N bağlı cihaz" + "Durdur" eylemi.
- `KeystoreKeyMaterial`:
  - `AndroidKeyStore` EC P-256, `KeyManagerFactory`;
  - Netty ile Keystore anahtarı uyumsuz çıkarsa yedek: `FileKeyMaterial` + Keystore AES ile sarılı anahtar;
  - hangisi seçildiyse deftere kural olarak yazılır.

- [x] **Adım 1: Başarısız testler** (`RefCountedActivity`) → FAIL:
  - `first begin acquires, last close releases`;
  - `double close is idempotent`;
  - `connection drop closes its activities`;
  - `no activity → no lock`.
- [x] **Adım 2:** Uygula → PASS.
- [x] **Adım 3:** Servis, alıcı, Keystore ve NSD; `flutter build apk --debug` → başarılı. Cihazda doğrulama Task 14 demosunda (telefon bu oturumda bağlı değil).
- [x] **Adım 4: Commit** — `feat(mobile-app): ajan servisi, açılışta başlatma ve mDNS duyurusu`

### Task 10: Android platform uygulamaları — bilgi, ses, erişilebilirlik, depolama

**Files:**
- Create `app/.../agent/{AndroidPlatform.kt,SystemProbe.kt,AudioControl.kt,RcAccessibilityService.kt,StorageRoots.kt,PermissionWatcher.kt,MediaScanNotifier.kt}`.
- Create `res/xml/accessibility_service_config.xml`.
- Modify manifest: erişilebilirlik hizmeti, `MANAGE_EXTERNAL_STORAGE`, `READ/WRITE_EXTERNAL_STORAGE maxSdkVersion=29`, `requestLegacyExternalStorage`, `ACCESS_NOTIFICATION_POLICY`.
- Saf eşlemeler: `agent-core/.../device/AndroidMapping.kt` + test `AndroidMappingTest.kt`.

**Interfaces:**
- **Consumes:** `Platform` (Task 5), `FsOps(onChanged)` (Task 6).
- **Produces:**
  - `AndroidMapping.toPercent(v, max)` ve `fromPercent(p, max)`. Yuvarlama: yüzde 0 yalnız 0'dan, 100 yalnız max'tan gelir.
  - `AndroidMapping.ringerFrom(int)`, `batteryHealth(int)`.
  - `PermissionWatcher`: erişilebilirlik, tüm dosyalar, DND, pil ve bildirim izinlerindeki değişimleri `permissionChanges`'e yansıtır. Kaynaklar: `onResume` ve `Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES` üzerinde `ContentObserver`.
  - `RcAccessibilityService`: yalnız `performGlobalAction`; olay dinlemez, `canRetrieveWindowContent=false`.

- [x] **Adım 1: Başarısız testler** (`AndroidMappingTest`) → FAIL → uygula → PASS:
  - `toPercent rounds 1 of 15 to 7`;
  - `fromPercent(1, 15) == 1`;
  - `fromPercent(0) == 0`;
  - `fromPercent(100, 15) == 15`;
  - `ringer mapping all three`;
  - `unknown battery health → null`.
- [x] **Adım 2:** Platform sınıfları; `flutter build apk --debug` başarılı.
- [x] **Adım 3: Commit** — `feat(mobile-app): Android sistem bilgisi, ses, erişilebilirlik ve depolama`

### Task 11: `rc_ui` — "Bu cihaz" ekranının taşınması; telefonda ajan kanalı ve izin ekranı

**Files:**
- Move `desktop-app/lib/this_device/*` → `packages/rc_ui/lib/src/screens/this_device/`:
  - `AdminGateway` arayüzü `rc_ui`'ye taşınır;
  - `RcAdminGateway` ve `readAdminToken` desktop'ta kalır;
  - `adminGatewayProvider` uygulamalarca override edilir.
- Create `mobile-app/lib/agent_channel_gateway.dart`, `mobile-app/lib/permissions_screen.dart`.
- Create Kotlin `app/.../AgentChannel.kt`: MethodChannel `io.rcontrol.mobile/agent` + EventChannel `io.rcontrol.mobile/agent/events`.
- Tests: taşınan testler `rc_ui/test/this_device_screen_test.dart`; `mobile-app/test/{agent_channel_gateway_test.dart,permissions_screen_test.dart}`.

**Interfaces — Produces:**
- Kanal metotları:
  - `admin.*` — ad ve JSON biçimi §5.3 ile aynı; `AdminApi.call`'a iletilir;
  - `agent.status` → `{running, port, connections}`;
  - `agent.setEnabled {enabled}`;
  - `agent.permissions` → `{accessibility, allFiles, notificationPolicy, batteryOptimization, notifications: "granted"|"denied"}`;
  - `agent.openPermission {name}` — ilgili Ayarlar ekranını açar veya izni ister.
- Olay akışı: `admin.*` olayları + `agent.statusChanged`, `agent.permissionsChanged`.
- `ChannelAdminGateway implements AdminGateway`.
- Mobil kabuk iki bölüm: "Cihazlar" ve "Bu cihaz". "Bu cihaz": ajan aç/kapa, eşleştirme teklifi, eşleşmiş kumandalar, "İzinler" girişi.
- `PermissionsScreen`: beş satır, her biri durum + "Ver".

- [x] **Adım 1: Başarısız testler** → FAIL:
  - `rc_ui`: taşınan ekran testleri yeni yerden, sahte gateway ile → mevcut davranış;
  - `agent_channel_gateway_test`: `startPairing parses offer from channel`, `events stream maps sasPending`, `revoke calls admin.devices.revoke`;
  - `permissions_screen_test`: `shows granted and denied rows`, `Ver opens permission by name`, `refreshes on permissionsChanged`.
- [x] **Adım 2:** Uygula (Dart + Kotlin kanal).
- [x] **Adım 3:** `rc_ui`, `desktop-app`, `mobile-app` için `flutter test` + `analyze` → PASS. Masaüstü davranışı değişmez; `flutter build apk --debug` başarılı.
- [x] **Adım 4: Commit** — `refactor(rc_ui): Bu cihaz ekranı ortak pakete` ve `feat(mobile-app): ajan kanalı, Bu cihaz ve izin ekranı`

### Task 12: `rc_core` — Android kontrol istemcisi ve model güncellemeleri

**Files:**
- Modify `pc_control.dart` (yeni metotlar).
- Modify `pc_models.dart`: `SystemInfo.cpuPercent` → `double?`, `model`; `BatteryInfo.temperatureC`, `BatteryInfo.health`; `Permissions`.
- Modify `fs_models.dart`: `FsRootKind.pictures`.
- Tests: `test/client/{pc_control_test.dart,pc_models_test.dart}`.

**Interfaces — Produces:**
- `PcControl` yeni metotları:
  - `globalAction(GlobalAction a)`
  - `audioStreams() → List<StreamVolume>`
  - `setStream(AudioStream s, int volume) → List<StreamVolume>`
  - `ringerMode() → RingerMode`
  - `setRingerMode(RingerMode m) → RingerMode`
- `Capabilities.permissions → AgentPermissions?`.
- `RcRemoteException`'da `data.reason` okunabilir: `notification_policy`, `accessibility`, `no_recycle`.

- [x] **Adım 1: Başarısız testler** → FAIL → uygula → PASS:
  - vektörlerden ayrıştırma: `system_info_android_result`, `audio_streams_result`, `ringer_mode_result`, `capabilities_android_result`;
  - `cpu percent null parses`;
  - `globalAction sends protocol string`;
  - `unknown stream → unsupported skipped`.
- [x] **Adım 2: Commit** — `feat(rc_core): Android kontrol metotları ve model alanları`

### Task 13: `rc_ui` — Android ajanı için kumanda paneli; Faz 3 ertelenenleri

**Files:**
- Modify:
  - `general_tab.dart`;
  - `system_cards.dart`: CPU `null` → "—", pil sıcaklığı/sağlığı, model;
  - `audio_section.dart`.
- Create `panel/android_controls_section.dart`.
- Modify:
  - `file_actions.dart`: `fs.recycle` yoksa ilk onay doğrudan "Kalıcı olarak silinecek";
  - `files_tab.dart`: `pictures` simgesi;
  - `agent_session.dart`: yeni metotlar;
  - `rc_tr.arb`.
- Faz 3'ten ertelenen iki düzeltme:
  - `rc_core` `transfer_client.dart`: yüklemede boşta kalma süresi;
  - `rc_ui` `transfers.dart`: listeden kaldırılan süren indirmenin yarım dosyası, tutamaç kapanınca silinir.
- Tests: `panel_android_test.dart`, `panel_files_test.dart`, `transfers_test.dart`, `rc_core` `transfer_client_test.dart`.

**Interfaces:**
- **Consumes:** Task 12.
- **Produces:** `AndroidControlsSection(caps)`:
  - yedi global eylem düğmesi; yetenek `no_permission` ise düğmeler devre dışı + "Telefonda erişilebilirlik izni verilmedi";
  - ses akışı kaydırıcıları;
  - Normal/Titreşim/Sessiz seçimi; `silent` reddedilirse "Telefonda Rahatsız Etmeyin erişimi verilmedi".
- Android'de İşlemler sekmesi ve PC güç düğmeleri gizli; "Kilitle" `power.lock` ile görünür.

- [x] **Adım 1: Başarısız testler** → FAIL:
  - `android agent shows controls section not processes`;
  - `global action button calls globalAction(back)`;
  - `no_permission disables actions with hint`;
  - `ringer silent rejected shows hint`;
  - `cpu null shows dash`;
  - `delete without fs.recycle asks permanent directly` (tek onay metni "Kalıcı olarak silinecek", `permanent: true`);
  - `pictures root has icon`;
  - `upload idles out after idleTimeout` (`rc_core`, sessiz sunucu);
  - `removing running download deletes partial after handle completes`.
- [x] **Adım 2:** Uygula.
- [x] **Adım 3:** PASS; `analyze` temiz.
- [x] **Adım 4: Commit** — `feat(rc_ui): Android ajanı için kontroller ve dosya silme`, `fix(rc_core): yüklemede boşta kalma süresi`, `fix(rc_ui): kaldırılan indirmenin yarım dosyası silinir`

### Task 14: Uçtan uca demo ve faz kapanışı

- [x] **Adım 1: Tüm doğrulamalar:**
  - `./gradlew :agent-core:test`;
  - `scripts\build.ps1`;
  - `rc_core`: `dart test` + interop (Go + JVM);
  - `rc_ui`, `mobile-app`, `desktop-app`: `flutter test` + `analyze`;
  - `flutter build apk --debug`, `flutter build windows --debug`.
- [x] **Adım 2: Elle demo** (kullanıcı; telefon ve PC aynı Wi-Fi'de, ağ profili Özel; APK `adb install -r` ile):
  1. Telefonda "Bu cihaz" → ajanı aç. Bildirim görünüyor; pil optimizasyonu muafiyeti isteniyor. İzinler ekranında beş izni de ver.
  2. Telefonu yeniden başlat → ilk kilit açılışından sonra bildirim geri geliyor (ajan verisi kimlik bilgisiyle şifreli depolamada; doğrudan açılış desteği yok).
  3. PC masaüstü uygulamasında telefon mDNS ile görünüyor. Telefondaki kodu gir → iki ekranda aynı SAS → onayla.
  4. Genel: pil, depolama, ağ, model. Kontroller: geri, ana ekran, son uygulamalar, bildirimler, hızlı ayarlar, güç menüsü, kilitle; ses akışları; sessiz/titreşim/normal.
  5. Erişilebilirliği telefonda kapat → PC'de düğmeler "izin verilmedi"ye dönüyor; tekrar aç → geri geliyor.
  6. Dosyalar:
     - dahili depolama, SD, İndirilenler, DCIM görünüyor;
     - gezin, klasör oluştur, yeniden adlandır;
     - PC'den yükle (galeride görünüyor), indir;
     - sil (kalıcı silme onayı);
     - ≥ 2 GB aktarımı Wi-Fi'yi kesip devam ettir.
  7. Ekran kapalıyken 10 dk bekle → PC'den bağlan, gecikme olmamalı. Boşta 8 saat sonra Ayarlar → Pil'de uygulamanın payını not et.
- [x] **Adım 3:** Etiket denetimi: `git log main..phase-4-android-agent --format=%B | grep -ciE "claude|generated with|co-authored"` → `0`.
- [x] **Adım 4:** Kabul ölçütleri ve ilerleme notları; `docs/README.md`'de Faz 4 = 👀.
- [x] **Adım 5:** Bağımsız tam branch gözden geçirmesi. Kritik ve Önemli bulgular testle düzeltilir; küçükler bu dosyaya yazılır.
- [x] **Adım 6: Commit** — `docs(phase-4): faz kapanışı, gözden geçirmeye hazır`. Merge/push yalnız kullanıcı onayıyla.

## İlerleme Notları

- **Task 1–14 uygulandı** (2026-12-17). Doğrulama: `agent-core` 159 JVM testi ✅; `scripts\build.ps1` ✅; `rc_core` 153 test + 8 birlikte çalışma testi (aynı testler Go ajanına ve JVM test ajanına karşı) ✅; `rc_ui` 93, `mobile-app` 19, `desktop-app` 7 widget/birim testi ✅; `flutter analyze` temiz; `flutter build apk --debug` ve `flutter build windows --debug` ✅. Commit mesajlarında imza: 0.
- **Plandan sapmalar (kararlar):** ayrıntılar commit'lerde ve kod açıklamalarında. Öne çıkanlar:
  - Geri dönüşümü olmayan cihazda silme, planın "tek onay" ifadesi yerine ADR-0026'daki iki adımlı onayla yapılır ("silinsin mi?" → "Kalıcı olarak silinecek"). Geri dönüşüm hiç denenmez.
  - Yüklemede boşta kalma bekçisi var. İptal ise gövde yazımının bitmesini bekler; hemen dönülürse Go ajanı kopan PUT'u fark etmeden "hedef meşgul" (409) veriyordu ve bunu birlikte çalışma testi yakaladı.
  - Task 12'de `cpu.percent` null olunca `rc_ui` derlemesi kırıldı. Bu yüzden "—" gösterimi ve `pictures` simgesi Task 12'ye çekildi.
  - Android cihaz `device.info.platform == 'android'` ile ayırt edilir.
- **Elle demo (2026-12-17, kısmen):** kullanıcı telefonda uygulama izinlerini verdi ve ajan düzgün çalışıyor görünüyor. Demo adımları (Task 14 Adım 2) tam denenmedi. **Bu kısma geri dönülecek:** açılışta başlama, mDNS ile görünme ve eşleştirme, Kontroller ve ses akışları, izin geri alınınca "izin verilmedi" durumu, dosya işlemleri ve kesilip süren ≥ 2 GB aktarım, ekran kapalıyken bağlantı ve 8 saatlik pil ölçümü. Keystore TLS el sıkışması, NSD, wake lock ve pil yalnız cihazda doğrulanabilir; kabul ölçütleri bu demodan sonra işaretlenecek.
- **Elle demo tamamlandı (2026-12-17):** kullanıcı demo adımlarının hepsini telefon ve PC ile denedi; hepsi çalıştı. Kabul ölçütleri işaretlendi. PC telefonu Cihazlar → "Ağda bulunanlar" listesinde mDNS ile gösteriyor (QR yalnız telefondan telefona eşleştirme içindir).
- **Sonraya bırakılanlar (demo sırasında bulundu):**
  - Telefondaki eşleştirme kartının açıklaması PC için yazılmış ("bu bilgisayarın IP adresi") ve telefonun IP adresini göstermiyor.
  - "Cihaz ekle" ekranında ağda bulunan cihazlar listelenmiyor; yalnız Cihazlar ana ekranında görünüyorlar.
  - PC'nin mDNS duyurusunda ilk IPv4 adresi sanal ağ kartınınki olabiliyor (bu PC'de WSL `172.28.32.1`). Telefon PC'yi bu adresle bulursa bağlanamayabilir: adres seçimi aynı alt ağı tercih etmeli, duyuru sanal kartları atlamalı.

## Gözden Geçirme

Son inceleme: tam branch, bağımsız inceleyici ajan (`51aa7cb..f339c31`). Kritik bulgu yok.

**Düzeltilenler (testle, kırmızı → yeşil):**
- **Önemli:** Kumanda sessizce koparsa (kapak kapandı, Wi-Fi düştü) bağlantı açık kalıyor ve CPU kilidi bütün gece tutuluyordu. Artık 15 sn'de bir ping atılıyor; pong gelmezse bağlantı kapanıyor (`silently dropped controller releases wake lock after ping timeout`).
- **Önemli:** Başlatma sürerken "Durdur"a basılırsa Netty sunucusu bildirimsiz dinlemeye devam ediyor, sonraki başlatma "port meşgul" alıyordu. Artık `StartGuard` başlatmayı iptal edip bekliyor ve oluşmuş çekirdeği kapatıyor; sunucu bağlanmadan önce kaydediliyor; iptal hata sayılmıyor (`StartGuardTest`, 4 test).
- **Önemli:** İzin durumu önbellekten okunuyordu; Ayarlar'dan uygulama açılmadan verilen izin görülmüyordu. Artık her okuma taze ve değişiklik `device.capabilitiesChanged` olarak yayılıyor (`LivePermissionsTest`).

**Ertelenen küçük bulgular:**
1. Eşleştirme, kapanmakta olan bir bağlantıda tamamlanırsa `holdWhileOpen` tutuşu servis durana kadar kalabilir (`Connection.fireClosed` sonrasında kayıt). Dar bir pencere.
2. Taklit (emulated) depolama büyük/küçük harf duyarsız. `…/android/DATA/io.rcontrol.mobile` gibi bir yazımla uygulamanın harici klasörüne ulaşılabilir. Gerçek veri dahili `noBackupFilesDir`'de olduğu için etkisi düşük. Yasak liste servis başında hesaplanır; sonradan takılan SD kartta liste eksik kalır.
3. Yükleme parça dosyası açılamazsa her hata 500 `internal` döner; Go 403/404'e eşler.
4. Ses akışı kaydırıcısı ajanın gerçek değerini izlemez: reddedilen veya yuvarlanan değişiklikte istenen değer görünür.
5. Ajan başlarken (çekirdek henüz yok) yapılan eşleştirme iptali `OfflineAdmin` deposuna gider. Canlı depo sonraki `touch`'ta eski listeyle üzerine yazarsa iptal geri gelebilir. Pencere dar.
6. Eşleşmemiş bağlantıların sayısı sınırsız ve boşta kalma süreleri yok (Go'da da aynı); ping kısmen hafifletir.
7. `AgentServer.scope` hiç iptal edilmez (yalnız `closeClient` işleri; sızıntı çok küçük).
8. İnceleyicinin cihazda doğrulanmasını önerdikleri:
   - Keystore + Netty TLS el sıkışması;
   - Android 12+'da `START_STICKY` yeniden başlatmasında `ForegroundServiceStartNotAllowedException`;
   - servis boyunca tutulan Wi-Fi kilitlerinin pile etkisi;
   - `onDestroy`'daki `runBlocking` süresi.
