# Faz 2 — PC Kontrol Paneli

| | |
|---|---|
| **Branch** | `phase-2-pc-panel` |
| **Durum** | ✅ Tamamlandı — elle demo 2026-12-16; kullanıcı onayıyla `main`'e fast-forward merge edildi ve push edildi (`ecc898d`). |
| **Projeler** | `windows-agent`, `packages/rc_core`, `packages/rc_ui`, `mobile-app`, `desktop-app`, `protocol` |

## Amaç
Telefondan PC'nin güç, sistem bilgisi, işlemler ve ses kontrolü. Oturum yardımcısı (`rc-session`) ve servis ↔ yardımcı IPC ilk kez devreye girer.

## Kabul Ölçütleri (faz sonu demo)
- [x] Kapat / yeniden başlat (gecikme + iptal) / uyku / hazırda beklet / oturumu kapat telefondan çalışıyor; onay penceresiyle. _(otomatik testler + 2026-12-16 elle demo)_
- [x] Sistem bilgisi kartları (CPU, RAM, disk, ağ, çalışma süresi, pil). _(sysinfo testleri + gerçek ajana karşı interop + panel widget testleri)_
- [x] İşlem listesi, arama, sonlandırma. _(process testleri gerçek alt süreci sonlandırır; korumalar interop'ta; İşlemler sekmesi widget testleri)_
- [x] `rc-session` oturumda başlıyor, servisle named pipe üzerinden konuşuyor; kilitle, ses seviyesi, sessiz, medya tuşları çalışıyor. _(testler + 2026-12-16 elle demo; demoda bulunan sunucu denetimi hatası `4d487cd` ile düzeltildi)_
- [x] Oturum yokken `device.capabilities` ekran/ses/kilit için "oturum yok" bildiriyor, arayüz butonları buna göre davranıyor. _(server testleri, interop'ta `no_session`, panel widget testleri; canlı oturum geçişi elle demoda)_
- [x] **Telefondan yeniden başlatılan PC, oturum açılmadan tekrar erişilebilir.** _(2026-12-16 elle demo)_

## Faz Başında Karara Bağlanacaklar

| Konu | Öneri | Durum |
|---|---|---|
| Servis ↔ `rc-session` kanalı, hangi oturum, yeniden başlatma | [ADR-0020](../adr/0020-service-session-helper-ipc.md) | ✅ Kabul |
| Güç eylemleri, işlem sonlandırma kapsamı, yetenek bildirimi, sistem bilgisi kütüphanesi | [ADR-0021](../adr/0021-pc-control-actions.md) | ✅ Kabul — kullanıcı: tüm işlemler sonlandırılabilir (kritikler hariç); "zorla kapat" seçenek, varsayılan kapalı |
| Tepsi simgesi | Faz 5'e ertelenir ("ekran izleniyor" göstergesiyle birlikte anlamlı) | ✅ Faz 5'e ertelendi |
| Faz 1'den ertelenen küçük bulgular | Bu fazın dokunduğu yerlerde ele alınır: telefonda "Cihazı kaldır" onayı (Task 9), kumanda adı (Task 10). Diğerleri ertelenmiş kalır. | Öneri |

# Faz 2 Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Telefondan PC'yi kapatma/yeniden başlatma (gecikme + iptal)/uyku/hazırda bekletme/oturumu kapatma/kilitleme, sistem bilgisi, işlem listesi ve sonlandırma, ses ve medya tuşları; oturum gerektiren işler kullanıcı oturumundaki `rc-session` üzerinden.

**Architecture:** `rc-service` yeni modüller kazanır: `internal/power` (güç denetleyicisi, sahte işletim sistemi katmanıyla test edilir), `internal/sysinfo`, `internal/process`, `internal/ipc` (named pipe çerçevesi ve iki uçlu doğrulama), `internal/session` (etkin konsol oturumunu izler, `rc-session`'ı başlatır/yeniden başlatır). Kontrol sunucusu yeni metotları bu modüllere, oturum gerektirenleri IPC ile yardımcıya yönlendirir; `device.capabilities` ve `device.capabilitiesChanged` arayüzü yönlendirir. `rc-session` (`internal/helper`) kilit, Core Audio (küçük COM katmanı) ve medya tuşlarını uygular. Dart'ta `rc_core` tipli istemci API'si, `rc_ui` cihaz paneli (Genel / İşlemler sekmeleri) — panel her iki uygulamada da `DevicesScreen`'den açılır.

**Tech Stack:** Go: `golang.org/x/sys/windows` (WTS, `CreateProcessAsUser`, named pipe, `InitiateSystemShutdownExW` (son incelemede `InitiateShutdownW` yerine), `SetSuspendState`, `LockWorkStation`, `SendInput`, COM çağrıları), `github.com/shirou/gopsutil/v4` (CPU, bellek, disk, ağ, işlemler; saf Go). Dart/Flutter: mevcut yığın (`flutter_riverpod`), yeni bağımlılık yok.

**Spec:** [`docs/design/2026-12-10-remote-control-design.md`](../design/2026-12-10-remote-control-design.md) (§5.2 Windows ajanı, §5.3, §6 "Cihaz paneli") · ADR: [0005](../adr/0005-windows-agent-service-and-session-helper.md), [0020](../adr/0020-service-session-helper-ipc.md), [0021](../adr/0021-pc-control-actions.md) · Sözleşme: [`protocol/README.md`](../../protocol/README.md)

## Global Constraints

- Branch: `phase-2-pc-panel` (`main`'den). Commit: Conventional Commits, kapsam = proje. ⚠️ Hiçbir commit mesajında Claude / yapay zekâ etiketi yok. ⚠️ Push ve merge yalnız kullanıcı onayıyla.
- Her görevin commit'i: bu dosyada kutucuklar, dokunulan projenin `docs/code-overview.md`'si, protokol değiştiyse `protocol/README.md` ve vektörler güncel.
- ⚠️ **Testler PC'yi gerçekten kapatmaz, uyutmaz, kilitlemez, oturumu kapatmaz, medya tuşu göndermez:** bunlar yalnız sahte işletim sistemi katmanıyla test edilir; gerçek çağrılar yalnız elle demoda. Ses testi seviyeyi okur ve **aynı değeri** geri yazar. `rc-testagent` her zaman `power.DryRunOS` kullanır.
- Protokol sürümü `1` kalır (eklemeler geriye uyumlu). Yeni metotlar yalnız **eşleşmiş** bağlantıda; eşleşmemiş → `unauthorized`.
- Yetenek değerleri: `available` | `no_session` | `unsupported`. Yetenek adları: `power.shutdown`, `power.restart`, `power.sleep`, `power.hibernate`, `power.logoff`, `power.lock`, `system.info`, `process.list`, `process.kill`, `audio.volume`, `audio.media`.
- Güç: gecikme `0…600` sn (dışı `invalid_params`); Windows uyarı mesajı `Uzaktan Kontrol: <kumanda adı> tarafından <kapatma|yeniden başlatma> istendi`; uyku/hazırda bekletme yanıt gönderildikten **1 sn** sonra; bekleyen kapatma varken yeni kapatma/yeniden başlatma isteği öncekini değiştirir (önce iptal, sonra yeni).
- IPC: boru adı `\\.\pipe\rcontrol-session-<32 hex>`; tek örnek; DACL `D:P(A;;GA;;;SY)(A;;0x12008b;;;<kullanıcı SID>)` (kullanıcıya yalnız `FILE_GENERIC_READ|FILE_WRITE_DATA`); çerçeve = 4 bayt LE uzunluk + zarf, ≤ 1 048 576 bayt; servis → yardımcı çağrı zaman aşımı **5 sn**; yardımcı yeniden başlatma geri çekilmesi 1, 2, 4, 8, 16, 30 sn (60 sn ayakta → sıfırla); oturum yoklaması **5 sn** (olaylara ek güvence).
- Sistem bilgisi: kumanda `system.info`'yu panel görünürken **3 sn**'de bir sorar; ağ hızları iki örnek arasındaki farktan.
- İşlem sonlandırma reddi (`permission_denied`): PID 0, 4; `IsProcessCritical`; ajanın kendi süreçleri (`rc-service`, `rc-session`, `rc-testagent`). Bulunamayan PID → `invalid_params`.
- Arayüz metinleri Türkçe, yalnız `rc_ui` ARB üzerinden; Material importu `package:material_ui/material_ui.dart`.

## Review Focus

1. **Boru taklidi** — oturumdaki başka bir süreç boruya bağlanır veya servis yokken aynı adla sahte sunucu açar → servis bağlantıyı kapatır (PID uyuşmaz), yardımcı Session 0 dışındaki sunucuyu reddeder; boru adı başlatmadan önce oluşturulur. → Task 4 testleri.
2. **Oturum geçişleri** — istek sürerken oturum kapanır, yardımcı sürekli çöker, servis yeniden başlarken eski yardımcı çalışır durumda → istek `unavailable` ile biter (asılı kalmaz), geri çekilme uygulanır, eski yardımcı borusu kapanınca kendini kapatır. → Task 5, Task 6.
3. **Güç kenar durumları** — bekleyen kapatma varken ikinci istek, gerçekleşmiş/olmayan kapatmayı iptal, uyku isteğinin yanıtı uykudan önce ulaşır, hazırda bekletme kapalı → anlaşılır sonuç, yanlış durum yok. → Task 2, Task 7.
4. **İşlem sonlandırma** — çıkmış/yeniden kullanılmış PID, kritik işlem, erişim reddi → tipli hata (`invalid_params` / `permission_denied`), `internal` değil. → Task 3, Task 7.
5. **Panel açıkken bağlantı/oturum değişimi** — bağlantı koparsa, oturum kapanırsa (yetenek `no_session`), PC kapanırken → düğmeler asılı kalmaz, yetenekler güncellenir, Türkçe durum mesajı. → Task 9, Task 10.

---

### Task 1: Protokol — Faz 2 metotları, yetenekler ve IPC çerçevesi

**Files:**
- Modify: `protocol/README.md` (§5.2 `device.capabilities`, yeni §5.4 `power.*`, §5.5 `system.info`, §5.6 `process.*`, §5.7 `audio.*`, yeni §8 "Servis ↔ yardımcı IPC")
- Create: `protocol/vectors/valid/{capabilities_result,power_shutdown_request,power_state_result,system_info_result,process_list_result,audio_get_result,capabilities_changed_event}.json`, `protocol/vectors/invalid/` gerekmez (zarf kuralları değişmiyor)

**Interfaces — Produces (tüm sonraki görevler):**
- `device.capabilities {}` → `{ "capabilities": { "<ad>": "available|no_session|unsupported", … }, "session": { "active": bool, "user": string|null } }`; olay `device.capabilitiesChanged` aynı yük.
- `power.shutdown|power.restart { "delaySeconds": 0..600, "force": bool }` → `{ "scheduledAt": "<RFC3339 UTC>" }`; `power.cancel {}` → `{ "cancelled": bool }`; `power.state {}` → `{ "pending": null | { "action": "shutdown|restart", "at": "<RFC3339>" } }`; `power.sleep {}`, `power.hibernate {}`, `power.lock {}` → `{}`; `power.logoff { "force": bool }` → `{}`.
- `system.info {}` → `{ "hostname", "osVersion", "uptimeSeconds", "cpu": { "model", "cores", "percent" }, "memory": { "totalBytes", "usedBytes" }, "disks": [ { "mount", "label", "totalBytes", "freeBytes" } ], "network": [ { "name", "ipv4": [..], "rxBytesPerSec", "txBytesPerSec" } ], "battery": null | { "percent", "charging" }, "activeWindow": string|null }`.
- `process.list {}` → `{ "processes": [ { "pid", "name", "cpuPercent", "memoryBytes", "sessionId" } ] }`; `process.kill { "pid" }` → `{}`.
- `audio.get {}` → `{ "volume": 0..100, "muted": bool }`; `audio.set { "volume": 0..100 }` → aynı; `audio.mute { "muted": bool }` → aynı; `audio.mediaKey { "key": "playPause|next|previous|stop" }` → `{}`.
- IPC (yalnız boru): `session.info {}` → `{ "sessionId", "user", "activeWindow" }`, `session.lock {}`, `audio.*` aynı biçim.

- [x] **Adım 1:** README bölümlerini ve hata eşlemesini yaz (oturum yok → `unavailable`, korunan işlem → `permission_denied`, geçersiz gecikme/PID → `invalid_params`).
- [x] **Adım 2:** Vektörleri ekle; Go `go test ./internal/protocol` ve Dart `dart test test/protocol` → PASS (vektör koşucuları yeni dosyaları otomatik alır).
- [x] **Adım 3: Commit** — `docs(protocol): Faz 2 metotları, yetenekler ve servis-yardımcı IPC çerçevesi`

### Task 2: `windows-agent` — güç denetleyicisi

**Files:** Create `windows-agent/internal/power/{power.go,os_windows.go,dryrun.go,power_test.go}`

**Interfaces — Produces:**
- `type OS interface { Shutdown(restart bool, delay time.Duration, force bool, message string) error; Abort() error; Suspend(hibernate bool) error; Logoff(sessionID uint32, force bool) error; HibernateAvailable() bool }`; `WindowsOS{}` (SeShutdownPrivilege etkinleştirir; `InitiateShutdownW`, `AbortSystemShutdownW`, `SetSuspendState`, `WTSLogoffSession`), `DryRunOS{Log *slog.Logger}` (yalnız loglar).
- `func NewController(os OS, now func() time.Time, after func(time.Duration, func())) *Controller`; `Schedule(action Action, delay time.Duration, force bool, requester string) (time.Time, error)`; `Cancel() (bool, error)`; `State() *Pending`; `Suspend(hibernate bool) error` (1 sn sonra); `Logoff(sessionID uint32, force bool) error`; `ErrInvalidDelay`.

- [x] **Adım 1: Başarısız testler** (sahte OS + sahte saat): `TestScheduleRecordsPendingAndMessage` (mesaj `Uzaktan Kontrol: Telefon tarafından kapatma istendi`), `TestDelayOutOfRange` (−1, 601 → `ErrInvalidDelay`), `TestSecondScheduleReplacesPending` (Abort çağrılır), `TestCancelWithoutPending` (false, Abort çağrılmaz), `TestPendingClearsAfterDeadline`, `TestSuspendRunsAfterOneSecond` (`after` 1 sn ile çağrılır; hemen çağrılmaz), `TestForceFlagPassedThrough`.
- [x] **Adım 2:** `go test ./internal/power` → FAIL. **Adım 3:** Uygula. **Adım 4:** PASS, `go vet` temiz.
- [x] **Adım 5: Commit** — `feat(windows-agent): güç denetleyicisi (gecikmeli kapatma, iptal, uyku, oturumu kapatma)`

### Task 3: `windows-agent` — sistem bilgisi ve işlemler

**Files:** Create `windows-agent/internal/sysinfo/{sysinfo.go,battery_windows.go,sysinfo_test.go}`, `windows-agent/internal/process/{process.go,process_test.go}`; Modify `go.mod` (gopsutil v4)

**Interfaces — Produces:**
- `sysinfo.NewCollector(osVersion string) *Collector`; `(*Collector).Collect(ctx) (Info, error)` — `Info` JSON etiketleri Task 1 biçiminde; ağ hızları önceki çağrıya göre (ilk çağrıda 0); `activeWindow` bu katmanda boş (Task 7'de yardımcıdan doldurulur).
- `process.NewManager(protected []uint32) *Manager`; `List(ctx) ([]Info, error)` (CPU yüzdesi önceki listeye göre; önceki 10 sn'den eskiyse 250 ms arayla iki örnek); `Kill(pid uint32) error` — `ErrProtected`, `ErrNotFound`, `ErrAccessDenied`.

- [x] **Adım 1: Başarısız testler:** `TestCollectSaneValues` (çekirdek > 0, toplam bellek > kullanılan > 0, `C:` diski var, uptime > 0), `TestNetworkRatesFromSecondSample`, `TestListContainsSelf`, `TestKillChildProcess` (test kendi alt sürecini başlatır: `ping -n 60 127.0.0.1`, öldürür, çıktığını doğrular), `TestKillProtected` (kendi PID'i, 0, 4 → `ErrProtected`), `TestKillCriticalRefused` (`csrss.exe` → `ErrProtected` veya `ErrAccessDenied`, asla öldürülmez), `TestKillUnknownPID` (`ErrNotFound`).
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula (`IsProcessCritical` kernel32'den). **Adım 4:** PASS.
- [x] **Adım 5: Commit** — `feat(windows-agent): sistem bilgisi ve işlem listesi/sonlandırma`

### Task 4: `windows-agent` — servis ↔ yardımcı named pipe kanalı

**Files:** Create `windows-agent/internal/ipc/{pipe_windows.go,frame.go,server.go,client.go,ipc_test.go}`

**Interfaces — Produces:**
- `ipc.RandomName() string` (`\\.\pipe\rcontrol-session-<32 hex>`).
- `ipc.Listen(name string, user *windows.SID) (*Listener, error)` (`FILE_FLAG_FIRST_PIPE_INSTANCE`, DACL Global Constraints'teki gibi); `(*Listener).Accept(ctx, expectPID uint32) (*Conn, error)` — PID uymazsa bağlantıyı kapatıp `ErrPeerMismatch`; `(*Conn).Call(ctx, method string, params any) (json.RawMessage, error)` (5 sn, `*protocol.Error` döndürebilir); `Close()`; `Done() <-chan struct{}`.
- `ipc.Dial(name string, checkServer func(pid uint32) error) (*ClientConn, error)`; `ipc.ServerInSession0(pid uint32) error` (üretim denetimi); `(*ClientConn).Serve(ctx, h Handler) error`; `type Handler func(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error)`.

- [x] **Adım 1: Başarısız testler** (aynı süreçte gerçek boru): `TestRoundTrip`, `TestRejectsUnexpectedPID` (`expectPID` = 1 → `ErrPeerMismatch`, istemcinin bağlantısı kapanır), `TestFirstInstanceOnly` (aynı adla ikinci `Listen` hata), `TestPipeDACL` (SDDL'de `SY` ve verilen SID, başka ACE yok), `TestClientRejectsServerCheck` (`checkServer` hata → `Dial` hata), `TestCallTimeout` (yanıtsız işleyici → 5 sn yerine test için kısaltılmış süreyle zaman aşımı), `TestOversizeFrameRejected`, `TestCallFailsWhenPeerCloses` (bekleyen çağrı hemen hata), `TestRandomNameUnique`.
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** PASS (`-count=3`).
- [x] **Adım 5: Commit** — `feat(windows-agent): servis-yardımcı named pipe kanalı ve iki uçlu doğrulama`

### Task 5: `windows-agent` — oturum izleme ve yardımcı yaşam döngüsü

**Files:** Create `windows-agent/internal/session/{manager.go,platform_windows.go,manager_test.go}`; Modify `internal/service/service.go` (`AcceptSessionChange`, `Run(isDebug, log, worker, onSessionChange func())`), `internal/service/handler_test.go`

**Interfaces — Produces:**
- `type Platform interface { ConsoleSession() (id uint32, user *windows.SID, userName string, ok bool); Launch(sessionID uint32, exe string, args []string) (Process, error) }`; `type Process interface { PID() uint32; Wait() error; Kill() error }`; `WindowsPlatform{}` (`WTSGetActiveConsoleSessionId`, `WTSQueryUserToken`, `CreateEnvironmentBlock`, `CreateProcessAsUser`, masaüstü `winsta0\default`).
- `session.NewManager(p Platform, helperExe string, log *slog.Logger, clock Clock) *Manager`; `Run(ctx)`; `Notify()`; `Helper() Helper` (yoksa nil); `type Helper interface { Call(ctx, method string, params any) (json.RawMessage, error); SessionID() uint32; UserName() string }`; `Changes() <-chan struct{}` (yardımcı geldi/gitti).

- [x] **Adım 1: Başarısız testler** (sahte Platform + sahte saat + gerçek `ipc`; sahte "yardımcı" test içinde `ipc.Dial` ile bağlanır): `TestLaunchesHelperForConsoleUser`, `TestNoHelperWithoutUser`, `TestLogoffStopsHelperAndNotifies`, `TestCrashRestartsWithBackoff` (1, 2, 4 sn), `TestBackoffResetsAfterStableMinute`, `TestSessionSwitchReplacesHelper`, `TestCallDuringLogoffFailsFast` (bekleyen `Call` → hata, asılı kalmaz), `TestServiceForwardsSessionChange` (`handler` `svc.SessionChange` → `onSessionChange` çağrılır).
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** PASS (`-count=3`).
- [x] **Adım 5: Commit** — `feat(windows-agent): oturum izleme ve rc-session yaşam döngüsü`

### Task 6: `windows-agent` — `rc-session` yardımcısı (kilit, ses, medya tuşları)

**Files:** Create `windows-agent/internal/helper/{helper.go,coreaudio_windows.go,input_windows.go,window_windows.go,helper_test.go}`; Modify `cmd/rc-session/main.go`

**Interfaces — Produces:**
- `type Ops interface { Lock() error; Volume() (int, bool, error); SetVolume(int) error; SetMuted(bool) error; MediaKey(key string) error; ActiveWindow() string }`; `WindowsOps{}`; `helper.Handler(ops Ops, sessionID uint32, user string) ipc.Handler` (`session.info`, `session.lock`, `audio.get|set|mute|mediaKey`; geçersiz parametre → `invalid_params`).
- `rc-session --pipe <ad>`: `ipc.Dial(name, ipc.ServerInSession0)`; log `%LOCALAPPDATA%\RemoteControl\session.log`; boru kapanınca çıkar. Core Audio işlemleri COM için kilitli tek OS iş parçacığında.

- [x] **Adım 1: Başarısız testler:** `TestHandlerDispatch` (sahte Ops ile her metot), `TestVolumeRangeValidated` (−1, 101 → `invalid_params`), `TestMediaKeyMapping` (`playPause`→0xB3, `next`→0xB0, `previous`→0xB1, `stop`→0xB2; bilinmeyen → `invalid_params`; **SendInput çağrılmaz**), `TestCoreAudioReadWriteSameValue` (gerçek uç nokta yoksa `t.Skip`; okunan değer aynen yazılır, tekrar okunur), `TestHelperExitsWhenPipeCloses`.
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** PASS; `build.ps1` `rc-session.exe` üretir.
- [x] **Adım 5: Commit** — `feat(windows-agent): rc-session — kilit, ses ve medya tuşları`

### Task 7: `windows-agent` — kontrol sunucusuna bağlama, yetenekler, birleştirme

**Files:** Modify `internal/server/{control.go,conn.go,control_test.go,testutil_test.go}`, `internal/agent/{agent.go,agent_test.go}`, `cmd/rc-service/main.go`, `cmd/rc-testagent/main.go`; Create `internal/server/capabilities.go`

**Interfaces — Consumes:** Task 2–6. **Produces:** `ControlDeps` + `Power *power.Controller`, `SysInfo *sysinfo.Collector`, `Processes *process.Manager`, `Session SessionGateway` (`Helper() session.Helper`, `Changes() <-chan struct{}`, `Logoff(force bool) error`); `agent.Options` + `DryRunPower bool`, `HelperExe string` (boşsa oturum yöneticisi yok → `no_session`). `rc-testagent` her zaman `DryRunPower: true`.

- [x] **Adım 1: Başarısız testler:** `TestNewMethodsRequirePairing` (her yeni metot eşleşmemişte `unauthorized`), `TestCapabilitiesNoSession` (kilit/ses `no_session`, güç `available`, hazırda bekletme sahte OS'a göre), `TestCapabilitiesChangedEventOnHelperChange`, `TestShutdownScheduleAndState`, `TestShutdownInvalidDelay`, `TestKillProtectedIsPermissionDenied`, `TestAudioWithoutHelperUnavailable`, `TestAudioForwardedToHelper` (sahte yardımcı), `TestSystemInfoIncludesActiveWindowFromHelper`, `TestSleepRepliesBeforeSuspend`.
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula; servis `onSessionChange` → `Manager.Notify`. **Adım 4:** PASS; `build.ps1` exit 0.
- [x] **Adım 5: Commit** — `feat(windows-agent): güç, sistem bilgisi, işlem ve ses metotları; yetenek bildirimi`

### Task 8: `rc_core` — PC kontrol istemcisi

**Files:** Create `packages/rc_core/lib/src/client/pc_control.dart`, `lib/src/client/models.dart`, `test/client/pc_control_test.dart`; Modify `lib/rc_core.dart`, `test/interop/interop_test.dart`

**Interfaces — Produces:** `class Capabilities { Map<String, CapabilityState> states; bool sessionActive; String? user; CapabilityState of(String name); }`, `enum CapabilityState { available, noSession, unsupported }`; `SystemInfo`, `DiskInfo`, `NetInfo`, `BatteryInfo`, `ProcessInfo`, `AudioState`, `PowerPending`; `class PcControl { PcControl(RcConnection c); Future<Capabilities> capabilities(); Stream<Capabilities> get capabilityChanges; Future<DateTime> shutdown({int delaySeconds = 0, bool force = false}); Future<DateTime> restart({…}); Future<bool> cancelPower(); Future<PowerPending?> powerState(); Future<void> sleep(); Future<void> hibernate(); Future<void> logoff({bool force = false}); Future<void> lock(); Future<SystemInfo> systemInfo(); Future<List<ProcessInfo>> processes(); Future<void> killProcess(int pid); Future<AudioState> audio(); Future<AudioState> setVolume(int v); Future<AudioState> setMuted(bool m); Future<void> mediaKey(MediaKey k); }` — bilinmeyen yetenek değeri `unsupported` sayılır; eksik/yanlış tipli alan → `RcPairingException('protocol')` yerine yeni `RcProtocolMismatchException`.

- [x] **Adım 1: Başarısız testler** (sahte ajan): her metodun istek parametreleri ve yanıt ayrıştırması; `capabilityChanges` olay akışı; yanlış tipli yanıt → `RcProtocolMismatchException`. Birlikte çalışma testine: `rc-testagent` ile yetenekler (kilit/ses `no_session`), `systemInfo` gerçek değerler, `processes` `rc-testagent`'ı içerir, `shutdown(delaySeconds: 300)` → `powerState` bekleyen → `cancelPower` true (DryRun).
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** `dart test`, `dart test --tags interop --run-skipped`, `dart analyze` → PASS/temiz.
- [x] **Adım 5: Commit** — `feat(rc_core): PC kontrol istemcisi (güç, sistem bilgisi, işlemler, ses)`

### Task 9: `rc_ui` — cihaz paneli: Genel sekmesi

**Files:** Create `packages/rc_ui/lib/src/state/agent_session.dart`, `lib/src/screens/panel/{device_panel_screen.dart,general_tab.dart,power_section.dart,system_cards.dart,audio_section.dart}`, `test/panel_general_test.dart`; Modify `lib/src/state/{agent_gateway.dart,providers.dart}`, `lib/src/screens/{devices_screen.dart,error_text.dart}`, `lib/l10n/rc_tr.arb`, `test/fakes.dart`

**Interfaces — Produces:** `abstract class AgentSession { Future<Capabilities> capabilities(); Stream<Capabilities> get capabilityChanges; …PcControl metotları…; Future<void> close(); }`; `AgentGateway.open(PairedAgent a) → Future<AgentSession>`; `agentSessionProvider.family(deviceId)` (autoDispose; bağlantı panel açıkken kalıcı; kopunca hata durumu + "Yeniden bağlan"); `capabilitiesProvider.family`, `systemInfoProvider.family` (3 sn yoklama, yalnız sekme görünürken). `DevicesScreen` eşleşmiş cihaza dokununca `DevicePanelScreen` açar (`DeviceDetailScreen` panelin Genel sekmesindeki bilgi kartlarına katılır; hata görünümleri korunur).

- [x] **Adım 1: Başarısız widget testleri** (sahte oturum): `capabilities disable lock and audio when no session` (pasif + "Oturum açık değil" açıklaması), `shutdown asks confirmation with delay and force options` (`delaySeconds: 30`, `force: false` gönderilir), `pending shutdown shows banner and cancel calls cancelPower`, `sleep warns cannot wake remotely`, `volume slider sends setVolume on release`, `media keys call mediaKey`, `system cards show cpu, memory, disks, uptime, battery`, `polling stops when panel closed` (sahte saatle istek sayısı), `connection lost shows reconnect`, `unavailable during action shows Turkish message`, `remove device asks confirmation` (Faz 1 ertelenen bulgusu).
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula; ARB'ye metinler. **Adım 4:** `flutter test`, `flutter analyze` → PASS/temiz.
- [x] **Adım 5: Commit** — `feat(rc_ui): cihaz paneli — güç, sistem bilgisi ve ses`

### Task 10: `rc_ui` — İşlemler sekmesi ve uygulamalar

**Files:** Create `packages/rc_ui/lib/src/screens/panel/processes_tab.dart`, `test/panel_processes_test.dart`; Modify `device_panel_screen.dart`, `rc_tr.arb`, `lib/src/state/providers.dart` (`clientDescriptionProvider` kumanda adı: Cihazlar ekranı menüsünde "Bu cihazın adı" ile değiştirilir, güvenli depoda `rc.clientName.v1`; varsayılan Android'de "Telefonum", Windows'ta bilgisayar adı), `mobile-app/test/app_test.dart`, `desktop-app/test/app_test.dart`

**Interfaces — Produces:** `processesProvider.family` (açılışta + yenile düğmesi + sonlandırmadan sonra); sıralama CPU/RAM; arama ad içinde, büyük/küçük harf ve Türkçe `İ/ı` duyarsız.

- [x] **Adım 1: Başarısız widget testleri:** `process list sorted by cpu and searchable` (`chrome` araması `Chrome.exe`'yi bulur; `İ` ↔ `i`), `kill asks confirmation then calls killProcess and refreshes`, `protected process shows permission message`, `process tab hidden for non-windows agent` (yetenek `process.list` yoksa), `client name can be changed and is used in hello`, uygulama testleri: panel her iki uygulamada açılır.
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** `rc_ui`, `mobile-app`, `desktop-app` `flutter test` + `flutter analyze` → PASS/temiz; `flutter build apk --debug` → PASS.
- [x] **Adım 5: Commit** — `feat(rc_ui): işlemler sekmesi; panel uygulamalarda`

### Task 11: Uçtan uca demo ve faz kapanışı

- [x] **Adım 1:** Tüm doğrulamalar (Faz 1 listesi + yeni paketler); Geliştirici Modu açıksa `flutter build windows --debug`.
- [x] **Adım 2: Elle demo (kullanıcı — yönetici PowerShell, telefon aynı Wi-Fi'de):**
  1. `rc-service uninstall` → yeni derleme → `install`; oturum açıkken Görev Yöneticisi'nde `rc-session.exe` kullanıcı adınla çalışıyor.
  2. Telefonda panel: sistem kartları güncelleniyor; ses kaydırıcısı ve medya tuşları çalışıyor; "Kilitle" PC'yi kilitliyor.
  3. İşlemler: Not Defteri'ni bul, sonlandır; `csrss.exe` sonlandırma reddediliyor.
  4. "Yeniden başlat" (30 sn) → PC'de Windows uyarısı → telefondan "İptal et" → yeniden başlatma iptal.
  5. "Yeniden başlat" (Hemen) → PC açılınca **oturum açmadan** telefon panele bağlanıyor; kilit/ses "Oturum açık değil"; oturum açınca kendiliğinden etkinleşiyor.
  6. Uyku → telefonda uyarı; PC'yi elle uyandır → panel yeniden bağlanıyor.
  7. Oturumu kapat, Kapat (gerekirse hazırda beklet).
- [x] **Adım 3:** Etiket denetimi: `git log main..phase-2-pc-panel --format=%B | grep -ciE "claude|generated with|co-authored"` → `0`.
- [x] **Adım 4:** Kabul ölçütleri, ilerleme notları; `docs/README.md` Faz 2 = 👀.
- [x] **Adım 5:** Bağımsız tam branch gözden geçirmesi → Kritik/Önemli testle düzeltilir; küçükler kayda geçer.
- [x] **Adım 6: Commit** — `docs(phase-2): faz kapanışı, gözden geçirmeye hazır`. Merge/push yalnız kullanıcı onayıyla.

## İlerleme Notları

- 2026-12-11/12: 11 görev tek oturumda satır içi uygulandı (TDD, görev başına commit). Kararlar (ruling) ve gerekçeleri kullanıcı raporunda.
- Otomatik doğrulama: `build.ps1` (go vet + tüm Go testleri + derleme; `rc-service.exe`, `rc-session.exe`, `rc-testagent.exe`), gofmt temiz; `rc_core` 99 test + gerçek Go ajanına karşı 3 interop testi; `rc_ui` 45, `desktop-app` 10, `mobile-app` 4 widget testi; üç Flutter projesinde `flutter analyze` temiz; `flutter build apk --debug` başarılı.
- Son inceleme düzeltmelerinden sonra tümü yeniden çalıştırıldı: `build.ps1` 0 FAIL; interop 3/3; `rc_ui` 46, `desktop-app` 10, `mobile-app` 4.
- Hiçbir test PC'yi kapatmadı/uyutmadı/kilitlemedi; güç yolları `DryRunOS`, ses testi aynı değeri geri yazdı.
- 2026-12-15: Kod açıklamaları denetlendi; eksikler tamamlandı (`windows-agent` özeti Faz 2 kapsamı ve tam klasör haritası, `rc_core` `RpcChannel` ve vektör sayıları, `rc_ui` ortak panel parçaları, uygulamaların test/Kotlin dosyaları). Kod değişmedi.
- Kullanıcıda kalanlar: Geliştirici Modu kapalı olduğundan `flutter build windows --debug` çalıştırılmadı; yönetici PowerShell ile `rc-service uninstall` → `install` ve Adım 2 elle demosu.
- 2026-12-16: Geliştirici Modu açıldı → `flutter build windows --debug` başarılı (Faz 1'den beri bekleyen adım). `flutter build apk --debug` yeniden derlendi; servis kuruldu.
- 2026-12-16: Elle demoda `rc-session` her başlatmada çıkıyordu (`session.log`: "sunucu oturumu okunamadı: Erişim engellendi"): `ServerInSession0`, SYSTEM servis sürecini `ProcessIdToSessionId` ile sorguluyordu; standart kullanıcı bunu açamaz. Testler bunu yakalamadı (yalnız aynı süreçte, ret yolu denendi). Düzeltme: oturum `GetNamedPipeServerSessionId` ile borudan okunur (`ipc.ServerInfo`); yeni testler `TestDialReportsServerSessionFromPipe`, `TestServerInSession0UsesPipeSession`; `build.ps1` 0 FAIL → `4d487cd`. Servis yeniden başlatılınca demo tamamlandı; kullanıcı: "her şey tam gibi".
- 2026-12-16: Demoda İşlemler sekmesinden `explorer.exe` sonlandırıldı ve kullanıcı geri açamadı (yeniden başlatıldı). Kritik değil, beklenen davranış; ama bkz. Gözden Geçirme — kabuk süreçleri için uyarı önerisi.
- Ağ notu: PC'nin Wi-Fi profili "Ortak" idi; güvenlik duvarı kuralı yalnız "Özel" profilde açık olduğundan telefonun bağlanması için profil Özel yapılmalı (`development-setup.md`'de zaten yazılı).

## Gözden Geçirme

- **Son tam branch incelemesi (Opus, bağımsız):** Kritik 1, Önemli 2 — hepsi önce kırmızı testle düzeltildi (`fix(phase-2): son inceleme bulguları…`):
  1. **Kritik:** Kapatma/yeniden başlatma `InitiateShutdownW` ile yapılıyordu; Microsoft belgesine göre gecikmeli (30 sn/1 dk/5 dk) ve "zorla kapat" kapalı istekler servis (SYSTEM) olarak reddedilirdi → `InitiateSystemShutdownExW` ([ADR-0021](../adr/0021-pc-control-actions.md) değişiklik notu). Gerçek çağrı elle demoda (Adım 2.4) doğrulanmalı.
  2. **Önemli:** Liste eskiyken PID başka bir işleme geçmişse yanlış işlem sonlandırılabilirdi → `process.kill` isteğe bağlı `name`; uyuşmazsa `invalid_params` ("İşlem değişti; listeyi yenileyin").
  3. **Önemli:** Bekleyen kapatmanın iptali başarısız olunca ardından "İptal edilecek kapatma yok" görünüyordu → yalnız hata mesajı.
- Ertelenen küçük bulgular (10) kullanıcı raporunda listelendi; sonraki fazlarda ele alınabilir. ⚠️ Liste depoda yok (Faz 1'in 11 bulgusu da); kullanıcı paylaşınca buraya yazılıp fazlara dağıtılacak.
- **Elle demo (2026-12-16, kullanıcı):** Kabul ölçütlerinin tamamı sağlandı. Demo bulguları:
  1. **Düzeltildi:** `rc-session` sunucu denetimi SYSTEM sürecini açamıyordu → oturum borudan (`4d487cd`). Ders: güvenlik denetimleri gerçek yetki sınırında (standart kullanıcı ↔ SYSTEM) en az bir kez elle denenmeli; otomatik test aynı süreç içinde bu farkı göremez.
  2. **Öneri (sonraki faz):** `explorer.exe`, `dwm.exe` gibi kabuk süreçleri sonlandırılmadan önce ek uyarı ("Masaüstü ve görev çubuğu kapanır") — kritik listesinde değiller, sonlandırma reddedilmemeli ama kullanıcı uyarılmalı. Faz 3 veya Faz 7 havuzu.
