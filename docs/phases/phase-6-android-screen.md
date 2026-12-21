# Faz 6 — Android Ekran Yayını + Kontrol

| | |
|---|---|
| **Branch** | `phase-6-android-screen` |
| **Durum** | ✅ Tamamlandı — elle demo tamam (2026-12-21), `test` ve `main`'e merge edildi |
| **Projeler** | `mobile-app`, `desktop-app`, `packages/rc_core`, `packages/rc_ui`, `protocol` |

## Amaç
Telefon ekranını PC'de canlı görmek ve fare/klavye ile kontrol etmek.

## Kabul Ölçütleri (faz sonu demo)
- [x] MediaProjection → MediaCodec H.264 → WebRTC; ekran döndürmede çözünürlük güncelleniyor.
- [x] "Telefonda onay bekleniyor" durumu kumandada gösteriliyor.
- [x] "Ekran paylaşımını açık tut" ayarı (varsayılan kapalı) iki moda göre doğru çalışıyor.
- [x] Erişilebilirlik `dispatchGesture` ile dokunma, uzun basma, kaydırma, sürükleme; odaktaki alana metin yazma.
- [x] Yan çubuk: geri / ana ekran / son uygulamalar / bildirimler / kilitle.

## Faz Başında Karara Bağlanacaklar
| Konu | Öneri | Durum |
|---|---|---|
| Telefon uzakta ve kilitli (kullanıcı, 2026-12-18): "açık tut" + otomatik onay; uyandırma, PIN yayında elle; libwebrtc tek kopya (`flutter_webrtc`'nin getirdiği); `screen.consentPending`; giriş çevirisi ajanda; yan çubuk mevcut metotlarla; telefonda ilk iş deneme | [ADR-0030](../adr/0030-android-screen-streaming-and-control.md) | ✅ Kabul |
| Onay penceresine erişilebilirlikle otomatik "Başlat": telefonda varsayılanı kapalı izin, yalnız ajanın isteğinden sonraki 10 sn | [ADR-0031](../adr/0031-android-auto-consent.md) | ✅ Kabul |
| `flutter_webrtc` Windows'ta yazılım çözme maliyeti | Demoda ölçülür (ADR-0030 §12) | ⏳ Ölçülmedi — Faz 7'ye devredildi |
| Android gelişmiş mod (Shizuku/ADB) | Faz sonunda değerlendirilir ([rapor §8](../reports/2026-12-11-technology-and-architecture-options.md#8-açık-konular-adr-adayları)) | ⏸ Ertelendi (Task 12 Step 4 notu) |

# Faz 6 Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Uzaktaki, ekranı kapalı ve kilitli telefonun ekranı PC'de canlı görünür ve fare/klavyeyle kontrol edilir.
- PC bağlanınca telefon ekranı uyanır.
- Onay "açık tut" ile bir kez ya da otomatik verilir.
- Kilit ekranı yayında görünür; PIN tıklanarak girilir.
- Telefon dönünce görüntü döner.

**Architecture:**
- **`agent-core` (saf Kotlin/JVM):**
  - `screen.*` yönlendiricisi ve yayın durum makinesi (`ScreenManager`).
  - Giriş ayrıştırıcı ve giriş→hareket çeviricisi (`GestureMapper`).
  - Android'e özgü her şey iki arayüzün arkasında: `ScreenPort` (yakalama + WebRTC + onay + uyandırma) ve `GestureSink` (erişilebilirlik).
  - JVM test ajanı sahte `ScreenPort` ile çalışır; `rc_core` birlikte çalışma testleri sinyalleşmeyi ona karşı koşar.
- **`app` (Android):**
  - `AndroidScreenPort`: `ProjectionHolder` (MediaProjection + tek `VirtualDisplay`, "açık tut"), `ConsentActivity`, `RcScreenCapturer` (`org.webrtc.VideoCapturer`), `WebRtcStream` (PeerConnection, `input` DataChannel), ekranı uyandırma kilidi.
  - `RcAccessibilityService` genişler: hareket (`dispatchGesture`), odaktaki alana metin, dar pencereli otomatik onay.
- **Kumanda (`rc_core`, `rc_ui`, `desktop-app`):**
  - Yeni olaylar `screen.consentPending` ve `screen.resized`.
  - Android hedefi: yan çubuk, "Telefonda onay bekleniyor", klavyeden metin.
  - Telefondaki "Bu cihaz"da iki ayar (`mobile-app`).

**Tech Stack:**
- Kotlin, `io.github.webrtc-sdk:android` — `flutter_webrtc 1.8.0`'ın getirdiği sürüm (`150.7871.10`), aynı koordinatla. Gradle tek kopyaya indirir.
- Android API'leri: `MediaProjectionManager`, `MediaProjectionConfig.createConfigForDefaultDisplay` (API 34+), `VirtualDisplay`, `DisplayManager.DisplayListener`, `PowerManager` (`SCREEN_BRIGHT_WAKE_LOCK | ACQUIRE_CAUSES_WAKEUP`), `AccessibilityService.dispatchGesture` + `GestureDescription.StrokeDescription.continueStroke`, `AccessibilityNodeInfo.ACTION_SET_TEXT` / `ACTION_SET_SELECTION` / `ACTION_IME_ENTER` (API 30+).
- Dart/Flutter: mevcut paketler (`flutter_webrtc ^1.8.0`).

**Spec:**
- Bu dosyanın Amaç ve Kabul Ölçütleri bölümleri.
- ADR: [0010](../adr/0010-webrtc-for-screen-and-input.md), [0013](../adr/0013-android-screen-sharing-consent-mode.md), [0024](../adr/0024-android-agent-structure.md), [0025](../adr/0025-android-control-actions.md), [0030](../adr/0030-android-screen-streaming-and-control.md), [0031](../adr/0031-android-auto-consent.md).
- Sözleşme: [`protocol/README.md`](../../protocol/README.md) (Faz 5'teki §5.10 ve §10 temel alınır).

## Global Constraints

- **Branch:** `phase-6-android-screen`. Merge sırası faz dalı → `test` → `main`; her biri ve push yalnız kullanıcı onayıyla.
- **Commit:** Conventional Commits; kapsam = proje (`feat(mobile-app): …`, `feat(rc_ui): …`).
  - ⚠️ Hiçbir commit mesajında yapay zekâ / asistan imzası, `Co-Authored-By` veya "Generated with" yok.
- **Her görevin commit'iyle güncellenenler:** bu dosyadaki kutucuklar; dokunulan projenin `docs/code-overview.md`'si (değişiklik günlüğü satırıyla); protokol değiştiyse `protocol/README.md` ve vektörler.
- **Protokol:** sürüm `1` kalır. Android'de `screen.*` PC ile aynıdır; farklar §5.10'a "Android" maddesi olarak yazılır (Task 2).
- **Yayın kuralları (Android):**
  - Aynı anda tek yayın; ikinci `screen.start` → `unavailable {reason: "busy"}`.
  - 30 fps. Kalite → uzun kenar ve bit hızı: `low` 1280 px / 2 Mbit/sn, `medium` 1920 px / 4 Mbit/sn, `high` doğal / 8 Mbit/sn. Büyütme yok; boyutlar çift sayıya yuvarlanır.
  - Kodlayıcı: donanım H.264 (`HardwareVideoEncoderFactory`); H.264 yoksa VP8 (yazılım).
- **WebRTC (PC ile aynı):**
  - Ajan teklif verir; trickle yok (aday toplama en çok 2 sn).
  - Yalnız UDP4 yerel adaylar; STUN/TURN yok.
  - Ajan `input` DataChannel'ını açar (sıralı, güvenilir).
  - ICE `disconnected` 10 sn sürerse ya da `failed`/`closed` olursa yayın durur.
  - Teklif sonrası 15 sn'de bağlantı kurulmazsa yayın durur.
- **Onay:**
  - En çok 60 sn beklenir; bekleme başında sahibine `screen.consentPending {auto}`.
  - Sonuç: verildi → yayın; reddedildi → `permission_denied {reason: "consent_denied"}`; süre doldu → `{reason: "consent_timeout"}`.
  - Projeksiyon varsa ("açık tut") onay istenmez.
  - Otomatik onay yalnız ayar açık, erişilebilirlik bağlı ve ajanın isteğinden sonraki 10 sn içinde.
- **"Açık tut" (ADR-0013):**
  - Açıkken yayın bitince PeerConnection kapanır, `VirtualDisplay` yüzeysiz bekler, projeksiyon sürer; bildirim "Ekran paylaşımı açık (beklemede)" + "Durdur".
  - Kapalıyken projeksiyon da durur, foreground türü `connectedDevice`'a döner.
  - Bildirimden "Durdur" ya da sistemin durdurması → yayın varsa `screen.stopped {reason: "projection_revoked"}`.
- **Uyandırma:** `screen.start` başında ekran uyandırılır; uyandırma kilidi yayın boyunca tutulur, yayın bitince bırakılır. Otomatik kilitleme yok. **Ajan PIN saklamaz ve girmez.**
- **Giriş (ajanda, `GestureMapper`):**
  - Sol düğme bas-bırak, kayma < eşik: < 500 ms dokunma, ≥ 500 ms uzun basma (basılı süre kadar, en çok 3000 ms).
  - Kayma ≥ eşik: canlı vuruş (başlangıç = basma anından bugüne, ara parçalar ≥ 30 ms'de bir, bırakınca biter).
  - Eşik: kısa kenarın %2'si.
  - Tekerlek: 120 birim = ekran yüksekliğinin %10'u kadar, imleç konumunda 100 ms kaydırma; pozitif `dy` (tekerlek yukarı) parmağı aşağı çeker.
  - Sağ düğme basışı = Geri; orta = Ana ekran; `Escape` = Geri.
  - `text` ve `Backspace`, `Delete`, `Enter`, `NumpadEnter`, `ArrowLeft`, `ArrowRight`, `Home`, `End` odaktaki düzenlenebilir alana uygulanır; diğer tuşlar yok sayılır.
  - `releaseAll` ve yön değişimi (`screen.resized`) süren vuruşu bitirir.
- **Erişilebilirlik kapsamı:** `canPerformGestures="true"`, `canRetrieveWindowContent="true"`, olaylar yalnız `typeWindowStateChanged`. Ajan pencere içeriğini kaydetmez, günlüğe yazmaz. Otomatik onay dışında hiçbir düğmeye basmaz.
- **Yetenekler (Android):** `screen.view` her zaman `available`; `screen.control` erişilebilirlik yoksa `no_permission`. PC'de değişiklik yok.
- **Testler:**
  - ⚠️ Otomatik testler gerçek MediaProjection, gerçek WebRTC ya da gerçek `dispatchGesture` kullanmaz; hepsi `ScreenPort` / `GestureSink` arkasında sahtelerle.
  - Gerçek cihaz yalnız Task 1 denemesinde ve elle demoda.
- **Metinler:** arayüz metinleri Türkçe ve yalnız `rc_ui` ARB (`rc_tr.arb`); Android bildirim ve erişilebilirlik açıklaması `app/src/main/res/values/strings.xml`'de Türkçe.
- **Komutlar:**
  - Kotlin: `cd mobile-app/android && ./gradlew :agent-core:test`.
  - APK: `cd mobile-app && flutter build apk --debug`.
  - Dart: Faz 5'teki gibi (`dart test`, `flutter test`, `flutter analyze`, birlikte çalışma `--tags interop`).
  - Go: değişmez; protokol vektör testleri `go test ./internal/protocol/...`.

## Review Focus

1. **Yayın ortasında dönme** (→ Task 3, Task 4, Task 10):
   - süren sürükleme biter, telefonda takılı dokunma kalmaz;
   - kumandaya `screen.resized` gelir;
   - kumanda yeni boyutla eşler (dokunulan yer doğru).
2. **Yayın ortasında projeksiyonun durması** (→ Task 4, Task 7). Bildirimden "Durdur" ya da sistem durdurur:
   - `screen.stopped {reason: "projection_revoked"}` gelir;
   - foreground türü `connectedDevice`'a döner;
   - sonraki `screen.start` yeniden onay ister ve çöküş olmaz.
3. **Kumandanın kaybolması** (→ Task 4). Wi-Fi düşer ya da PC uygulaması kapanır:
   - yayın en geç 15 sn'de biter ve uyandırma kilidi bırakılır;
   - "açık tut" açıksa projeksiyon sürer, kapalıysa durur;
   - yeni yayın `busy` almaz.
4. **Geç ya da reddedilen onay** (→ Task 4):
   - 60 sn sonra gelen onay kullanılmaz ("açık tut" kapalıysa projeksiyon hemen durur);
   - bu sırada bağlantı kapanırsa yarım yayın kalmaz;
   - aynı anda ikinci `screen.start` `busy` alır.
5. **Metin girilemeyen durumlar** (→ Task 3, Task 8). Odakta alan yok, parola alanı ya da `ACTION_SET_TEXT`'i desteklemeyen uygulama:
   - sessizce yok sayılır, çöküş yok;
   - parola alanında metin alan değişene kadar ajan içi tampona eklenir ve Backspace ondan siler.

---

### Task 1: Telefonda deneme (sivri uç) — onay, kilit ekranı, uyandırma, kodlayıcı

ADR-0030 §14. Sonuç bu dosyaya yazılır. Tutmayan madde kullanıcıya sorulur; plan ona göre düzeltilir ve deftere Ruling olarak yazılır.

**Files:**
- Create `mobile-app/android/app/src/main/kotlin/io/rcontrol/mobile/screen/ProjectionHolder.kt`: tek MediaProjection, `VirtualDisplay` ve "açık tut" mantığı. Task 7'de genişler.
- Create `…/screen/ConsentActivity.kt`: şeffaf etkinlik. `setShowWhenLocked(true)`, `setTurnScreenOn(true)`; `createScreenCaptureIntent` çağırır (API 34+ `createConfigForDefaultDisplay`) ve sonucu `ProjectionHolder`'a verir.
- Create `…/screen/ConsentClicker.kt`: `arm(untilMs)`; pencere olayında onay düğmesini önce `android:id/button1` ile, sonra "Şimdi başlat" / "Başlat" / "Start now" / "Start" metinleriyle arar.
- Create `mobile-app/android/app/src/debug/kotlin/io/rcontrol/mobile/SpikeActivity.kt` (yalnız debug derlemesi): dört düğme, sonuçları ekrana ve `filesDir/spike.log`'a yazar.
  - (a) "15 sn sonra onay iste (otomatik onay açık)";
  - (b) "Projeksiyonu başlat, 60 sn kare say, ilk ve son kareyi PNG kaydet";
  - (c) "15 sn sonra ekranı uyandır";
  - (d) "H.264 kodlayıcıları listele" (`MediaCodecList`, `video/avc` kodlayıcılar ve donanım bayrağı).
- Modify `AndroidManifest.xml`: `FOREGROUND_SERVICE_MEDIA_PROJECTION`, `WAKE_LOCK`, `ConsentActivity`; servis türü `connectedDevice|mediaProjection`. Debug manifest'e `SpikeActivity`.
- Modify `res/xml/accessibility_service_config.xml`: `canPerformGestures="true"`, `canRetrieveWindowContent="true"`, `accessibilityEventTypes="typeWindowStateChanged"`.
- Modify `res/values/strings.xml`: erişilebilirlik açıklaması. Yeni metin: "Uzaktan kontrol: sistem eylemleri, PC'den dokunma ve yazma, ekran kaydı onayının otomatik verilmesi (yalnız izin verildiyse)".

> **Atlandı (2026-12-21):** ayrı telefon denemesi yapılmadı; aynı soruları (onay, kilit, uyandırma, kodlayıcı) Task 12 elle demosu kapsadı ve kullanıcı demonun tamam olduğunu bildirdi.

- [ ] **Step 1:** Yukarıdakileri yaz; `cd mobile-app && flutter build apk --debug` başarılı.
- [ ] **Step 2:** Kullanıcıya deneme adımlarını ver ve sonuçları al:
  1. APK'yı kur, erişilebilirliği yeniden aç (yapılandırma değişti).
  2. (d) çalıştır, listeyi bildir.
  3. (a): düğmeye bas, telefonu kilitle, 30 sn bekle, kilidi aç. Bildirilecekler:
     - pencere kilit üstünde açıldı mı;
     - otomatik basıldı mı;
     - projeksiyon alındı mı.
  4. (a)'yı kilit açıkken tekrarla.
  5. (b): başlat, telefonu kilitle, 60 sn sonra kilidi aç. Bildirilecekler:
     - projeksiyon yaşıyor mu;
     - kare sayısı;
     - son PNG'de kilit ekranı görünüyor mu.
  6. (c): ekranı kapat, uyanıyor mu.
- [ ] **Step 3:** Sonuçları bu dosyanın "İlerleme Notları"na yaz (telefon modeli, Android sürümü, a–d). Tutmayan madde varsa kullanıcıya sor, kararı deftere `Ruling:` olarak yaz.
- [ ] **Step 4:** Commit: `feat(mobile-app): Faz 6 telefon denemesi (onay, kilit, uyandırma, kodlayıcı)`.

### Task 2: Protokol — Android ekran yayını

**Files:**
- Modify `protocol/README.md` §5.2: Android yetenek adlarına `screen.view`, `screen.control`.
- Modify `protocol/README.md` §5.10: olay tablosuna şunlar eklenir:
  - `screen.consentPending {auto: bool}`;
  - `screen.resized {width, height}`;
  - `screen.stopped` nedenlerine `projection_revoked`.
- §5.10 sonuna "Android" maddeleri (Global Constraints'teki onay, "açık tut", uyandırma, kalite kuralları) ve şu farklar:
  - `screen.monitors` tek ekran döner: `{index: 0, name: "Telefon ekranı", x: 0, y: 0, width, height, primary: true}` (o anki yön).
  - `screen.start.monitor` 0 değilse `invalid_params`.
  - `hideIndicator: true` → `permission_denied {reason: "indicator_not_allowed"}`.
  - `screen.elevate` → `unknown_method`.
  - Hata tablosuna `consent_denied`, `consent_timeout`.
- §10'a "Android'de" alt maddesi (Global Constraints'teki giriş kuralları).
- Create `protocol/vectors/valid/{screen_consent_pending_event,screen_resized_event,screen_monitors_android_result}.json`.

- [x] **Step 1:** Vektörleri ekle; Go `go test ./internal/protocol/...` ve `rc_core` vektör testi bunları kanonik kodlayıcıdan geçirir (mevcut `valid/` döngüsü).
- [x] **Step 2:** Çalıştır: `cd windows-agent && go test ./internal/protocol/...` ve `cd packages/rc_core && dart test test/protocol` → PASS.
- [x] **Step 3:** Commit `docs(protocol): Android ekran yayını, onay ve döndürme olayları`.

### Task 3: `agent-core` — giriş ayrıştırıcı ve `GestureMapper`

**Files:**
- Create `mobile-app/android/agent-core/src/main/kotlin/io/rcontrol/agent/screen/Input.kt`, `GestureMapper.kt`.
- Test `…/src/test/kotlin/io/rcontrol/agent/screen/InputTest.kt`, `GestureMapperTest.kt`.

**Interfaces:**
- Produces:
```kotlin
sealed interface InputMsg {
  data class Move(val x: Double, val y: Double) : InputMsg       // 0–1'e sıkıştırılmış
  data class Button(val b: String, val down: Boolean) : InputMsg  // "left"|"right"|"middle"
  data class Wheel(val dx: Int, val dy: Int) : InputMsg
  data class Key(val code: String, val down: Boolean) : InputMsg
  data class Text(val s: String) : InputMsg                       // ≤ 64 karakter
  data object ReleaseAll : InputMsg
}
fun parseInput(raw: String): InputMsg?   // §10 kuralları; geçersiz → null

data class Px(val x: Float, val y: Float)
sealed interface Gesture {
  data class Tap(val at: Px) : Gesture
  data class LongPress(val at: Px, val ms: Long) : Gesture
  data class StrokeStart(val from: Px, val to: Px, val ms: Long) : Gesture
  data class StrokeMove(val to: Px, val ms: Long) : Gesture
  data class StrokeEnd(val at: Px) : Gesture
  data class Scroll(val at: Px, val dyPx: Float) : Gesture        // pozitif = parmak aşağı
  data class Global(val action: GlobalAction) : Gesture           // BACK, HOME
  data class Text(val s: String) : Gesture
  data class EditKey(val key: Edit) : Gesture
}
enum class Edit { BACKSPACE, DELETE, ENTER, LEFT, RIGHT, HOME, END }
class GestureMapper(private val size: () -> DisplaySize, private val now: () -> Long) {
  fun on(m: InputMsg): List<Gesture>
  fun cancel(): List<Gesture>   // süren vuruş varsa StrokeEnd
}
data class DisplaySize(val width: Int, val height: Int)
```

- [x] **Step 1: Failing tests.**
  - `InputTest`: `protocol/vectors/input/*.json` hepsi çözülür; `vectors/input/invalid/*.json` hepsi `null` döner.
  - `GestureMapperTest` (sahte saat; ekran 1080×2400, eşik 21,6 px):
    - `tapUnder500ms`: move(0.5,0.5), down, +100 ms up → `[Tap(540,1200)]`.
    - `longPressAt500ms`: down, +700 ms up → `[LongPress(540,1200,700)]`; +5000 ms → `ms = 3000`.
    - `dragBecomesLiveStroke`: down at (0.5,0.5), +200 ms move (0.5,0.6) → `StrokeStart(from=(540,1200), to=(540,1440), ms=200)`; +10 ms move → nothing (< 30 ms); +40 ms move (0.5,0.7) → `StrokeMove((540,1680), 50)`; up → `StrokeEnd`.
    - `smallJitterIsStillTap`: down, move 10 px, up after 100 ms → `Tap` at the down position.
    - `wheelScrolls`: `Wheel(0, 120)` at (0.5,0.5) → `Scroll((540,1200), +240)`; `Wheel(0,-240)` → `-480`.
    - `rightIsBackMiddleIsHome`: right down → `Global(BACK)`; right up → nothing; middle down → `Global(HOME)`; `Key("Escape", true)` → `Global(BACK)`.
    - `editKeysAndText`: `Key("Backspace", true)` → `EditKey(BACKSPACE)`; `down=false` → nothing; `Key("KeyA", true)` → nothing; `Text("ğü")` → `Text("ğü")`; `NumpadEnter` → `ENTER`.
    - `releaseAllEndsStroke` and `cancelEndsStroke`: süren vuruşta `ReleaseAll` / `cancel()` → `[StrokeEnd(last)]`; vuruş yokken `[]`.
    - `upWithoutDownIgnored`.
- [x] **Step 2:** `./gradlew :agent-core:test --tests '*GestureMapperTest' --tests '*InputTest'` → FAIL (sınıflar yok).
- [x] **Step 3:** Implement (Global Constraints'teki giriş kuralları).
- [x] **Step 4:** Testler → PASS.
- [x] **Step 5:** Commit `feat(mobile-app): giriş ayrıştırıcı ve dokunma hareketi çevirici`.

### Task 4: `agent-core` — `ScreenPort`, `ScreenManager`, `screen.*` yönlendiricisi, yetenekler

**Files:**
- Create `agent-core/…/screen/ScreenPort.kt`, `ScreenManager.kt`, `ScreenRouter.kt`.
- Modify `device/Capabilities.kt` (`screen.view`, `screen.control`), `AgentCore.kt` (zincir `DeviceRouter → ScreenRouter → FsRouter`; yeni parametreler), `testagent/Main.kt` + Create `testagent/FakeScreenPort.kt`.
- Test `…/screen/ScreenManagerTest.kt`, `ScreenRouterTest.kt`; `device/CapabilitiesTest.kt` güncellenir.

**Interfaces:**
- Consumes: Task 3 `GestureMapper`, `parseInput`, `DisplaySize`, `Gesture`.
- Produces:
```kotlin
enum class Quality(val wire: String) { LOW("low"), MEDIUM("medium"), HIGH("high") }
fun targetSize(display: DisplaySize, q: Quality): DisplaySize   // uzun kenar 1280/1920/doğal, çift, büyütme yok
fun bitrate(q: Quality): Int                                   // 2_000_000 / 4_000_000 / 8_000_000
enum class Consent { GRANTED, DENIED, TIMEOUT }
enum class Ice { CONNECTED, DISCONNECTED, FAILED, CLOSED }
interface StreamListener { fun onIce(s: Ice); fun onInput(raw: String) }
interface MediaSession {
  val offerSdp: String
  val encoder: String                                   // "h264_hw" | "vp8_sw"
  val size: DisplaySize
  suspend fun answer(sdp: String)                       // bozuk SDP → IllegalArgumentException
  fun setQuality(q: Quality, size: DisplaySize): DisplaySize
  fun close()
}
interface ScreenPort {
  fun displaySize(): DisplaySize
  val displayChanges: Flow<DisplaySize>
  val projectionRevoked: Flow<Unit>
  fun hasProjection(): Boolean
  suspend fun requestConsent(auto: Boolean): Consent    // en çok 60 sn
  suspend fun open(q: Quality, size: DisplaySize, l: StreamListener): MediaSession
  fun stopProjection()
  fun setAwake(on: Boolean)
}
fun interface GestureSink { fun perform(g: Gesture): Boolean }   // false: erişilebilirlik yok
interface ScreenSettings { fun keepSharing(): Boolean; fun autoConsent(): Boolean }
class ScreenManager(port: ScreenPort, gestures: GestureSink, settings: ScreenSettings,
                    scope: CoroutineScope, now: () -> Long,
                    answerTimeoutMs: Long = 15_000, iceGraceMs: Long = 10_000, consentTimeoutMs: Long = 60_000)
// AgentCore(..., screen: ScreenPort? = null, gestures: GestureSink = GestureSink { false }, screenSettings: ScreenSettings)
```
- Owner = `ConnectionContext`; olaylar `conn.send(Event(...))`; kapanış `conn.invokeOnClose`.

- [x] **Step 1: Failing tests** (`ScreenManagerTest`, sahte port ve sanal zaman `runTest`):
  - `startAsksConsentAndSendsPending`: ekran 1080×2400, projeksiyon yok, autoConsent açık → `setAwake(true)`; sahibine `screen.consentPending {auto: true}`; `requestConsent(true)`; GRANTED → `open(MEDIUM, 864×1920)` → sonuç `{sdp, encoder: "h264_hw", width: 864, height: 1920, fps: 30}` (`encoder` sahte oturumdan).
  - `keepSharingSkipsConsent`: `hasProjection()=true` → `requestConsent` çağrılmaz, `consentPending` gönderilmez.
  - `consentDeniedAndTimeout`: DENIED → `RpcException(PERMISSION_DENIED, data reason "consent_denied")`; TIMEOUT → `"consent_timeout"`; ikisinde de `setAwake(false)`.
  - `secondStartIsBusy`: onay beklerken ikinci bağlantıdan `start` → `unavailable {reason: "busy"}`.
  - `ownerClosedDuringConsent`: onay beklerken sahip kapanır, sonra GRANTED → `open` çağrılmaz; `keepSharing=false` ise `stopProjection()`; yeni `start` busy almaz.
  - `answerTimeoutStops`: 15 sn'de `answer` yok → `close()`, `setAwake(false)`, sahibine `screen.stopped {reason: "error"}`.
  - `iceDisconnectedGrace`: DISCONNECTED → 9 sn CONNECTED → sürer; DISCONNECTED 10 sn → `screen.stopped {reason: "ice"}`; FAILED → hemen.
  - `stopKeepsProjectionWhenKeepSharing`: `stop` → `close()`, `setAwake(false)`; `keepSharing=true` → `stopProjection` çağrılmaz; `false` → çağrılır.
  - `projectionRevokedStops`: yayın sürerken `projectionRevoked` yayar → `screen.stopped {reason: "projection_revoked"}`, `close()`.
  - `rotationSendsResizedAndCancelsStroke`: yayın sürerken `displayChanges` 2400×1080 yayar → `setQuality(q, targetSize(2400×1080, q))`, sahibine `screen.resized {width, height}`; süren vuruş varsa önce `StrokeEnd` gönderilir.
  - `inputGoesToGestures`: `onInput("{\"t\":\"button\",\"b\":\"right\",\"down\":true}")` → `perform(Global(BACK))`; bozuk JSON → hiçbir şey.
  - `configureChangesQuality`: `configure(HIGH)` → `setQuality(HIGH, targetSize(…))`, sonuç `{encoder, width, height}`.
  - `targetSizeTable`: 1080×2400: LOW → 576×1280; MEDIUM → 864×1920; HIGH → 1080×2400. 720×1280: MEDIUM → 720×1280 (büyütme yok).
- `ScreenRouterTest` (gerçek `ConnectionContext` sahtesiyle):
  - `screen.monitors` sonucu `screen_monitors_android_result` vektörüyle aynı biçimde.
  - `screen.start {monitor: 1}` → `invalid_params`.
  - `{hideIndicator: true}` → `permission_denied indicator_not_allowed`.
  - `screen.elevate` → `unknown_method`.
  - `fs.list` sonraki yönlendiriciye geçer.
  - `screen` yoksa (`port == null`) `screen.*` → `unavailable {reason: "unsupported"}`.
- `CapabilitiesTest`: `screen.view` her zaman `available`; `screen.control` erişilebilirliğe bağlı.
- [x] **Step 2:** `./gradlew :agent-core:test` → yeni testler FAIL.
- [x] **Step 3:** Implement. `ScreenManager` tek kilit (Mutex) ile durum: `Idle | Consent(owner, job) | Streaming(owner, session, mapper)`. `FakeScreenPort` (test ajanı):
  - onay 200 ms'de GRANTED;
  - `offerSdp` = sabit geçerli bir H.264 teklif metni (`v=0` …);
  - `answer` her SDP'yi kabul eder;
  - `displayChanges` yok.
- [x] **Step 4:** `./gradlew :agent-core:test` → hepsi PASS.
- [x] **Step 5:** Commit `feat(mobile-app): ekran yayını durum makinesi ve screen.* yönlendiricisi`.

### Task 5: `rc_core` — Android olayları, zaman aşımı, birlikte çalışma

**Files:**
- Modify `packages/rc_core/lib/src/client/screen_models.dart`:
  - `ScreenConsentPending(bool auto)` (`screen.consentPending`);
  - `ScreenResized(int width, int height)` (`screen.resized`).
- Modify `screen_client.dart`: `startTimeout` 75 sn (Android onayı 60 sn + kurulum; PC kendi sınırlarıyla daha erken yanıtlar).
- Test `test/client/screen_client_test.dart`; birlikte çalışma `test/interop/android_screen_interop_test.dart` (JVM test ajanına karşı, `@Tags(['interop'])`).

- [x] **Step 1: Failing tests:**
  - vektörlerden iki yeni olay ayrışır;
  - `ScreenClient.startTimeout == Duration(seconds: 75)`;
  - interop: `screen.start` → önce `ScreenConsentPending`, sonra teklif;
  - interop: ikinci bağlantıdan `start` → `RcRemoteException(reason: 'busy')`;
  - interop: `stop` sonrası yeni `start` başarılı;
  - interop: `screen.monitors` tek ekran.
- [x] **Step 2:** `dart test` ve `dart test --tags interop --run-skipped` → FAIL.
- [x] **Step 3:** Implement.
- [x] **Step 4:** İkisi PASS.
- [x] **Step 5:** Commit `feat(rc_core): Android ekran olayları ve onay zaman aşımı`.

### Task 6: `app` — WebRTC akışı ve yakalayıcı

**Files:**
- Modify `mobile-app/android/app/build.gradle.kts`: `implementation("io.github.webrtc-sdk:android:150.7871.10")` (yorum: `flutter_webrtc` ile aynı koordinat ve sürüm; sürüm güncellenirse ikisi birlikte).
- Create `…/screen/RcScreenCapturer.kt`:
  - `org.webrtc.VideoCapturer`;
  - `ProjectionHolder`'ın `VirtualDisplay`'ine `SurfaceTextureHelper` yüzeyini bağlar;
  - `changeCaptureFormat(w, h)` → `VirtualDisplay.resize`;
  - `stopCapture()` yüzeyi ayırır, projeksiyonu kapatmaz.
- Create `…/screen/WebRtcStream.kt`:
  - `MediaSession`'ı uygular.
  - `PeerConnectionFactory`: `HardwareVideoEncoderFactory` (H.264 tercih), yoksa `SoftwareVideoEncoderFactory` VP8.
  - `PeerConnection` (ICE sunucusu yok, `continualGatheringPolicy = GATHER_ONCE`, yalnız UDP), `input` DataChannel.
  - Teklif aday toplama bitince ya da 2 sn sonra.
  - Bit hızı `RtpParameters.encodings[0].maxBitrateBps`, `maxFramerate = 30`.
  - `encoder` adı = seçilen kodlayıcının adı (`"h264_hw"` / `"vp8_sw"`).
- Test: yalnız derleme (Android sınıfları JVM'de çalışmaz). Saf kısımlar (`targetSize`, `bitrate`) Task 4'te test edildi.

- [x] **Step 1:** Implement; `flutter build apk --debug` başarılı.
- [x] **Step 2:** `./gradlew :app:dependencies --configuration debugRuntimeClasspath | grep webrtc-sdk` → tek satır `io.github.webrtc-sdk:android:150.7871.10`.
- [x] **Step 3:** Commit `feat(mobile-app): WebRTC akışı ve ekran yakalayıcı`.

### Task 7: `app` — `AndroidScreenPort`, "açık tut", uyandırma, bildirim, servis bağlantısı

**Files:**
- Create `…/screen/AndroidScreenPort.kt`: `ScreenPort`'u uygular.
  - `requestConsent(auto)` sırası:
    1. `auto` ise `ConsentClicker.arm(now+10 sn)`.
    2. Erişilebilirlik bağlıysa `ConsentActivity`'yi arka plandan başlatır; değilse "PC ekranınızı görmek istiyor — dokunun" bildirimi gösterir.
    3. Sonucu 60 sn bekler.
    4. GRANTED'da önce `startForeground(…, CONNECTED_DEVICE | MEDIA_PROJECTION)`, sonra `getMediaProjection`.
  - `displayChanges`: `DisplayManager.DisplayListener` (döndürmede gerçek boyut).
  - `setAwake`: `SCREEN_BRIGHT_WAKE_LOCK | ACQUIRE_CAUSES_WAKEUP` (en çok 30 dk; yayın bitince bırakılır).
  - `stopProjection`: projeksiyonu kapatır, foreground türünü `CONNECTED_DEVICE`'a döndürür.
- Modify `ProjectionHolder.kt`: `MediaProjection.Callback.onStop` → `projectionRevoked`; tek `VirtualDisplay` (Android 14 kuralı) yeniden kullanılır.
- Modify `AgentService.kt`:
  - `AgentCore(screen = AndroidScreenPort(…), gestures = …, screenSettings = AgentPrefs)`;
  - bildirimler: "Ekran paylaşılıyor · <kumanda>" ve "Ekran paylaşımı açık (beklemede)", ikisinde "Durdur" (`stopProjection` + yayını bitir).
- Modify `AgentPrefs.kt`: `keepSharing`, `autoConsent` (ikisi varsayılan `false`); `ScreenSettings`'i uygular.
- Modify `AgentChannel.kt`:
  - `agent.screenSettings` → `{keepSharing, autoConsent}`;
  - `agent.setScreenSettings {keepSharing?, autoConsent?}`;
  - "açık tut" kapatılırsa ve yayın yoksa projeksiyon hemen durur.
- Modify `res/values/strings.xml`: bildirim metinleri.

- [x] **Step 1:** Implement; `flutter build apk --debug` başarılı; `./gradlew :agent-core:test` hâlâ PASS.
- [x] **Step 2:** Commit `feat(mobile-app): ekran yayını servis bağlantısı, açık tut ve uyandırma`.

### Task 8: `app` — erişilebilirlik: hareket, metin, otomatik onay

**Files:**
- Create `…/screen/GestureExecutor.kt`: `GestureSink`'i uygular; erişilebilirlik bağlı değilse `false`.
  - `Tap`: 50 ms vuruş; `LongPress`: `ms` süreli vuruş.
  - `Stroke*`: `StrokeDescription(willContinue = true)` + `continueStroke`; `StrokeEnd`: `willContinue = false`.
  - `Scroll`: 100 ms vuruş.
  - `Global`: `performGlobalAction`.
- Create `…/screen/TextEditor.kt`:
  - Alan: `rootInActiveWindow.findFocus(FOCUS_INPUT)`, düzenlenebilir değilse yok say.
  - `Text`: seçimin yerine ekler (`ACTION_SET_TEXT` + `ACTION_SET_SELECTION`).
  - `BACKSPACE` / `DELETE`: imleçten önce/sonra bir karakter ya da seçim.
  - `LEFT` / `RIGHT` / `HOME` / `END`: seçimi taşır.
  - `ENTER`: API 30+ `ACTION_IME_ENTER`, yoksa çok satırlıysa `"\n"`.
  - Parola alanı (`isPassword`): metin, alan değişene kadar ajan içi tamponda tutulur ve alana tampon yazılır.
- Modify `ConsentClicker.kt`: Task 1 sonucuna göre düğme kimliği/metin listesi; yalnız `arm` penceresinde ve yalnız `com.android.systemui` (ya da Task 1'de görülen paket) penceresinde; tıklama günlüğe yazılır.
- Modify `RcAccessibilityService.kt`: `onAccessibilityEvent` → `ConsentClicker`; `GestureExecutor` ve `TextEditor` için örnek erişimi.
- Test: `agent-core` tarafı Task 3/4'te; burada derleme.
  - Saf karar mantığı `agent-core/…/screen/TextOps.kt`'de ve JVM'de test edilir:
```kotlin
sealed interface EditOp { data class Insert(val s: String) : EditOp; data class Key(val k: Edit) : EditOp }
fun applyEdit(text: String, selStart: Int, selEnd: Int, op: EditOp): Pair<String, Int>   // (yeni metin, imleç)
fun shouldClick(pkg: String, nowMs: Long, armedUntilMs: Long, allowed: Set<String>): Boolean
```
- [x] **Step 1: Failing tests** `agent-core/…/screen/TextOpsTest.kt`:
  - `"abc"`, imleç 3, Insert("d") → `("abcd", 4)`; seçim 1..2, Insert("X") → `("aXc", 2)`;
  - BACKSPACE imleç 0 → değişmez; DELETE sonda → değişmez;
  - LEFT 0'da 0 kalır; END → uzunluk.
  - `shouldClick`: süre içinde ve doğru paket → true; süre geçmiş ya da başka paket → false.
- [x] **Step 2:** FAIL → **Step 3:** implement → **Step 4:** PASS; `flutter build apk --debug` başarılı.
- [x] **Step 5:** Commit `feat(mobile-app): erişilebilirlikle dokunma, metin ve otomatik onay`.

### Task 9: `mobile-app` (Dart) — "Bu cihaz"da ekran paylaşımı ayarları

**Files:**
- Modify `mobile-app/lib/agent_channel_gateway.dart`: `AgentControl` gains `Future<ScreenShareSettings> screenSettings()` and `Future<ScreenShareSettings> setScreenSettings({bool? keepSharing, bool? autoConsent})`; `class ScreenShareSettings {final bool keepSharing, autoConsent;}`.
- Create `mobile-app/lib/screen_share_settings.dart`: iki `SwitchListTile` kartı.
  - "Ekran paylaşımını açık tut", altında "Bir kez onaylarsınız; PC bağlanmadığında yakalama bekler. Ekran kaydı simgesi açık kalır."
  - "Ekran kaydı onayını otomatik ver", altında "PC ekranı istediğinde onay penceresine otomatik basılır. Erişilebilirlik izni gerekir."
  - Erişilebilirlik kapalıyken ikinci anahtar devre dışı ve "Erişilebilirlik izni kapalı" notu.
  - Hata olursa değer geri döner ve "Ayar kaydedilemedi: …" snackbar'ı çıkar.
- Modify `agent_header.dart` (ya da mobil "Bu cihaz" bölümü): kart izinlerin altında.
- Modify `packages/rc_ui/lib/l10n/rc_tr.arb` (yalnız sona ekleme + `flutter gen-l10n`): `screenShareSection`, `keepSharing`, `keepSharingHint`, `autoConsent`, `autoConsentHint`, `autoConsentNeedsAccessibility`.
- Test `mobile-app/test/app_test.dart` (sahte `AgentControl`).

- [x] **Step 1: Failing tests:**
  - "ekran paylaşımı ayarları varsayılan kapalı ve değişir": iki anahtar kapalı; birine dokununca sahte `setScreenSettings(keepSharing: true)` çağrılır ve anahtar açık kalır.
  - "hata olursa geri döner": anahtar kapalı kalır, `SnackBar` var.
  - "erişilebilirlik kapalıyken otomatik onay devre dışı".
- [x] **Step 2:** FAIL → **Step 3:** implement → **Step 4:** `flutter test` ve `flutter analyze` temiz.
- [x] **Step 5:** Commit `feat(mobile-app): Bu cihaz ekranında ekran paylaşımı ayarları`.

### Task 10: `rc_ui` — Android hedefli ekran görünümü

**Files:**
- Modify `packages/rc_ui/lib/src/screen/screen_session.dart`:
  - `ScreenViewState.consentPending` (bool, `ScreenConsentPending`'de true, teklif gelince false);
  - `ScreenResized` → `offer` boyutu güncellenir (`videoSize`).
- Modify `screen_view_screen.dart`: hedef `session.info.platform == 'android'` ise:
  - bağlanırken "Telefonda onay bekleniyor" (+ `auto` ise "Otomatik onay deneniyor…");
  - `SpecialKeysBar` ve dokunma kipi düğmesi gizli;
  - sağda dikey yan çubuk `AndroidSideBar` (Geri / Ana ekran / Son uygulamalar / Bildirimler / Kilitle → `globalAction(...)` ve `lock()`);
  - klavye: `KeyEvent.character` yazdırılabilir ve Ctrl/Alt basılı değilse `InputText`, yoksa `kW3cCodes` ile `InputKey`;
  - eşleme yeni video boyutuyla (`setViewport`).
- Create `screen/android_side_bar.dart`.
- Modify `screen_tab.dart`: Android hedefte "Yönetici olarak bağlan" ve monitör seçimi gizli.
- Modify `describeScreenError` / `describeStopReason`: `consent_denied`, `consent_timeout`, `projection_revoked`.
- Modify ARB (sona ekleme): `screenConsentPending`, `screenConsentAuto`, `screenErrConsentDenied`, `screenErrConsentTimeout`, `screenStopProjectionRevoked`, `androidBack`, `androidHome`, `androidRecents`, `androidNotifications`, `androidLock`.
- Test `test/screen_view_test.dart`; `test/fakes.dart` (`FakeAgentSession.info` Android varyantı, `globalAction` kaydı).

- [x] **Step 1: Failing tests:**
  - 'android: consent pending shown until offer': olay → metin görünür; teklif → kaybolur.
  - 'android: side bar actions': her düğme `globalAction(back|home|recents|notifications)` ve `lock` kaydeder.
  - 'android: no special keys or touch mode toggle'.
  - 'android: typed character goes as text': `KeyA` + karakter 'a' → `InputText('a')`; `Backspace` → `InputKey('Backspace', true)`.
  - 'android: resized updates mapping': `ScreenResized(2400,1080)` sonrası video alanının ortasına tıklama `InputMove(0.5,0.5)`.
  - 'consent denied / timeout / projection revoked texts'.
  - 'windows target unchanged': mevcut testler aynen geçer.
- [x] **Step 2:** FAIL → **Step 3:** implement → **Step 4:** `flutter test`, `flutter analyze` temiz.
- [x] **Step 5:** Commit `feat(rc_ui): Android ekran görünümü, yan çubuk ve onay bekleniyor durumu`.

### Task 11: `desktop-app` — Android cihaz için Ekran sekmesi

**Files:**
- Test `desktop-app/test/…`: Android cihaz paneli `screen.view` `available` iken Ekran sekmesini gösterir ve görünüm yan çubukla açılır (sahte oturum).
- Kod değişikliği beklenmez (panel `rc_ui`'den gelir). Gerekirse yalnız kayıt/yapılandırma.

- [x] **Step 1:** Test yaz → çalıştır. Geçerse kod değişmez; geçmezse eksik bağlantıyı ekle.
- [x] **Step 2:** `flutter test`, `flutter analyze`, `flutter build windows --release` (çalışan `rc_desktop.exe` varsa debug derleme kilitlenir).
- [x] **Step 3:** Commit `test(desktop-app): Android cihaz için Ekran sekmesi`.

### Task 12: Elle demo, ölçüm ve faz kapanışı

- [x] **Step 1:** Tam doğrulama:
  - `./gradlew :agent-core:test`;
  - `flutter build apk --debug`;
  - Dart testleri ve analiz (rc_core, rc_ui, desktop, mobile);
  - birlikte çalışma;
  - Go `go test ./...` (protokol vektörleri).
- [x] **Step 2:** Kullanıcıya elle demo adımları (PC'de masaüstü uygulaması, telefon uzakta):
  1. "açık tut" kapalı + otomatik onay kapalı → "Telefonda onay bekleniyor", telefonda onay, yayın.
  2. Otomatik onay açık, telefon kilitli → uyanma, (Task 1'e göre) otomatik onay, kilit ekranında PIN'i tıklayarak gir.
  3. "açık tut" açık → yayını kapat-aç, onay sorulmuyor; bildirimden "Durdur" → PC'de "Telefonda paylaşım durduruldu".
  4. Dokunma, uzun basma, kaydırma, sürükleme (ana ekranda simge taşıma), tekerlek, sağ tık = Geri.
  5. Bir mesaj uygulamasında metin yazma, Backspace, Enter.
  6. Yan çubuğun beş düğmesi.
  7. Telefonu döndür → görüntü ve dokunma doğru.
  8. Ölçüm: istatistik katmanından fps ve gecikme; Görev Yöneticisi'nde `rc_desktop.exe` CPU % (1080p, 30 fps).
- [x] **Step 3:** Sonuçlar "İlerleme Notları"na; kabul ölçütleri işaretlenir.
- [x] **Step 4:** Shizuku/ADB gelişmiş mod için kısa değerlendirme notu (karar kullanıcıya).
- [x] **Step 5:** Commit `docs(phase-6): faz tamamlandı, test ve main'e merge edildi` (kullanıcı demoyu onaylayıp merge'e izin verdi).

## İlerleme Notları

- **2026-12-18 — Task 2–11 tamam.** Tam doğrulama: Go 26 paket, `build.ps1`, rc_core 177, rc_ui 141, desktop 9, mobile 22, agent-core 223, birlikte çalışma 10, APK debug. Telefon denemesi (Task 1 Step 2–3) ve elle demo (Task 12 Step 2–5) kullanıcıyı bekliyor.
- **Son inceleme (Opus, tüm dal):** düzeltilenler — uzun basılı sürüklemede 60 sn'yi aşan vuruş süresi (çökme) ve ekran olay döngüsünün hataya dayanıklılığı; otomatik onayın yalnız sistem arayüzü penceresine basması; onay sırasında durdurmada bekleme iptali (eski isteğin yenisini silmemesi); ajan kapanınca projeksiyonun durması; 30 dk'yı aşan yayında uyandırma kilidinin yenilenmesi. Ertelenen küçük bulgular: yayın başında gereksiz `screen.resized`, kurulum sırasında projeksiyon kaybında siyah yayın, `end()` ile giriş döngüsü yarışı, `consentPending.auto`'nun erişilebilirliği hesaba katmaması, otomatik onay günlüğünde kumanda adı/zaman eksikliği, DataChannel `dispose` eksikliği.
- **2026-12-21 — Faz 5 hatası incelemesi: telefondan PC kontrolünden sonra fare tıklamaları kayıyor.** Belirti: tıklamalar hem PC'nin kendi faresinde hem uzaktan kontrolde imlecin olduğu yerden başka yerde çalışıyordu; yalnız yeniden başlatma düzeltti. `screen.log`/`service.log` (18–19 Aralık, 5 yayın): hepsi temiz kapanmış (`reason=client`, yardımcı ~80 ms'de çıkmış, öldürülmemiş), giriş/masaüstü/DPI uyarısı yok → takılı tuş/düğme yolları elendi; bozulma Windows'un ekran/imleç durumunda. Şüpheli yayın 18 Aralık 23:52 (monitör 1 = ikinci monitör, yönetici onaylı); 45 sn sonra telefondan yeniden başlatma. PC karma GPU'lu (Intel Iris Xe ekranı sürüyor, NVIDIA RTX 3070 Ti kodluyor). Teşhis loglaması eklendi; sıradaki adım ikinci monitör bağlıyken (a) yalnız izleme, (b) tıklayarak deneme ve `screen.log`'daki `ekran teşhisi`/`tıklama` satırları.
- **2026-12-21 — Elle demo ve kapanış.** Kullanıcı Task 12 elle demosunun tamam olduğunu bildirdi ve merge'e onay verdi; ayrıntılı sonuç ve ölçüm (fps, gecikme, `rc_desktop.exe` CPU) verilmedi — ölçüm Faz 7'nin uçtan uca testine devredildi. Kabul ölçütleri bu bildirime göre işaretlendi.
- **Shizuku/ADB gelişmiş mod değerlendirmesi:** kazancı, onay penceresini atlamak ve daha güçlü giriş (`input` komutu) olabilir; ama Android 14+'te projeksiyon onayını kaldırıp kaldırmadığı belirsiz, her yeniden başlatmada PC'den ADB/kablosuz hata ayıklama kurulumu ister ve kullanıcı için ek bir uygulama (Shizuku) demektir. Otomatik onay (ADR-0031) + "açık tut" uzaktaki kilitli telefon senaryosunu zaten karşıladığı için **öneri: ertelemek**; ihtiyaç doğarsa ayrı ADR ile ele alınır. Karar kullanıcıda.
- **Açık konu — fare kayması (Faz 5):** PC kontrolünden sonra tıklamaların kayması teşhis aşamasında; ikinci monitörle (a) yalnız izleme, (b) tıklayarak deneme Faz 7'ye taşındı.

## Gözden Geçirme
