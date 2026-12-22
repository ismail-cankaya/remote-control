# Faz 8 — PC ↔ PC Kontrol

| | |
|---|---|
| **Branch** | `phase-8-pc-to-pc` |
| **Durum** | 🚧 Devam ediyor — ADR-0035 kabul edildi, plan yazıldı |
| **Projeler** | `desktop-app`, `packages/rc_ui`, `packages/rc_core`, `windows-agent`, `protocol` |

## Amaç
Masaüstü uygulamasından başka bir Windows PC'yi görmek ve kontrol etmek.

## Kabul Ölçütleri (faz sonu demo)
- [ ] Masaüstü kumandası başka bir PC'yi keşfedip eşleşiyor; panel ve dosyalar çalışıyor.
- [ ] Ekran izleyicide fare birebir aktarılıyor.
- [ ] İzleyici odaktayken tam klavye yakalama (Win, Alt+Tab, Alt+F4 vb.); "klavye yakalamayı bırak" kısayolu (sağ Ctrl).
- [ ] Tam ekran, üst çubuktan "Kilitle" ve izinle "Ctrl+Alt+Del gönder" (ADR-0035).

## Faz Başında Karara Bağlananlar
| Konu | Öneri | Durum |
|---|---|---|
| Klavye yakalama, bırakma kısayolu, imleç, yan düğmeler, tam ekran, kendine bağlanma | [ADR-0035](../adr/0035-pc-to-pc-keyboard-capture-and-pointer.md) | ✅ Kabul |

## Faz 7'den devralınanlar
- **Ölçüm:** fps, gecikme ve CPU kaydedilmedi; PC → PC demosunda ölçülür.
- **Fare kayması:** kök neden bulunmadı, yeniden görülmedi; teşhis loglaması yerinde. Tekrar ederse yeniden başlatmadan `screen.log` alınır.

# Faz 8 Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Masaüstü uygulaması başka bir Windows PC'yi sanal makine penceresi gibi kontrol eder: görüntüye tıklayınca klavye karşıya geçer, sağ Ctrl geri verir.

**Architecture:**
- **`desktop-app/windows/runner` (C++):** kendi iş parçacığında `WH_KEYBOARD_LL` kancası ve kenarlıksız tam ekran. Yutma kararı saf `KeyCaptureLogic` sınıfında, testli. Tuşlar `rc/desktop_shell` kanalıyla Dart'a ham scancode olarak gider.
- **`rc_ui`:** `DesktopShell` arayüzü (telefonda null), scancode → olay çevirisi ve ana tuş mantığı (`CaptureKeys`, saf Dart), ekran görünümünde yakalama durumu, üst çubuk, imleç.
- **`windows-agent`:** `screen.sendSas` ve izni, `SendInput` işareti, yan düğmeler, yönetim kanalında `deviceId`.

**Tech Stack:** mevcut paketler; yeni bağımlılık yok. Win32: `SetWindowsHookExW`, `SetWinEventHook`, `SetWindowPlacement`; `sas.dll` `SendSAS`.

**Spec:** [ADR-0035](../adr/0035-pc-to-pc-keyboard-capture-and-pointer.md), bu dosyanın Amaç ve Kabul Ölçütleri, [`protocol/README.md`](../../protocol/README.md) §5.3, §5.10, §10.

## Global Constraints
- Yakalama yalnız: hedef Windows, yayın canlı, pencere ön planda, görüntü alanı odakta.
- Ana tuş: tek başına **sağ Ctrl**; yedek `Ctrl+Alt+Shift+K`. İkisi de karşıya gönderilmez.
- Yakalamanın her bitişinde karşıya `releaseAll` gider.
- `SendInput` işareti: `0x52434931` (Go ve C++'ta aynı); işaretli tuş yakalanmaz ve gönderilmez.
- Ctrl+Alt+Del izni `allowSas`, varsayılan **kapalı**, yalnız kontrol edilen PC'den değişir.
- `button` olayına yalnız `back` ve `forward` eklenir; protokol sürümü artmaz.
- Telefon kumandasının ve Android hedefinin davranışı değişmez.
- Arayüz metinleri Türkçe, ARB'de. Her commit ilgili `code-overview.md` satırını ve bu dosyanın kutucuğunu içerir. Commit'lerde yapay zekâ etiketi yok; push yok.

## Review Focus
1. **Yakalamadan önce basılı tuş:** Ctrl basılıyken görüntüye tıklanırsa Ctrl'nin bırakılması yerelde kalmalı; yoksa yerel PC'de Ctrl takılır. (Task 5)
2. **Sağ Ctrl + fare:** sağ Ctrl basılıyken tıklama karşıda Ctrl+tık olmalı, yakalamayı bırakmamalı. (Task 4)
3. **Yönetici parolası penceresi:** açılmadan yakalama bitmeli; yoksa parola karşı PC'ye yazılır. (Task 7)
4. **Masaüstü değişimi (yerel UAC, Win+L):** tuş bırakma olayı görülmez; karşıda Win takılı kalmamalı. (Task 5, 7)
5. **Eski ajan (0.7.0):** `screen.sendSas` tanınmaz; düğme anlaşılır hata göstermeli, yayın sürmeli. (Task 8)

---

### Task 1: Ajan — yan düğmeler ve giriş işareti
**Files:** Modify `windows-agent/internal/screen/input/{event,inject_windows}.go`, `protocol/README.md` §10; Create `protocol/vectors/input/windows/button_back.json`; Test `input_test.go`, `inject_windows_test.go`

**Interfaces — Produces:** `button.b` ∈ `left|right|middle|back|forward`; `const InputMark uintptr = 0x52434931`

- [x] **Step 1:** Kırmızı testler: `TestParseSideButtons` (`{"t":"button","b":"back","down":true}` ve `forward` çözülür, `"b":"x1"` yok sayılır); `TestInputsCarryMark` (`mouse(mouseInput{})` ve `keybd(keybdInput{})` sonucunda `extra == InputMark`); `TestSideButtonFlags` (`buttonInput("back", true)` → flags `0x0080`, mouseData `1`; `("forward", false)` → `0x0100`, `2`).
- [x] **Step 2:** `go test ./internal/screen/input` → FAIL.
- [x] **Step 3:** `func buttonInput(b string, down bool) (mouseInput, bool)` ayrılır, `Button` onu kullanır; işaret `mouse()` ve `keybd()` içinde konur. Vektör `button.json` biçiminde, ayrı `windows/` klasöründedir: `agent-core` testi `vectors/input/*.json`'un tamamını geçerli sayar, Android ise `back`/`forward`'ı bilerek yok sayar. Go ve Dart testleri bu klasörü de okur; `protocol/vectors/README.md`'ye yazılır.
- [x] **Step 4:** `go test ./internal/screen/...` ve `agent-core` testleri → PASS (Android `back`/`forward`'ı yok sayar).
- [x] **Step 5:** Commit `feat(windows-agent): fare yan düğmeleri ve giriş işareti`

### Task 2: Ajan — Ctrl+Alt+Del, izin ve kimlik alanı
**Files:** Create `windows-agent/internal/sas/{sas.go,sas_windows.go,sas_test.go}`; Modify `internal/config/config.go`, `internal/screen/{manager,fake}.go`, `internal/server/{admin,screen}.go`, `internal/agent/{agent,screen}.go`, `internal/service/manage.go`, `protocol/README.md` §5.3 ve §5.10; Test: aynı paketlerin testleri

**Interfaces — Produces:**
- `sas.Policy` arayüzü: `Get() (uint32, error)`, `Set(uint32) error`; `sas.Apply(p Policy, allow, touched bool) (nowTouched bool, err error)`; `sas.Send() error`; `sas.RegistryPolicy{}`
- `config.Settings`: `AllowSas() bool`, `SetAllowSas(bool) error`, `SasTouched() bool`, `SetSasTouched(bool) error` (`config.json`: `allowSas`, `sasPolicyTouched`)
- `ManagerDeps.AllowSas func() bool`, `ManagerDeps.SendSas func() error`; `(*Manager).SendSas(owner Owner) error`; `screen.ErrSasNotAllowed`
- `screen.sendSas {}` → `{}`; izin yok → `permission_denied`, `data: {reason: "sas_not_allowed"}`; yayın sahibi değil → `not_streaming`
- `admin.settings.get/set` sonucu: `{elevationMethod, allowHiddenIndicator, allowSas, deviceId}`; `set` ayrıca `allowSas?: bool` alır

- [x] **Step 1:** Kırmızı testler. `sas.Apply` tablosu (ilke değeri, allow, touched → yeni değer, nowTouched): `(0,true,false→1,true)`, `(2,true,false→3,true)`, `(1,true,false→1,false)`, `(3,false,true→2,false)`, `(1,false,false→1,false)`. Yönetici: izin kapalı → `ErrSasNotAllowed` ve `SendSas` çağrılmaz; sahip değil → `ErrNotStreaming`; açık → bir kez çağrılır. Sunucu: hata eşlemesi; `admin.settings.get` `deviceId` ve `allowSas:false` döner; `set {allowSas:true}` kalıcı.
- [x] **Step 2:** `go test ./internal/sas ./internal/config ./internal/screen ./internal/server` → FAIL.
- [x] **Step 3:** Uygulama. İlke: `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System`, DWORD `SoftwareSASGeneration`; 1 biti "servisler". Yalnız bizim açtığımız bit kapatılır. `sas.Send` → `sas.dll` `SendSAS(FALSE)`. `agent.Run` gerçek serviste açılışta ayarı ilkeye uygular (`Options.HelperExe != ""`); ayar değişince de uygulanır, ilke yazılamazsa ayar geri alınır ve `internal` döner. `service.Uninstall` `touched` ise biti temizler; güncellemede yeni servis açılışta geri koyar. Sahte yönetici (`rc-testagent`) kayıt defterine dokunmaz.
- [x] **Step 4:** `go vet ./... && go test ./...` → PASS.
- [x] **Step 5:** Commit `feat(windows-agent): uzaktan Ctrl+Alt+Del, varsayılanı kapalı izin ve yönetim kanalında cihaz kimliği`

### Task 3: rc_core — yeni alanlar ve metot
**Files:** Modify `packages/rc_core/lib/src/client/{screen_client,screen_models,admin_client}.dart`; Test `test/client/{screen_client,admin_client}_test.dart`, `test/interop/interop_test.dart`

**Interfaces — Produces:** `ScreenClient.sendSas() → Future<void>`; `AgentSettings.allowSas` (bool, eksikse false), `AgentSettings.deviceId` (String?, eksikse null); `AdminClient.setAllowSas(bool) → Future<AgentSettings>`

- [x] **Step 1:** Kırmızı testler: istek adı `screen.sendSas`; eski ajan yanıtı (`allowSas`/`deviceId` yok) → `false`/`null`; `setAllowSas(true)` parametresi `{allowSas: true}`. Birlikte çalışma (Go ajanı): yayın sürerken `sendSas` → `RcRemoteException(reason: 'sas_not_allowed')`; yönetim kanalındaki `deviceId`, `device.info` ile aynı.
- [x] **Step 2–4:** FAIL → uygulama → `dart test` ve birlikte çalışma testleri PASS.
- [x] **Step 5:** Commit `feat(rc_core): screen.sendSas, allowSas ve deviceId`

### Task 4: rc_ui — scancode tablosu ve ana tuş mantığı
**Files:** Create `packages/rc_ui/lib/src/screen/input/{scan_codes,capture_keys}.dart`, `protocol/vectors/scan_codes.json`; Modify `input_event.dart` (`PcButton.back`, `PcButton.forward`), `screen_view_screen.dart` (`_buttons`: `kBackMouseButton`, `kForwardMouseButton`); Test `packages/rc_ui/test/capture_keys_test.dart`, `windows-agent/internal/screen/input/input_test.go`

**Interfaces — Produces:**
- Ham tuş kodu `int`: `scan | (ext ? 0x100 : 0)`; `const Map<int, String> kScanCodes` (kod → W3C)
- `class CaptureKeys { CaptureKeys({required void Function(InputEvent) send, required void Function() onRelease}); void key(int scan, bool down); void beforePointer(); void reset(); }`

- [x] **Step 1:** `scan_codes.json` (`{"KeyA": 30, "ControlRight": 285, …}`) Go'daki `Keys` tablosunun tamamıdır. Go testi `Keys`'i, Dart testi `kScanCodes`'u bu dosyayla iki yönlü karşılaştırır.
- [x] **Step 2:** `CaptureKeys` kırmızı testleri:
  - sağ Ctrl bas-bırak → hiçbir şey gönderilmez, `onRelease` 1 kez; basılı tutma tekrarı sonucu değiştirmez
  - sağ Ctrl + C → `ControlRight↓ KeyC↓ KeyC↑ ControlRight↑`, `onRelease` yok
  - sağ Ctrl basılı → `beforePointer()` → `ControlRight↓` gider; sonra bırakma → `ControlRight↑`, `onRelease` yok
  - `ControlLeft↓ AltLeft↓ ShiftLeft↓ KeyK↓` → `onRelease`, `KeyK` gönderilmez
  - tabloda olmayan kod → yok sayılır; `reset()` bekleyen sağ Ctrl'yi unutur
- [x] **Step 3:** FAIL → uygulama → `flutter test` ve `go test ./internal/screen/input` PASS. Fare yan düğmesi testi `screen_view_test.dart`'a: `buttons: kBackMouseButton` → `{'t':'button','b':'back','down':true}`.
- [x] **Step 4:** Commit `feat(rc_ui): scancode tablosu, sağ Ctrl ana tuşu ve fare yan düğmeleri`

### Task 5: desktop-app — klavye kancası (C++)
**Files:** Create `desktop-app/windows/runner/{key_capture_logic,keyboard_hook}.{h,cpp}`, `desktop-app/windows/runner/test/key_capture_logic_test.cpp`; Modify `runner/CMakeLists.txt`

**Interfaces — Produces:**
- `struct RawKey { uint32_t vk, scan; bool extended, up; uintptr_t extra; };`
- `struct KeyVerdict { bool swallow; bool forward; uint16_t code; bool down; };`
- `class KeyCaptureLogic { void Start(const std::vector<uint16_t>& codes); void Stop(); KeyVerdict OnKey(const RawKey&, bool our_window_foreground); };`
- `class KeyboardHook { bool Start(HWND window, std::vector<uint16_t> codes); void Stop(); };` Her iletilen tuş pencereye `WM_APP + 1` (`wparam` = kod, `lparam` = down), masaüstü değişimi `WM_APP + 2` olarak gelir.

- [x] **Step 1:** Kırmızı C++ testleri (`key_capture_logic_test`, `EXCLUDE_FROM_ALL`; hata varsa çıkış kodu 1):
  - etkin değil ya da ön planda değil → yutma yok, iletme yok
  - `extra == 0x52434931` → yutma yok, iletme yok
  - AltGr'nin sahte sol Ctrl'si (`scan 0x21D`) → yut, iletme
  - sağ Shift (`0x36`, extended) → kod `0x36`; Alt+PrintScreen (`0x54`) → kod `0x137`
  - listede olmayan kod (ses, Pause) → yutma yok, iletme yok
  - `Start`'tan önce basılmış tuşun bırakılması → yutma yok, iletme yok
  - yutulmuş tuşun bırakılması, pencere ön planda olmasa da → yut
- [x] **Step 2:** `cmake --build build/windows/x64 --config Release --target key_capture_logic_test` → derleme hatası/FAIL.
- [x] **Step 3:** Mantık ve kanca. Kanca iş parçacığı: `THREAD_PRIORITY_HIGHEST`, kendi mesaj döngüsü, `SetWindowsHookExW(WH_KEYBOARD_LL)` ve `SetWinEventHook(EVENT_SYSTEM_DESKTOPSWITCH)`. Kanca işlevi yalnız `OnKey` + `PostMessage` yapar. `Stop` iş parçacığını bekler; pencere kapanırken de çağrılır.
- [x] **Step 4:** Test hedefi PASS; `flutter build windows --release` ✅.
- [x] **Step 5:** Commit `feat(desktop-app): düşük seviyeli klavye kancası`

### Task 6: desktop-app — kanal ve gerçek tam ekran
**Files:** Create `desktop-app/lib/desktop_shell_windows.dart`, `packages/rc_ui/lib/src/screen/desktop_shell.dart`; Modify `runner/flutter_window.{h,cpp}`, `runner/win32_window.{h,cpp}`, `desktop-app/lib/app.dart`; Test `desktop-app/test/desktop_shell_windows_test.dart`

**Interfaces — Produces:**
- `abstract class DesktopShell { Future<bool> startCapture(Iterable<int> codes); Future<void> stopCapture(); Stream<({int code, bool down})> get keys; Stream<void> get deactivated; Future<void> setFullscreen(bool on); }`
- `final desktopShellProvider = Provider<DesktopShell?>((_) => null);` (`desktopOverrides` `WindowsDesktopShell` verir)
- Kanal `rc/desktop_shell`: Dart → yerel `startCapture {codes}` → bool, `stopCapture`, `setFullscreen {on}`; yerel → Dart `key {code, down}`, `deactivated`

- [x] **Step 1:** Kırmızı Dart testleri (sahte kanal): metot adları ve parametreler; gelen `key`/`deactivated` akışlara düşer; kanal hatasında `startCapture` → `false`.
- [x] **Step 2:** Uygulama. `deactivated`: `WM_ACTIVATE` (inactive) ve `WM_APP + 2`; ikisinde de yerel taraf önce kancayı durdurur. Tam ekran: `WINDOWPLACEMENT` ve stil saklanır, `WS_OVERLAPPEDWINDOW` kaldırılır, pencere bulunduğu monitörün `rcMonitor`'una yayılır; çıkışta ikisi geri yüklenir; art arda aynı çağrı etkisizdir.
- [x] **Step 3:** `flutter test`, `flutter analyze`, `flutter build windows --release` → PASS.
- [x] **Step 4:** Commit `feat(desktop-app): klavye yakalama kanalı ve kenarlıksız tam ekran`

### Task 7: rc_ui — ekran görünümünde yakalama ve imleç
**Files:** Modify `packages/rc_ui/lib/src/screen/screen_view_screen.dart`, ARB; Test `packages/rc_ui/test/screen_capture_test.dart` (sahte `DesktopShell`, `fakes.dart`)

**Interfaces — Consumes:** `CaptureKeys` (Task 4), `desktopShellProvider` (Task 6)

- [x] **Step 1:** Kırmızı testler:
  - yayın açılınca yakalama yok; görüntüye fareyle tıklayınca `startCapture(kScanCodes.keys)` ve tıklama yine gönderilir; tam ekrana geçince de başlar
  - yakalarken gelen `keys` olayı karşıya bir kez gider; aynı tuş Flutter'dan gelirse ikinci kez gönderilmez
  - sağ Ctrl, `deactivated`, odak kaybı, yayının kopması/durması → `stopCapture` ve `releaseAll`
  - yönetici parolası penceresi: `stopCapture` pencere görünmeden tamamlanır
  - `startCapture` `false` → "Klavye yakalanamadı; sistem kısayolları bu PC'de kalır" bildirimi, normal tuşlar eskisi gibi gider
  - görüntü alanı imleci: yakalarken `SystemMouseCursors.none`, bırakınca varsayılan
  - Android hedefinde ve `desktopShellProvider` null iken `startCapture` hiç çağrılmaz
- [x] **Step 2:** FAIL → uygulama. Fare düğmesi ve tekerlekten önce `beforePointer()` çağrılır.
- [x] **Step 3:** rc_ui, desktop-app ve mobile-app testleri ile `flutter analyze` → PASS.
- [x] **Step 4:** Commit `feat(rc_ui): görüntüye tıklayınca klavye yakalama, sağ Ctrl ile bırakma`

### Task 8: rc_ui — üst çubuk, tam ekran ve Ctrl+Alt+Del izni
**Files:** Create `packages/rc_ui/lib/src/screen/screen_top_bar.dart` (`_TopBar` buraya taşınır); Modify `screen_view_screen.dart`, `state/agent_session.dart` (`screenSendSas()`), `screens/error_text.dart`, `screens/this_device/{admin_gateway,this_device_screen}.dart` (`setAllowSas`), `desktop-app/lib/admin_gateway.dart`, `mobile-app` `ChannelAdminGateway`, sahte sınıflar, ARB; Test `screen_capture_test.dart`, `this_device_screen_test.dart`, `error_text_test.dart`

- [x] **Step 1:** Kırmızı testler:
  - `DesktopShell` varken ve hedef Windows iken: "Kilitle" → `lock()`, "Ctrl+Alt+Del gönder" → `screenSendSas()`, yakalama düğmesi/simgesi ve "Bırakmak için sağ Ctrl" ipucu (yalnız yakalarken); özel tuş çubuğu, dokunma kipi ve yazılım klavyesi düğmeleri yok
  - `sas_not_allowed` → "Karşı PC'de izin kapalı: Bu cihaz → Uzaktan Ctrl+Alt+Del"; `unknown_method` → "Karşı PC'deki sürüm bunu desteklemiyor"; yayın sürer
  - tam ekran `setFullscreen(true/false)` çağırır; görünüm kapanınca pencere eski haline döner
  - tam ekranda üst çubuk gizli; imleç üst 2 pikselde → görünür; çubuğun altına inince gizlenir
  - "Bu cihaz"da "Uzaktan Ctrl+Alt+Del'e izin ver" anahtarı kapalı başlar, kaydedilir, hatada eski haline döner
  - telefon (`DesktopShell` null): bugünkü çubuk ve menü düğmesi aynen
- [x] **Step 2:** FAIL → uygulama → üç uygulamanın testleri ve `flutter analyze` PASS.
- [x] **Step 3:** Commit `feat(rc_ui): PC kontrolü için üst çubuk, Ctrl+Alt+Del ve tam ekran davranışı`

### Task 9: Kendine bağlanmanın engellenmesi
**Files:** Modify `packages/rc_ui/lib/src/state/providers.dart`, `screen/screen_tab.dart`, ARB; Test `state_test.dart`, `screen_view_test.dart`

**Interfaces — Produces:** `final localDeviceIdProvider = FutureProvider<String?>` (`adminGatewayProvider` → `settings()?.deviceId`; hata → null)

- [x] **Step 1:** Kırmızı testler: yerel kimlikteki ajan `discoveredAgentsProvider`'da yok, diğerleri var; servis yoksa liste değişmez; önceden eşleşmiş kendi PC'sinde "Yayını başlat" kapalı ve "Bu PC'nin kendi ekranı kontrol edilemez" yazar.
- [x] **Step 2:** FAIL → uygulama → PASS. Commit `feat(rc_ui): PC kendini listelemez ve kendi ekranını kontrol edemez`

### Task 10: Kılavuz, sürüm ve doğrulama
- [x] **Step 1:** `docs/user-guide.md`: "Bir PC'den başka PC'yi kontrol" (iki PC'ye kurulum, eşleştirme, tıklayınca yakalama, sağ Ctrl, Ctrl+Alt+Del izni, Win+L ve Ctrl+Alt+Del'in yerelde kalması). Sürüm dört kaynakta `0.8.0`.
- [x] **Step 2:** Tam doğrulama: `go vet` + `go test ./...`, `agent-core`, rc_core + birlikte çalışma, rc_ui, desktop, mobile, `flutter analyze`, C++ test hedefi, `installer\build.ps1`, `flutter build apk --release`.
- [x] **Step 3:** Bağımsız inceleme (`main...phase-8-pc-to-pc`); bulgular testle düzeltilir. Commit `docs(phase-8): kılavuz, sürüm 0.8.0 ve doğrulama`

### Task 11: İki PC ile demo ve ölçüm (kullanıcıyla)
- [ ] **Step 1:** Kurulum paketi iki PC'ye kurulur; keşif, eşleştirme, panel, dosya (indirme/yükleme/sürdürme).
- [ ] **Step 2:** Ekran: tıklayınca yakalama; Win, Alt+Tab, Alt+F4, Ctrl+Esc, Ctrl+Shift+Esc karşıda; AltGr ile `@ # € { }`; sağ Ctrl ve `Ctrl+Alt+Shift+K`; yan düğmeler; tam ekran; Ctrl+Alt+Del (izin kapalı/açık); yerelde Win+L ve UAC sonrasında karşıda takılı tuş olmaması.
- [ ] **Step 3:** Ölçüm: fps, gecikme, iki PC'de CPU %; imleç gecikmesi rahatsız ediyorsa ayrı iş olarak yazılır. Fare kayması görülürse `screen.log` alınır.
- [ ] **Step 4:** Kapanış belgeleri; merge (`test`, sonra `main`) kullanıcı onayıyla, push GitHub erişimi dönünce kullanıcı onayıyla.

---

## İlerleme Notları

- **2026-12-22 — Faz başladı.** Faz 7 yerelde `test` ve `main`'e birleştirildi (push bekliyor); `phase-8-pc-to-pc` `main`'den açıldı. ADR-0035 önerildi; kullanıcının "sanal sistemdeki kontroller gibi" isteğiyle güncellendi ve kabul edildi. Ayrıntılı plan (11 görev) yazıldı.

- **2026-12-22 — Task 1–10 kod ve otomatik testleriyle tamam; Task 11 (iki PC ile demo) kullanıcıyı bekliyor.** Bağımsız inceleme: kritik bulgu yok; tam ekranda görüntü yokken çıkış yolu, dokunmatik yüzeyle kaydırma, yakalamayı başlatan Ctrl+tık ve Unicode metin girişi testle düzeltildi.
  - Gerçek makinede sınanmadı: klavye kancası, Win+L/UAC sonrası, `SendSAS` ve ilke, tam ekran.
  - Ertelenen küçük bulgular: `Ctrl+Alt+Shift+K` uzun basılı tutulursa karşıya `k` gidebilir; yakalarken imleç siyah kenarlarda kaybolur; yerel servis yanıt vermeden kendi PC'sinde "Yayını başlat" açık kalır.
  - Demoya eklenecek: tam ekrandayken karşıda UAC ve ağ kopması, dokunmatik yüzeyle kaydırma, farklı en-boy oranlı ekran.

- **2026-12-22 — Demo beklenmeden merge.** Kullanıcının isteğiyle `test` ve `main`'e birleştirilip push edildi (iş buluttan sürecek). Task 11 açık: iki PC ile demo ve ölçüm yapılmadı.

## Gözden Geçirme
