# Faz 5 — PC Ekran Yayını + Kontrol

| | |
|---|---|
| **Branch** | `phase-5-pc-screen` |
| **Durum** | ✅ Tamamlandı — elle testler 2026-12-18 (kullanıcı: "Testleri yaptım çalışıyor"); tam ekran ve ADR-0029 eklendi; kullanıcı onayıyla `test`, sonra `main`'e merge edildi ve push edildi. |
| **Projeler** | `windows-agent` (`rc-session`), `mobile-app`, `packages/rc_core`, `packages/rc_ui`, `protocol` |

## Amaç
PC ekranını telefonda canlı görmek ve fare/klavye ile kontrol etmek.

## Kabul Ölçütleri (faz sonu demo)
- [x] `rc-session`: ekran yakalama → H.264 (donanım, yazılım yedeği) → WebRTC; sinyalleşme servis üzerinden.
- [x] Monitör seçimi; kalite seçimi; FPS/gecikme göstergesi.
- [x] DataChannel üzerinden fare (doğrudan + touchpad modları) ve klavye (özel tuş çubuğu dahil).
- [x] Yayın sırasında PC'de "ekran izleniyor" göstergesi.
- [ ] LAN'da ~30 fps, < 150 ms gecikme hedefi ölçüldü ve not edildi. — Kullanıcı elle testte çalıştığını doğruladı; sayısal değer kaydedilmedi (istatistik katmanından okunup sonra eklenebilir).
- [x] Giriş eşleme katmanı `rc_ui`'de kontrol eden × kontrol edilen çiftine göre (Faz 8'e hazır).

## Faz Başında Karara Bağlanacaklar
| Konu | Öneri | Durum |
|---|---|---|
| Yakalama/kodlama: FFmpeg alt süreci (`ddagrab` + NVENC/QSV/AMF/MF, LGPL) mi native mi; WebRTC (pion) servis tarafında, kodlanmış akış medya pipe'ıyla; `screen.*` sinyalleşme, giriş DataChannel'ı | [ADR-0027](../adr/0027-pc-screen-capture-and-encoding.md) | ✅ Kabul |
| Yüksek bütünlüklü pencereler (UIPI), UAC ve kilit ekranı: yayın sırasında SYSTEM belirteçli ekran yardımcısı kullanıcı oturumunda; yönetici kontrolü gerektiğinde Windows parolası veya PC'de onayla (yöntem önceden seçilir) | [ADR-0028](../adr/0028-secure-desktop-and-uipi.md) | ✅ Kabul |

# Faz 5 Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** PC ekranı telefonda canlı görünür ve fare/klavyeyle kontrol edilir.
- Ekran yayını servisten WebRTC ile gelir.
- Monitör ve kalite seçilebilir; FPS ve gecikme gösterilir.
- Dokunma doğrudan ya da touchpad kipinde fareye dönüşür; klavye ve özel tuş çubuğu vardır.
- PC'de "ekran izleniyor" göstergesi çıkar.
- UAC sorusu, kilit ekranı ve yönetici pencereleri gerektiğinde onayla (Windows parolası veya PC'de onay) kontrol edilir.

**Architecture:**
- **Servis (`rc-service`):**
  - `screen.*` sinyalleşmesini yönetir; WebRTC uç noktasıdır (pion).
  - Yayın başında ekran yardımcısını kullanıcı oturumunda SYSTEM belirteciyle başlatır (`rc-session --screen`), yayın bitince kapatır.
  - Yardımcıyla iki SYSTEM'e özel boru kullanır: kontrol (mevcut IPC çerçevesi) ve medya (H.264 baytları + yardımcı olayları).
  - DataChannel'dan gelen girişi kontrol borusundan bildirim olarak iletir.
- **Ekran yardımcısı (`rc-session --screen`):**
  - FFmpeg'i (`ddagrab` + kodlayıcı sırası) giriş masaüstünde çalıştırır; masaüstü değişince yeniden başlatır.
  - `SendInput` ile girişi uygular.
  - Yönetici kontrolü onaylanmadıysa güvenli masaüstü görüntüsünü ve yükseltilmiş pencerelere girişi keser.
- **Kullanıcı yardımcısı (mevcut `rc-session`):** "ekran izleniyor" göstergesini ve "PC'de onay" penceresini gösterir.
- **Kumanda tarafı:**
  - `rc_core` `ScreenClient` yalnız sinyalleşmeyi yapar.
  - `rc_ui` WebRTC'yi `ScreenPeer` arayüzünün arkasında `flutter_webrtc` ile kurar.
  - Giriş eşleme katmanı saf Dart'tır; kontrol eden × kontrol edilen çiftine göre seçilir.

**Tech Stack:**
- Go 1.27; `github.com/pion/webrtc/v4` (sürüm Task 2'de en son kararlı sürüme sabitlenir ve deftere yazılır).
- FFmpeg LGPL win64 derlemesi (BtbN), `ddagrab`, `h264_nvenc` / `h264_qsv` / `h264_amf` / `h264_mf`. Sürüm ve SHA-256 Task 2'de `build.ps1`'de sabitlenir.
- Windows API: `DuplicateTokenEx`, `SetTokenInformation`, `CreateProcessAsUser`, `OpenInputDesktop`, `SetThreadDesktop`, `SendInput`, `LogonUserW`, `MessageBoxTimeoutW`, `GetTokenInformation(TokenIntegrityLevel)`.
- Dart/Flutter: `flutter_webrtc` (sürüm Task 12'de sabitlenir), mevcut paketler.

**Spec:**
- Bu dosyanın Amaç ve Kabul Ölçütleri bölümleri.
- ADR: [0005](../adr/0005-windows-agent-service-and-session-helper.md), [0010](../adr/0010-webrtc-for-screen-and-input.md), [0020](../adr/0020-service-session-helper-ipc.md), [0027](../adr/0027-pc-screen-capture-and-encoding.md), [0028](../adr/0028-secure-desktop-and-uipi.md).
- Sözleşme: [`protocol/README.md`](../../protocol/README.md).

## Global Constraints

- **Branch:** `phase-5-pc-screen`. Merge sırası: faz dalı → `test` → `main`; her biri ve push yalnız kullanıcı onayıyla.
- **Commit:** Conventional Commits; kapsam = proje (`feat(windows-agent): …`, `feat(rc_ui): …`).
  - ⚠️ Hiçbir commit mesajında yapay zekâ / asistan imzası, `Co-Authored-By` veya "Generated with" yok.
- **Her görevin commit'iyle güncellenenler:**
  - bu dosyadaki kutucuklar;
  - dokunulan projenin `docs/code-overview.md`'si (değişiklik günlüğü satırıyla);
  - protokol değiştiyse `protocol/README.md` ve vektörler.
- **Protokol:** sürüm `1` kalır.
  - Yeni yetenekler: `screen.view`, `screen.control`. Konsol oturumu varsa ve `ffmpeg.exe` bulunursa `available`; FFmpeg yoksa `unsupported`. Android ajanı ikisini de `unsupported` bildirir.
  - Kullanıcı oturumu açık değilken (oturum açma ekranı) yayın çalışır; güvenli masaüstü kuralı geçerlidir.
- **Yayın kuralları:**
  - Aynı anda en fazla bir yayın vardır; ikinci `screen.start` → `unavailable` (`data.reason: "busy"`).
  - 30 fps sabit; GOP 30 kare (1 sn); B-kare yok.
  - Kalite → bit hızı: `low` 2, `medium` 4, `high` 8 Mbit/sn; varsayılan `medium`. Çözünürlük monitörün kendisi.
  - Fare imleci görüntüye çizilir (`draw_mouse=1`).
- **WebRTC:**
  - Ajan teklif (offer) verir. Trickle yoktur: her iki taraf aday toplamayı bitirip (en çok 2 sn) SDP'yi tek seferde gönderir.
  - Yalnız UDP4 yerel adaylar; STUN/TURN yok. pion mDNS adaylarını yalnız sorgular (`QueryOnly`).
  - Video tek H.264 izi (`profile-level-id=42e01f`, `packetization-mode=1`).
  - Giriş DataChannel'ı `input`: sıralı ve güvenilir.
  - ICE `disconnected` 10 sn sürerse ya da `failed`/`closed` olursa yayın durur.
  - Yayını açan kumandanın kontrol bağlantısı kapanınca yayın durur.
- **Güvenlik duvarı:** `rc-service.exe` için UDP gelen kuralı (Özel profil, program bazlı), TCP kuralının yanında.
- **Yönetici kontrolü (ADR-0028):**
  - Yöntem `password` | `prompt`, varsayılan `password`; `config.json` alanı `elevationMethod`; yalnız `admin.settings.*` ile değişir.
  - Onay yalnız gerektiğinde istenir: güvenli masaüstü ya da yükseltilmiş ön plan penceresi.
  - Onay o yayın boyunca geçerlidir; yayın bitince düşer.
  - Parola: `LogonUserW(LOGON32_LOGON_INTERACTIVE)` ile etkin oturumun `DOMAIN\kullanıcı`'sı için doğrulanır. Parola saklanmaz, günlüğe yazılmaz, hata mesajında yer almaz. 5 hatalı denemede o yayında 5 dakika kilit uygulanır.
  - PC'de onay: kullanıcı yardımcısında `MessageBoxTimeoutW`, 60 sn; kullanıcı oturumu yoksa `unavailable` (`data.reason: "no_session"`).
- **Gösterge:** yayın süresince kullanıcı masaüstünde, ekranın üst ortasında, en üstte duran küçük bir pencere: "Ekran izleniyor · <kumanda adı>". Yalnız gösterir, düğmesi yoktur.
- **Testler:**
  - ⚠️ Otomatik testler gerçek `SendInput`, gerçek `LogonUserW` (gerçek parolayla), gerçek kilit/oturum işlemi ve gerçek SYSTEM süreci başlatması yapmaz; hepsi arayüz arkasında, sahtelerle.
  - Gerçek FFmpeg yalnız Task 2'nin `-tags spike` testinde ve elle demoda çalışır; ekranı yalnız okur.
- **Metinler:** arayüz metinleri Türkçe ve yalnız `rc_ui` ARB (`rc_tr.arb`) üzerinden; PC'deki gösterge ve onay penceresi metinleri Go'da Türkçe sabitler.
- **Komutlar:**
  - Go: `cd windows-agent && go test ./...`, `powershell -File scripts/build.ps1`.
  - Dart: Faz 4'teki gibi (`dart test`, `flutter test`, `flutter analyze`, birlikte çalışma `--tags interop`).

- **ADR-0027'den plan sapmaları** (ADR'nin amacı değişmez):
  - Trickle yok, bu yüzden `screen.candidate` metodu da yok: LAN'da aday toplama 2 sn'yi geçmez ve tek seferlik SDP daha basittir.
  - `screen.keyframe` yok: FFmpeg çalışırken anahtar kare isteği alamaz. Bunun yerine GOP 1 sn (ADR'de 2 sn); kayıp sonrası toparlanma en çok 1 sn.
  - Yayın sürerken monitör/kalite değişimi için `screen.configure` eklendi.

## Review Focus

1. **Masaüstü değişimi yayın ortasında** (→ Task 6). UAC sorusu açılır/kapanır, PC kilitlenir/açılır, Ctrl+Alt+Del ekranı gelir:
   - görüntü 2 sn içinde yeniden akar;
   - onaysızken güvenli masaüstü görüntüsü gitmez, kumandaya `screen.elevationRequired` gelir;
   - geride FFmpeg süreci kalmaz.
2. **Yayının ani bitişi** (→ Task 8). Kumanda uygulaması kapanır, Wi-Fi düşer ya da telefon kilitlenir:
   - ekran yardımcısı ve FFmpeg en geç 15 sn içinde biter;
   - gösterge kaybolur;
   - yeni yayın "busy" almaz.
3. **Basılı kalan tuşlar** (→ Task 5, Task 6). Yayın Ctrl, Shift ya da sol tuş basılıyken biterse ya da kopar: bütün basılı tuş ve düğmeler bırakılır; PC'de Ctrl takılı kalmaz.
4. **Çoklu monitör ve ölçekleme** (→ Task 5). Birincil monitörün solunda (negatif koordinat) duran ya da %150 ölçekli ikinci monitörde normalize (0–1) konum doğru piksele gider; dokunulan yer tıklanır.
5. **Oturum değişimi yayın ortasında** (→ Task 8). Kullanıcı değiştirme, oturum kapatma, RDP:
   - yayın `screen.stopped {reason: "session_change"}` ile biter;
   - yeni oturumda yeni yayın çalışır;
   - eski oturumda SYSTEM süreci kalmaz.

---

### Task 1: Protokol — ekran yayını, giriş ve ayarlar

**Files:**
- Modify `protocol/README.md`:
  - §5 tablosuna `screen.*`;
  - §5.2: `screen.view`, `screen.control`;
  - §5.3: `admin.settings.get` / `admin.settings.set`;
  - yeni §5.10 `screen.*`;
  - §8: ekran yardımcısı borusu ve medya borusu;
  - yeni §10: giriş DataChannel mesajları.
- Create `protocol/vectors/valid/{screen_monitors_result,screen_start_request,screen_start_result,screen_elevate_request,screen_stopped_event,screen_elevation_required_event,screen_desktop_changed_event,admin_settings_result}.json` ve `protocol/vectors/input/{move,button,wheel,key,text}.json` + `protocol/vectors/input/invalid/*.json`.
- Modify Dart `pc_models.dart`: `Cap.screenView`, `Cap.screenControl`. Go `internal/protocol`: yalnız vektör testleri.

**Interfaces — Produces:**
- **Kumanda → ajan:**
  - `screen.monitors {}` → `{monitors: [{index, name, x, y, width, height, primary}]}`. `index` FFmpeg `output_idx` ile aynıdır; koordinatlar sanal masaüstü pikseli.
  - `screen.start {monitor: int, quality: "low"|"medium"|"high"}` → `{sdp, encoder, width, height, fps}`. `sdp` = ajanın teklifi, adaylar içinde; `encoder` = seçilen FFmpeg kodlayıcısı.
  - `screen.answer {sdp}` → `{}`.
  - `screen.configure {monitor?, quality?}` → `{encoder, width, height}`. Yayın sürerken monitör ya da kalite değişir; aynı iz kullanılır.
  - `screen.elevate {password?: string}` → `{}`. Hatalar:
    - `permission_denied`: `data.reason` `bad_password` (+ `remainingAttempts`) | `rejected` | `timeout`;
    - `unavailable`: `data.reason` `locked_out` (+ `retryAfter` sn) | `no_session` | `not_streaming`;
    - `invalid_params`: yöntem `password` iken parola yok.
  - `screen.stop {}` → `{}`.
- **Ajan → kumanda olayları:**
  - `screen.stopped {reason: "client"|"connection"|"ice"|"session_change"|"helper_exit"|"error"}`;
  - `screen.desktopChanged {secure: bool}`;
  - `screen.elevationRequired {reason: "secure_desktop"|"elevated_window", method: "password"|"prompt"}`;
  - `screen.elevated {}` (onay verildi).
- **Admin:** `admin.settings.get {}` → `{elevationMethod}`; `admin.settings.set {elevationMethod: "password"|"prompt"}` → `{elevationMethod}`.
- **Giriş DataChannel (§10)** — metin mesajı, tek JSON nesnesi, ≤ 4 KiB:
  - `{"t":"move","x":0..1,"y":0..1}` — monitör içinde normalize konum;
  - `{"t":"button","b":"left"|"right"|"middle","down":bool}`;
  - `{"t":"wheel","dx":int,"dy":int}` — 120 = bir çentik, pozitif `dy` yukarı;
  - `{"t":"key","code":"<W3C KeyboardEvent.code>","down":bool}`;
  - `{"t":"text","s":"<≤ 64 karakter>"}` — Unicode olarak yazılır;
  - `{"t":"releaseAll"}`.
  - Kurallar: aralık dışı `x`/`y` sıkıştırılır; tanınmayan `t`, `b` ya da `code`, bozuk JSON ve sınır aşımı sessizce yok sayılır; bağlantı kapanmaz.
- **IPC §8 ek:**
  - **Ekran yardımcısı borusu** `\\.\pipe\rcontrol-screen-<32 hex>`, DACL `D:P(A;;GA;;;SY)`.
    - Servis → yardımcı istekleri: `screen.monitors`, `screen.configure {monitor, quality}` → `{encoder, width, height}`, `screen.setApproved {approved}`.
    - Bildirimler (`id`'siz, yanıtsız): `screen.input {<§10 olayı>}`.
  - **Medya borusu** `\\.\pipe\rcontrol-screen-media-<32 hex>`, aynı DACL. Çerçeve: 1 bayt tür + 4 bayt LE uzunluk + yük (≤ 1 MiB).
    - `0x01`: H.264 Annex-B baytları (sıralı, NAL sınırı gözetilmez);
    - `0x02`: yardımcı olayı JSON `{event, data}` — `desktopChanged {secure}`, `elevationRequired {reason}`, `encoderFailed {encoder, message}`.
  - **Kullanıcı yardımcısına:** `screen.indicator {active, viewer}` → `{}`; `screen.confirm {viewer}` → `{approved}` (en çok 60 sn).

- [x] **Adım 1:** README bölümlerini ve vektörleri yaz.
- [x] **Adım 2: Başarısız testler** → FAIL:
  - Dart vektör testi yeni `valid/` dosyalarını okur;
  - `Capabilities` `screen.view` ve `screen.control`'ü ayrıştırır;
  - Go `TestVectorsDecode` yeni dosyaları okur.
- [x] **Adım 3:** Uygula.
- [x] **Adım 4:** `go test ./internal/protocol` ve `dart test test/protocol test/client` → PASS.
- [x] **Adım 5: Commit** — `docs(protocol): Faz 5 ekran yayını, giriş ve yönetici kontrolü`; `feat(rc_core)` ayrı commit.

### Task 2: Sivri uç — FFmpeg ve pion bu PC'de, sürümler sabitlenir

**Files:**
- Modify `windows-agent/scripts/build.ps1`: FFmpeg LGPL zip'ini indirip SHA-256 ile doğrular ve `bin/ffmpeg.exe`'ye açar; dosya zaten varsa indirmez.
- Modify `windows-agent/go.mod`: `github.com/pion/webrtc/v4`.
- Create `windows-agent/internal/screen/spike_test.go` (`//go:build spike`).
- Modify `windows-agent/docs/code-overview.md`.

**Interfaces — Produces:** deftere yazılan değerler:
- FFmpeg sürümü, URL ve SHA-256;
- pion sürümü;
- bu PC'de açılan kodlayıcılar;
- her kodlayıcı için çalışan tam komut satırı;
- 1080p'de kodlama gecikmesi (yakalamadan ilk NAL'a, ms).

Başlangıç komutu (Task 3'teki `Args`'ın temeli):

```
ffmpeg -hide_banner -loglevel error -f lavfi -i ddagrab=output_idx=<N>:framerate=30:draw_mouse=1
  <kodlayıcıya göre filtre/kodlayıcı seçenekleri> -bf 0 -g 30 -b:v <bit hızı> -maxrate <bit hızı> -bufsize <bit hızı/2>
  -f h264 -
```

Kodlayıcıya göre başlangıç değerleri (sivri uçta doğrulanır, düzeltilen hali deftere yazılır):
- `h264_nvenc -preset p1 -tune ull -zerolatency 1 -rc cbr`;
- `h264_qsv` için `-vf hwmap=derive_device=qsv,format=qsv` + `-preset veryfast -low_power 1`;
- `h264_amf -usage ultralowlatency -rc cbr`;
- `h264_mf` için `-vf hwdownload,format=bgra,format=nv12` + `-hw_encoding 0 -scenario display_remoting -rate_control cbr`.

- [ ] **Adım 1:** `build.ps1` FFmpeg indirmesini ekle; çalıştır; `bin/ffmpeg.exe -version` çıktısını kontrol et.
- [ ] **Adım 2:** `go test -tags spike ./internal/screen -run TestSpikeFFmpeg -v`:
  - her kodlayıcıyla 3 sn yakalama; ilk Annex-B start code'a kadar geçen süre ve 3 sn'deki NAL sayısı yazılır;
  - açılmayan kodlayıcı "yok" olarak yazılır.
- [ ] **Adım 3:** `TestSpikePion`: iki pion ucu aynı süreçte; H.264 izi + `input` DataChannel'ı; Adım 2'nin çıktısını örnek olarak gönder; karşı uçta RTP paketlerinin ve bir DataChannel mesajının geldiği görülür.
- [ ] **Adım 4:** Sonuçları ve sabitlenen sürümleri deftere ve `code-overview.md`'ye yaz. Hiçbir kodlayıcı açılmıyorsa dur ve kullanıcıya sor.
- [ ] **Adım 5: Commit** — `build(windows-agent): FFmpeg LGPL ve pion; ekran sivri ucu`.

### Task 3: FFmpeg yakalayıcı — komut, kodlayıcı sırası, süreç

**Files:**
- Create `windows-agent/internal/screen/capture/{args.go,runner.go,runner_test.go,args_test.go}`.

**Interfaces — Produces:**
- `type Quality string` (`"low"|"medium"|"high"`); `func Bitrate(q Quality) int` → 2 000 000 / 4 000 000 / 8 000 000.
- `var EncoderOrder = []string{"h264_nvenc","h264_qsv","h264_amf","h264_mf"}`.
- `func Args(encoder string, monitor int, q Quality) []string` — Task 2'deki doğrulanmış komut satırı.
- `type Starter func(ctx context.Context, exe string, args []string, desktop string) (Proc, error)`. `desktop` boşsa `winsta0\default`. `Proc` arayüzü: `Stdout() io.Reader`, `Wait() error`, `Kill() error`.
- `type Runner struct { Exe string; Start Starter; OnEvent func(name string, data any) }`.
- `func (r *Runner) Run(ctx context.Context, monitor int, q Quality, desktop string, out io.Writer) (encoder string, err error)`:
  - kodlayıcıları sırayla dener;
  - ilk 3 sn içinde süreç çıkarsa ve hiç bayt yazmamışsa sıradakine geçer, `encoderFailed` olayı verir;
  - bayt gelmeye başlayınca ctx bitene ya da süreç çıkana kadar `out`'a kopyalar;
  - ctx bitince süreci öldürür ve bekler.
- Son başarılı kodlayıcı sonraki çalıştırmada ilk denenir.

- [x] **Adım 1: Başarısız testler** (sahte `Starter`; gerçek FFmpeg yok):
  - `TestArgsBitrateAndMonitor` — `medium` → `-b:v 4000000`, `output_idx=1`, `-bf 0`, `-g 30`;
  - `TestFallsBackWhenEncoderExitsSilently` — nvenc çıkar, qsv yazar → `encoder == "h264_qsv"`, bir `encoderFailed` olayı;
  - `TestAllEncodersFail` → hata, dört olay;
  - `TestStopKillsProcess` — ctx iptal → `Kill` ve `Wait` çağrıldı, `Run` 1 sn içinde döner;
  - `TestRemembersLastGoodEncoder`.
- [x] **Adım 2:** `go test ./internal/screen/capture` → FAIL.
- [x] **Adım 3:** Uygula; `Starter`'ın Windows uygulaması `CreateProcess` + `STARTUPINFO.lpDesktop` (`capture/start_windows.go`), stdout borusu, stderr ilk 4 KiB günlüğe.
- [x] **Adım 4:** PASS.
- [x] **Adım 5: Commit** — `feat(windows-agent): FFmpeg yakalayıcı ve kodlayıcı sırası`.

### Task 4: IPC — SYSTEM'e özel boru, bildirimler, medya çerçevesi

**Files:**
- Modify `windows-agent/internal/ipc/{server.go,client.go,pipe_windows.go,ipc_test.go}`.
- Create `windows-agent/internal/ipc/media.go`, `media_test.go`.

**Interfaces — Produces:**
- `ipc.ListenSystemOnly(name string) (*Listener, error)` — DACL `D:P(A;;GA;;;SY)`.
- `(*Conn).Notify(method string, params any) error` — `id`'siz mesaj; yanıt beklenmez.
- `ClientConn`, `id`'siz mesajı `Handler`'a verir ve sonucu atar.
- `(*Conn).Call` ctx'te son tarih varsa onu kullanır, yoksa `Timeout`'u. `screen.confirm` 60 sn ister.
- `type MediaWriter struct`: `WriteVideo(p []byte) error`, `WriteEvent(name string, data any) error`.
- `type MediaReader struct`: `Next() (kind byte, payload []byte, err error)`; çerçeve > 1 MiB → hata.
- `ipc.ListenMedia(name string)` / `ipc.DialMedia(name string)` — aynı PID ve Session 0 doğrulaması.

- [x] **Adım 1: Başarısız testler:**
  - `TestNotifyReachesHandlerWithoutReply` — yardımcı tarafı yanıt yazmaz;
  - `TestCallUsesContextDeadline` — 6 sn'lik ctx ile 5,5 sn'de yanıt → başarı;
  - `TestMediaRoundTrip` — video ve olay çerçeveleri sırayla;
  - `TestMediaRejectsOversizedFrame`;
  - `TestSystemOnlyDACL` — SDDL dizgisi.
- [x] **Adım 2:** FAIL → **Adım 3:** uygula → **Adım 4:** `go test ./internal/ipc` PASS.
- [x] **Adım 5: Commit** — `feat(windows-agent): IPC bildirimleri ve medya borusu`.

### Task 5: Giriş — olay ayrıştırma, tuş tablosu, koordinatlar, basılı tuş takibi

**Files:**
- Create `windows-agent/internal/screen/input/{event.go,keys.go,mapper.go,inject_windows.go,input_test.go}`.

**Interfaces — Produces:**
- `func Parse(b []byte) (Event, bool)` — §10 kuralları; geçersizse `false`.
- `type Monitor struct{ X, Y, W, H int }` (sanal masaüstü pikseli).
- `type Injector interface { Move(x, y int) error; Button(b string, down bool) error; Wheel(dx, dy int) error; Key(vk, scan uint16, extended, down bool) error; Text(s string) error }` — Windows uygulaması `SendInput`:
  - `MOUSEEVENTF_ABSOLUTE|MOUSEEVENTF_VIRTUALDESK`, 0–65535 ölçeğine çevrilir;
  - tuşlar scancode ile, gerektiğinde `KEYEVENTF_EXTENDEDKEY`;
  - metin `KEYEVENTF_UNICODE`.
- `type Mapper struct` — `NewMapper(inj Injector, mon func() Monitor) *Mapper`:
  - `Apply(Event) error`;
  - `ReleaseAll()` basılı tuş ve düğmeleri ters sırayla bırakır;
  - `Allow func() bool` — Task 6 yükseltilmiş pencere kapısı; false ise olay uygulanmaz, `true` döner `Blocked()`.
- `keys.go`: W3C `code` → (VK, scancode, extended). En az şunlar:
  - harfler, rakamlar, F1–F24, ok tuşları, Home/End/PageUp/PageDown/Insert/Delete;
  - Escape, Tab, CapsLock, Enter, Backspace, Space;
  - `ControlLeft/Right`, `ShiftLeft/Right`, `AltLeft/Right`, `MetaLeft/Right`, `ContextMenu`, `PrintScreen`;
  - noktalama (`Minus`, `Equal`, `BracketLeft`, `BracketRight`, `Backslash`, `Semicolon`, `Quote`, `Backquote`, `Comma`, `Period`, `Slash`, `IntlBackslash`);
  - Numpad.
- Süreç DPI farkındalığı: yardımcı açılışta `SetProcessDpiAwarenessContext(PER_MONITOR_AWARE_V2)`.

- [x] **Adım 1: Başarısız testler** (sahte `Injector`):
  - `TestParseRejectsGarbage` — `invalid/` vektörleri `false`, `input/` vektörleri `true`;
  - `TestMoveMapsToMonitorPixels` — `Monitor{-1920,0,1920,1080}`, `x=0.5,y=0.5` → `(-960,540)`; `x=1.2` → sağ kenar `-1`;
  - `TestKeyTableExtended` — `ArrowLeft` extended, `Numpad4` değil; `AltRight` extended;
  - `TestReleaseAllReleasesHeldInReverse` — Ctrl ↓, Shift ↓, sol ↓ → `ReleaseAll` → sol ↑, Shift ↑, Ctrl ↑;
  - `TestDuplicateUpIgnored`;
  - `TestBlockedWhenNotAllowed`;
  - `TestTextLimited` — 65 karakter → yok sayılır.
- [x] **Adım 2:** FAIL → **Adım 3:** uygula → **Adım 4:** `go test ./internal/screen/input` PASS.
- [x] **Adım 5: Commit** — `feat(windows-agent): ekran girişi eşleme ve tuş tablosu`.

### Task 6: Ekran yardımcısı — `rc-session --screen`

**Files:**
- Create `windows-agent/internal/screenhelper/{helper.go,desktop_windows.go,gate_windows.go,helper_test.go}`.
- Modify `windows-agent/cmd/rc-session/main.go`: `--screen --pipe <kontrol> --media <medya>`. Kip yalnız SYSTEM belirteciyle çalışır; değilse çıkış kodu 2.

**Interfaces — Consumes:** Task 3 `Runner`, Task 4 IPC ve medya, Task 5 `Mapper`.

**Interfaces — Produces:**
- `type Desktops interface { Current() (name string, secure bool) }`. Windows: `OpenInputDesktop` + `GetUserObjectInformation(UOI_NAME)`; `Winlogon` ve `Screen-saver` güvenli sayılır.
- `type Gate interface { ForegroundElevated() bool }`. Windows: `GetForegroundWindow` → süreç belirteci → bütünlük düzeyi ≥ High.
- `helper.New(deps Deps) *Helper`; `Deps{Runner, Desktops, Gate, Mapper, Media *ipc.MediaWriter, Poll time.Duration (250 ms), Log}`.
- `(*Helper).Handle(ctx, method, params)` — `screen.monitors`, `screen.configure`, `screen.setApproved`, `screen.input` (bildirim).
- **Davranış:**
  - **Masaüstü değişimi:** her `Poll`'da masaüstü değişirse yakalayıcı durdurulur ve yeni masaüstünde yeniden başlar; giriş iş parçacığı `SetThreadDesktop` ile taşınır; `desktopChanged {secure}` olayı verilir.
  - **Güvenli masaüstü, onaysız:** yakalayıcı çalışmaz; tek bir `elevationRequired {reason: "secure_desktop"}` verilir; giriş uygulanmaz.
  - **Yükseltilmiş ön plan, onaysız:** giriş uygulanmaz; `elevationRequired {reason: "elevated_window"}` en çok 5 sn'de bir verilir.
  - **`setApproved{true}`:** bekleyen güvenli masaüstü yakalaması başlar.
  - **Çıkış:** kontrol borusu kapanınca `ReleaseAll`, yakalayıcı durur, süreç çıkar.

- [x] **Adım 1: Başarısız testler** (sahte `Desktops`, `Gate`, yakalayıcı, enjektör; sahte saat):
  - `TestDesktopSwitchRestartsCapture` — Default → Winlogon (onaylı) → Default: üç `Run` çağrısı, `desktop` değerleri sırayla, iki `desktopChanged` olayı;
  - `TestSecureDesktopWithoutApprovalWithholdsVideo` — `Run` çağrılmaz, tek `elevationRequired`; `setApproved` → `Run` çağrılır;
  - `TestElevatedForegroundBlocksInputUntilApproved` — rate limit dahil;
  - `TestPipeCloseReleasesKeys` — basılı Ctrl → boru kapanır → Ctrl ↑, yakalayıcı ctx iptal;
  - `TestConfigureRestartsWithNewMonitor`.
- [x] **Adım 2:** FAIL → **Adım 3:** uygula → **Adım 4:** `go test ./internal/screenhelper` PASS; `go vet` temiz.
- [x] **Adım 5: Commit** — `feat(windows-agent): ekran yardımcısı, masaüstü izleme ve yönetici kapısı`.

### Task 7: WebRTC yayını — pion uç noktası

**Files:**
- Create `windows-agent/internal/screen/{stream.go,stream_test.go}`.

**Interfaces — Produces:**
- `type Source interface { Next() (kind byte, payload []byte, err error) }` (Task 4 `MediaReader` uyar).
- `func NewStream(cfg StreamConfig) (*Stream, error)`; `StreamConfig{OnInput func([]byte), OnState func(webrtc.PeerConnectionState), OnHelperEvent func(name string, data json.RawMessage), GatherTimeout time.Duration (2 sn)}`.
  - SettingEngine: UDP4, `ICEMulticastDNSMode` `QueryOnly`, `DisconnectedTimeout` 10 sn.
  - Yalnız H.264 codec kaydı (`42e01f`, `packetization-mode=1`).
  - İz `TrackLocalStaticSample`; DataChannel `input` (sıralı).
- `(*Stream).Offer() (sdp string, err error)` — toplama bitene kadar ya da `GatherTimeout`'a kadar bekler.
- `(*Stream).Answer(sdp string) error`.
- `(*Stream).Pump(src Source)` — `0x01` baytları `h264reader` ile NAL'lara böler; AUD/SPS/PPS'i sonraki kareyle birleştirip `Sample{Duration: 33ms}` olarak yazar; `0x02` olayları `OnHelperEvent`'e verir.
- `(*Stream).Close() error`.

- [x] **Adım 1: Başarısız testler** (aynı süreçte pion istemci ucu; sahte `Source` elle yazılmış SPS/PPS/IDR/P NAL'ları üretir):
  - `TestOfferHasH264AndDataChannelAndCandidates` — `m=video`, `H264/90000`, `m=application`, en az bir `a=candidate`, `a=end-of-candidates`;
  - `TestVideoReachesPeer` — istemci `OnTrack` → RTP okur, 2 sn içinde ≥ 1 paket;
  - `TestInputMessagesForwarded` — istemci DataChannel'dan 3 mesaj → `OnInput` aynı sırayla;
  - `TestHelperEventsForwarded`;
  - `TestPeerCloseReportsClosedState`.
- [x] **Adım 2:** FAIL → **Adım 3:** uygula → **Adım 4:** `go test ./internal/screen -run Stream` PASS.
- [x] **Adım 5: Commit** — `feat(windows-agent): pion ile WebRTC ekran yayını`.

### Task 8: Servis — yayın yöneticisi, SYSTEM başlatıcı, `screen.*`, gösterge

**Files:**
- Create `windows-agent/internal/screen/{manager.go,manager_test.go,launch_windows.go}`.
- Modify `windows-agent/internal/server/{pc.go,control.go,conn.go}` (`screen.*` dağıtımı, yetenekler, bağlantı kapanışı), `internal/service/firewall.go` (UDP kuralı), `cmd/rc-service/main.go` (bağlama).
- Modify `windows-agent/internal/helper/helper.go` + Create `helper/indicator_windows.go` (kullanıcı yardımcısı: `screen.indicator`).

**Interfaces — Consumes:** Task 4, 6, 7.

**Interfaces — Produces:**
- `type Launcher interface { LaunchScreen(sessionID uint32, controlPipe, mediaPipe string) (session.Process, error) }`. Windows: kendi belirtecini `DuplicateTokenEx` → `SetTokenInformation(TokenSessionId)` → `CreateProcessAsUser`, `lpDesktop=winsta0\default`.
- `screen.NewManager(deps ManagerDeps) *Manager`; `ManagerDeps{Launcher, Session SessionGateway, NewStream, FFmpegPath string, Log, Clock}`.
- `(*Manager).Available() bool` — FFmpeg dosyası var mı.
- `(*Manager).Start(ctx, owner ConnRef, monitor int, q Quality) (StartResult, error)`:
  - boruları açar, yardımcıyı başlatır, PID doğrular;
  - `screen.configure`, `Offer`; kullanıcı yardımcısına `screen.indicator {active: true, viewer}`.
  - Hata yolunda başlatılan her şey geri alınır.
- `Answer`, `Configure`, `Stop(reason string)`.
- `Stop`:
  - DataChannel'a `releaseAll` gerekmez; yardımcıya boru kapanışı yeterli (Task 6);
  - yardımcıyı 3 sn bekler, sonra `Kill`;
  - göstergeyi kapatır;
  - sahibine `screen.stopped {reason}` gönderir.
- **Durdurma tetikleri:** sahip bağlantı kapandı (`connection`), ICE (`ice`), `session.Manager.Changes()` ile konsol oturumu değişti (`session_change`), yardımcı süreci çıktı (`helper_exit`).
- `device.capabilities` → `screen.view`, `screen.control`: `Available()` ise `available`, değilse `unsupported`.
- `conn` kapanınca `Manager.ConnClosed(ref)`.
- `screen.*` yalnız eşleşmiş bağlantıdan; diğerleri `unauthorized`.

- [x] **Adım 1: Başarısız testler** (sahte `Launcher`, sahte yardımcı boru ucu, gerçek pion istemci):
  - `TestStartStreamsAndStops` — `screen.start` → SDP; istemci cevap verir; RTP gelir; `screen.stop` → yardımcı süreci kapandı, gösterge `active:false`;
  - `TestSecondStartBusy`;
  - `TestOwnerDisconnectStops`;
  - `TestSessionChangeStops` (sahte oturum sinyali) → `reason: "session_change"`;
  - `TestHelperExitStops`;
  - `TestLaunchFailureCleansUp` — boru dinleyicileri kapandı, gösterge hiç açılmadı;
  - `TestCapabilitiesScreenUnsupportedWithoutFFmpeg`;
  - `TestUnpairedScreenStartUnauthorized`.
- [x] **Adım 2:** FAIL → **Adım 3:** uygula; gösterge penceresi: `WS_EX_TOPMOST|WS_EX_TOOLWINDOW|WS_EX_NOACTIVATE`, üst orta, yarı saydam koyu arka plan, beyaz metin, tıklamayı geçirmez.
- [x] **Adım 4:** `go test ./...` PASS; `scripts\build.ps1` başarılı.
- [x] **Adım 5: Commit** — `feat(windows-agent): ekran yayını yöneticisi ve screen.* metotları`.

### Task 9: Yönetici kontrolü onayı — ayar, parola, PC'de onay

**Files:**
- Create `windows-agent/internal/screen/{elevation.go,elevation_test.go,logon_windows.go}`.
- Modify `windows-agent/internal/config/config.go` (`ElevationMethod`, varsayılan `password`), `internal/server/admin.go` (`admin.settings.*`), `internal/server/pc.go` (`screen.elevate`), `internal/helper/helper.go` + Create `helper/confirm_windows.go` (`screen.confirm`).

**Interfaces — Produces:**
- `type Verifier interface { Verify(domainUser, password string) error }`. Windows: `LogonUserW(LOGON32_LOGON_INTERACTIVE, LOGON32_PROVIDER_DEFAULT)` ve belirteç kapatılır.
- `type Elevation struct` — yayın başına:
  - `Request(ctx, req ElevateRequest) error`;
  - `Approved() bool`;
  - 5 hatalı denemede 5 dk kilit (sahte saat);
  - `method == "prompt"` ise kullanıcı yardımcısına `screen.confirm` (60 sn);
  - başarıda yardımcıya `screen.setApproved {approved: true}` ve kumandaya `screen.elevated`.
- Yardımcı olayı `elevationRequired` sahibine `screen.elevationRequired {reason, method}` olarak gider; method config'den.
- `admin.settings.get/set`. Geçersiz değer → `invalid_params`. Kayıt `config.json`'a atomik yazılır.

- [x] **Adım 1: Başarısız testler:**
  - `TestPasswordOK` → yardımcıya `setApproved true`, `screen.elevated` olayı;
  - `TestBadPasswordCountsDown` — `remainingAttempts` 4…0, 5.'de `locked_out` + `retryAfter`; 5 dk sonra yeniden denenir;
  - `TestPasswordNeverLogged` — hata ve günlük çıktısında parola dizgisi yok;
  - `TestPromptApprovedAndRejected` ve `TestPromptTimeout`;
  - `TestPromptWithoutUserSession` → `no_session`;
  - `TestApprovalDropsWhenStreamEnds`;
  - `TestAdminSettingsRoundTrip`, `TestAdminSettingsInvalid`;
  - `TestElevateWithoutStream` → `not_streaming`.
- [x] **Adım 2:** FAIL → **Adım 3:** uygula → **Adım 4:** `go test ./...` PASS.
- [x] **Adım 5: Commit** — `feat(windows-agent): yönetici kontrolü onayı ve ayarı`.

### Task 10: `rc_core` — ekran sinyalleşme istemcisi, ayarlar; test ajanı ve birlikte çalışma

**Files:**
- Create `packages/rc_core/lib/src/client/{screen_client.dart,screen_models.dart}`, `test/client/screen_client_test.dart`.
- Modify `admin_client.dart` (`settings()`, `setElevationMethod`), `rc_core.dart` dışa aktarım.
- Modify `windows-agent/cmd/rc-testagent/main.go`: `--screen-fake`. Gerçek `Stream` (Task 7) + sahte yardımcı; sentetik NAL döngüsü; parola `test-parola`, yöntem bayrakla.
- Modify `packages/rc_core/test/interop/interop_test.dart`: Go ajanına karşı ekran grubu (yalnız `AgentKind.go`).

**Interfaces — Produces:**
- `ScreenClient(RcConnection)`:
  - `monitors()` → `List<MonitorInfo>`;
  - `start({monitor, quality})` → `ScreenOffer(sdp, encoder, width, height, fps)`;
  - `answer(sdp)`, `configure({monitor?, quality?})`, `elevate({password?})`, `stop()`;
  - `events` → `sealed ScreenEvent`: `ScreenStopped(reason)`, `ScreenDesktopChanged(secure)`, `ScreenElevationRequired(reason, method)`, `ScreenElevated()`.
- `enum ScreenQuality {low, medium, high}`; `enum ElevationMethod {password, prompt}`.
- Hatalar mevcut `RcRemoteException` + `reason`. Ek alanlar: `remainingAttempts`, `retryAfter` (`data`'dan).
- `AdminClient.settings()` → `AgentSettings(elevationMethod)`; `setElevationMethod(m)`.

- [x] **Adım 1: Başarısız testler:**
  - `screen_client_test`: istek parametreleri vektörlerle aynı; olay ayrıştırma; `bad_password` `remainingAttempts`;
  - `interop_test` (Go `--screen-fake`):
    - `start` SDP `m=video` ve `H264` içerir;
    - geçersiz cevap SDP'si → `invalid_params` (gerçek cevap ve RTP akışı Task 8'in Go testlerinde sınanır; Dart burada WebRTC kurmaz);
    - yanlış parola `bad_password` döner, doğrusu `screen.elevated` olayını getirir;
    - ikinci `start` `busy` döner;
    - `stop` `screen.stopped {client}` olayını getirir.
- [x] **Adım 2:** FAIL → **Adım 3:** uygula → **Adım 4:** `dart test` ve `dart test --tags interop --run-skipped test/interop` PASS.
- [x] **Adım 5: Commit** — `feat(rc_core): ekran sinyalleşme istemcisi ve ajan ayarları`; `test(windows-agent)` test ajanı ayrı.

### Task 11: `rc_ui` — giriş eşleme katmanı (saf Dart)

**Files:**
- Create `packages/rc_ui/lib/src/screen/input/{input_event.dart,mapper.dart,touch_to_pc.dart,pointer_to_pc.dart,key_codes.dart}`, `test/screen_input_test.dart`.

**Interfaces — Produces:**
- `sealed class InputEvent` → `toJson()` §10 biçimi: `PointerMove(x,y)`, `PointerButton(button, down)`, `Wheel(dx,dy)`, `KeyEvent(code, down)`, `TextInput(s)`, `ReleaseAll()`.
- `enum ControllerKind {touch, pointer}`; `enum TargetPlatform {windows, android}`.
- `InputMapper? mapperFor(ControllerKind c, TargetPlatform t)`:
  - `touch×windows` → `TouchToPcMapper`;
  - `pointer×windows` → `PointerToPcMapper`;
  - diğerleri `null` (Faz 6/8).
- `TouchToPcMapper({required TouchMode mode})` — `TouchMode {direct, touchpad}`. Dokunma olaylarından (`down/move/up`, parmak sayısı, zaman) `List<InputEvent>` üretir.
  - **Doğrudan kip:**
    - tek dokunuş = sol tıklama (konumda);
    - basılı tutma ≥ 500 ms = sağ tıklama;
    - tek parmak sürükleme = sol düğme basılı sürükleme (8 px eşiğinden sonra);
    - iki parmak dikey kaydırma = tekerlek (24 px = 120).
  - **Touchpad kipi:**
    - imleç kumandada tutulur (başlangıç 0.5,0.5);
    - parmak hareketi × 1,5 hız göreli taşır, 0–1'e sıkıştırılır;
    - tek dokunuş = sol tıklama (imleç konumunda);
    - iki parmak dokunuş = sağ tıklama;
    - iki parmak kaydırma = tekerlek;
    - çift dokunup sürükleme = sol basılı sürükleme.
  - Görüntü alanı dışında başlayan dokunuş yok sayılır; konumlar video alanına göre normalize edilir (letterbox çıkarılır).
- `PointerToPcMapper` — fare olayları doğrudan.
- `key_codes.dart`: Flutter `PhysicalKeyboardKey` → W3C `code`; Task 5 tablosuyla aynı küme.

- [x] **Adım 1: Başarısız testler:**
  - `direct tap clicks at position` — (100,50) / 200×100 alan → move(0.5,0.5), left↓, left↑;
  - `direct long press right clicks`;
  - `direct drag holds left button after threshold`;
  - `two finger scroll emits wheel 120 per 24px`;
  - `touchpad moves cursor relatively and clamps`;
  - `touchpad two finger tap right clicks`;
  - `letterbox touch outside video ignored`;
  - `mapperFor touch×android is null`;
  - `physical keys map to w3c codes` — `KeyA`, `ControlLeft`, `ArrowUp`, `F12`, `Numpad0`;
  - `input events encode like protocol vectors` (`protocol/vectors/input/*.json`).
- [x] **Adım 2:** FAIL → **Adım 3:** uygula → **Adım 4:** `flutter test test/screen_input_test.dart` PASS.
- [x] **Adım 5: Commit** — `feat(rc_ui): giriş eşleme katmanı`.

### Task 12: `rc_ui` — Ekran görünümü, WebRTC, kontroller, yönetici onayı arayüzü

**Files:**
- Modify `packages/rc_ui/pubspec.yaml`: `flutter_webrtc` (en son kararlı; deftere).
- Create `packages/rc_ui/lib/src/screen/{screen_peer.dart,webrtc_screen_peer.dart,screen_session.dart,screen_view_screen.dart,special_keys_bar.dart,elevation_dialog.dart,stats_overlay.dart}`.
- Modify `device_panel_screen.dart` (Ekran sekmesi), `agent_session.dart` (`screen` erişimi), `rc_tr.arb`.
- Create `packages/rc_ui/test/screen_view_test.dart`; Modify `test/fakes.dart`.

**Interfaces — Consumes:** Task 10 `ScreenClient`, Task 11 eşleyiciler.

**Interfaces — Produces:**
- `abstract class ScreenPeer`:
  - `Future<String> answer(String offerSdp)` — toplama biter, cevap SDP'si;
  - `Widget view()`;
  - `void send(InputEvent e)`;
  - `Stream<ScreenStats> stats` (1 sn'de bir; `fps`, `latencyMs`);
  - `Stream<PeerState> state`;
  - `Future<void> close()`.
- `ScreenStats.latencyMs` = aday çifti `currentRoundTripTime/2` + `jitterBufferDelay/jitterBufferEmittedCount` + `totalDecodeTime/framesDecoded` (ms, yuvarlanır). Yakalama ve kodlama dahil değildir; elle demoda ayrıca ölçülür.
- `screenPeerFactoryProvider` (varsayılan `WebRtcScreenPeer`; testte sahte).
- `ScreenSessionNotifier` (cihaz başına) — durumlar `connecting | live | elevationRequired | stopped(reason) | error`:
  - `start(monitor, quality)`, `configure`, `stop`, `elevate(password?)`, `send(InputEvent)`.
- **Ekran sekmesi:**
  - yalnız `screen.view` `available` iken;
  - monitör listesi ve kalite seçimi;
  - "Yayını başlat" → tam ekran `ScreenViewScreen` (yatay serbest).
- **`ScreenViewScreen`:**
  - video `BoxFit.contain` ile; letterbox bilgisi eşleyiciye verilir;
  - üst çubuk: monitör ve kalite seçici, Doğrudan/Touchpad geçişi, klavye düğmesi, FPS · gecikme göstergesi, Durdur;
  - alt özel tuş çubuğu:
    - kalıcı değiştiriciler: Ctrl, Alt, Shift, Win — bir dokunuş bir sonraki tuşa uygulanır, çift dokunuş kilitler;
    - tek basımlık tuşlar: Esc, Tab, ←↑↓→, Home, End, PgUp, PgDn, Del, F1–F12 (kaydırılabilir).
  - **Yazılım klavyesi:** gizli `TextField`. Eklenen metin `TextInput` olarak gider; silme `Backspace` olarak; Enter `Enter` olarak.
  - **Yönetici onayı gerektiğinde:**
    - `password` yönteminde parola penceresi; hatada kalan deneme sayısı, kilitte bekleme süresi gösterilir;
    - `prompt` yönteminde "PC'de onay bekleniyor…" ve 60 sn geri sayım;
    - reddedilirse bant: "Yönetici kontrolü için onay gerekli".
  - **Güvenli masaüstü:** onaysızken video yerine açıklama gösterilir.
  - **Kapanış:** yayın durunca nedeni gösterilip sekmeye dönülür. Uygulama arka plana geçince yayın durur (`AppLifecycleState.paused`), giderken `ReleaseAll` gönderilir.

- [x] **Adım 1: Başarısız testler** (sahte `ScreenPeer`, sahte `ScreenClient`):
  - `screen tab hidden without screen.view`;
  - `start shows live view and stats` — `fps 30 · 42 ms`;
  - `touch tap sends move and click` — sahte eşin aldığı olaylar;
  - `sticky ctrl applies to next key then releases`;
  - `soft keyboard text sends text event`;
  - `elevation required with password shows dialog and sends elevate`;
  - `bad password shows remaining attempts`;
  - `locked out shows wait`;
  - `prompt method shows waiting countdown`;
  - `stopped event returns to tab with reason`;
  - `app paused stops stream and releases keys`.
- [x] **Adım 2:** FAIL → **Adım 3:** uygula → **Adım 4:** `flutter test` ve `flutter analyze` (rc_ui, desktop-app, mobile-app) PASS.
- [x] **Adım 5: Commit** — `feat(rc_ui): ekran görünümü ve uzaktan kontrol`.

### Task 13: "Bu cihaz" onay yöntemi ayarı; uygulamaların bağlanması

**Files:**
- Modify `packages/rc_ui/lib/src/screens/this_device/{admin_gateway.dart,this_device_screen.dart}`: `AdminGateway.settings()` → `AgentSettings?` (desteklenmiyorsa `null`, satır gizlenir), `setElevationMethod`.
- Modify `desktop-app/lib/admin_gateway.dart` (`RcAdminGateway` → `AdminClient.settings`), `mobile-app/lib/agent_channel_gateway.dart` (`null`).
- Modify `mobile-app/android/app/src/main/AndroidManifest.xml` (gerekirse `flutter_webrtc` izinleri; kamera ve mikrofon istenmez), `mobile-app/android/app/build.gradle.kts` (gerekirse minSdk denetimi).
- Tests: `packages/rc_ui/test/this_device_test.dart`, `desktop-app/test`.

**Interfaces — Produces:**
- "Bu cihaz" ekranında "Yönetici kontrolü onayı: Windows parolası / PC'de onay" seçimi.
- Değişiklik anında kaydedilir; hata olursa önceki değere döner ve bildirim gösterilir.

- [x] **Adım 1: Başarısız testler:**
  - `elevation method shown and changed` (sahte gateway);
  - `hidden when gateway returns null`.
- [x] **Adım 2:** FAIL → **Adım 3:** uygula → **Adım 4:** testler PASS; `flutter build apk --debug` ve `flutter build windows --debug` başarılı.
- [x] **Adım 5: Commit** — `feat(rc_ui): yönetici kontrolü onay yöntemi ayarı`; `feat(desktop-app)` ve `feat(mobile-app)` ayrı.

### Task 14: Uçtan uca demo ve faz kapanışı

- [x] **Adım 1: Tüm doğrulamalar:**
  - `go test ./...`, `scripts\build.ps1`;
  - `rc_core`: `dart test` + birlikte çalışma (Go + JVM);
  - `rc_ui`, `mobile-app`, `desktop-app`: `flutter test` + `analyze`;
  - `./gradlew :agent-core:test`;
  - `flutter build apk --debug`, `flutter build windows --debug`.
- [ ] **Adım 2: Elle demo** (kullanıcı; servis yeniden kurulur, APK `adb install -r`):
  1. Telefonda PC → Ekran sekmesi; monitör listesi doğru. "Yayını başlat" → görüntü geliyor; PC'de "Ekran izleniyor" göstergesi var.
  2. Kalite Düşük/Orta/Yüksek ve monitör değiştir. Görüntü 2 sn içinde dönüyor.
  3. Doğrudan kip: tıklama, sağ tıklama, sürükleme, kaydırma. Touchpad kipi: imleç gezdirme, iki parmakla sağ tık.
  4. Klavye: Not Defteri'nde Türkçe karakterli metin yazılıyor; Ctrl+A / Ctrl+C / Alt+Tab / Win tuşu çalışıyor.
  5. Görev Yöneticisi'ni yönetici olarak aç → onay isteniyor (parola yöntemi) → yanlış parola kalan hakkı gösteriyor, doğrusu kontrolü açıyor.
  6. UAC sorusunu tetikle (yönetici komut istemi) → telefonda "Evet" denebiliyor.
  7. "Kilitle" → telefondan parolayla oturum açılıyor.
  8. "Bu cihaz"da yöntemi "PC'de onay" yap; 5. adımı tekrarla. PC'de "İzin ver" → kontrol açılıyor; "Reddet" → bant.
  9. Telefon uygulamasını kapat ya da Wi-Fi'yi kes → 15 sn içinde gösterge kayboluyor; Görev Yöneticisi'nde `ffmpeg.exe` ve ekran yardımcısı yok.
  10. **Ölçüm:** 1080p, Orta kalite. Göstergedeki FPS ve gecikmeyi not et. Uçtan uca gecikme için PC'de milisaniyeli sayaç açılır; PC ekranı ile telefon ekranı aynı karede fotoğraflanır (3 ölçüm). Hedef ~30 fps ve < 150 ms.
- [x] **Adım 3:** Etiket denetimi: `git log main..phase-5-pc-screen --format=%B | grep -ciE "claude|generated with|co-authored"` → `0`.
- [x] **Adım 4:** Kabul ölçütleri, ölçüm sonuçları ve ilerleme notları; `docs/README.md`'de Faz 5 = 👀.
- [x] **Adım 5:** Bağımsız tam branch gözden geçirmesi. Kritik ve Önemli bulgular testle düzeltilir; küçükler bu dosyaya yazılır.
- [x] **Adım 6: Commit** — `docs(phase-5): faz kapanışı, gözden geçirmeye hazır`. Merge (`test`, sonra `main`) ve push yalnız kullanıcı onayıyla.

## İlerleme Notları

- **Task 1–13 uygulandı** (2026-12-17/18). Doğrulama (2026-12-18): `go vet` + `go test ./...` (26 paket) ✅; `scripts\build.ps1` ✅; `rc_core` 170 test ✅ + 9 birlikte çalışma testi (Go + JVM; ekran sinyalleşmesi Go'ya karşı sahte yardımcıyla) ✅; `rc_ui` 124, `desktop-app` 8, `mobile-app` 19 test ✅; `agent-core` 167 JVM testi ✅; `flutter analyze` / `dart analyze` temiz; `flutter build apk --debug` ✅, `flutter build windows --release` ✅. Commit mesajlarında imza: 0.
- **Plandan sapmalar (kararlar)** — öne çıkanlar:
  - Yönetici onayı penceresi (PC'de onay yöntemi) kullanıcı masaüstünde açılır; giriş masaüstü güvenliyken (UAC, kilit) onun arkasında kalır. **Bilinen sınır:** UAC/kilit sırasında "PC'de onay" yöntemi pratikte parola yöntemine düşer. İleride soru SYSTEM ekran yardımcısından giriş masaüstünde gösterilebilir.
  - Parola denemesi kilidi yayın başına değil yöneticinin tamamına uygulanır (5 hatalı deneme → 5 dk); her `LogonUserW` hatası hatalı deneme sayılır.
  - Cevap SDP'si trickle'sız; ICE zaman aşımları 5 + 5 sn. Erişim birimi tamamlama ≤ 33 ms ek gecikme getirir.
  - Windows derlemesi `--release` ile doğrulandı: `--debug` çıktısındaki `rc_desktop.exe` açıktı (kilitli).
  - `flutter_webrtc` Android'de yalnız normal düzey `MODIFY_AUDIO_SETTINGS` ekliyor; kamera/mikrofon istenmiyor.
- **Kullanıcıya kalanlar:**
  - **Servisi yeniden kur** (yönetici PowerShell: `rc-service uninstall` → `install`): yeni UDP güvenlik duvarı kuralı (WebRTC medyası) yalnız kurulumda eklenir.
  - **FFmpeg spike'ı:** ekran açık ve kilitsizken `go test -tags spike ./internal/screen -run TestSpikeFFmpeg -v` — 2026-12-18'de de "Desktop duplication access denied" (ekran kilitli/koruyucu). Hibrit GPU'da nvenc için eklenen `hwdownload,format=bgra` bu testle doğrulanacak.
  - **Elle demo** (Task 14 Adım 2) ve 1080p/Orta ölçüm (hedef ~30 fps, < 150 ms). Kabul ölçütleri demodan sonra işaretlenecek.
- **Elle demo (2026-12-18):** kullanıcı testleri yaptı, çalışıyor. İstekleri:
  - Ekran görünümünde tam ekran: eklendi (sistem çubukları gizli, altta tuş çubuğu, sağ üstte menü düğmesi).
  - Yönetici olarak bağlanınca PC'deki "ekran izleniyor" göstergesinin kapanması: [ADR-0029](../adr/0029-hidden-indicator-for-admin-sessions.md) kabul edildi (kullanıcı PC'de izin anahtarını seçti, varsayılan kapalı) ve uygulandı. Telefonda Ekran sekmesinde "Yönetici olarak bağlan"; PC'de "Bu cihaz" → "Yönetici bağlantısında göstergeyi gizlemeye izin ver". Onaydan önce gösterge açık; onaydan sonra kapanır; her böyle bağlantı `service.log`'a yazılır.
- **Bilinen ara sıra hata (Faz 3'ten):** `rc_core` birlikte çalışma "kesilip devam eden … yükleme" testi bu dalda ≈ 5'te 1 HTTP 409 ile düşüyor. İptal edilen yüklemenin ajan tarafı kilidi, ikinci istek geldiğinde henüz bırakılmamış oluyor. Aktarım kodu bu fazda değişmedi.

## Gözden Geçirme

Son inceleme: tam branch, bağımsız inceleyici ajan (`f4f0aba..ddaa706`). İnceleyici 2 Kritik ve 3 Önemli bulgu verdi; hepsi testle düzeltildi (`fe3f0ff`, `1981e62`).

**Düzeltilenler (testle, kırmızı → yeşil):**
- **Kritik:** PC kilitliyken, UAC sorusunda, oturum açma ekranında ya da ekran kapalıyken yayın hiç başlamıyordu: yardımcının "henüz yakalamıyorum" yanıtı (boş `encoder`) "kodlayıcı yok" sayılıyordu. Artık boş `encoder` = bekliyor (yayın kurulur, onay isteği kumandaya gider); yalnız `noEncoder` hata. `configure` ekran kapalıyken yakalama yeniden denemelerini bekliyor (`TestStartSucceedsWhileCapturePending`, `TestConfigureWaitsThroughCaptureRetries`, `TestConfigureReportsNoEncoder`).
- **Kritik:** "PC'de onay" yönteminde soru penceresi izlenen masaüstünde açıldığı için kumanda kendi isteğine "Evet" diyebiliyordu. Artık soru açılmadan basılı tuşlar bırakılıyor ve soru boyunca kumandanın girişi PC'ye iletilmiyor (`TestPromptBlocksRemoteInputWhilePending`).
- **Önemli:** Kapı yalnız ön plan penceresine bakıyordu; arka plandaki yönetici penceresine (yönetici Görev Yöneticisi) onaysız tıklanabiliyordu. Düğme basma ve tekerlekte imlecin altındaki pencere de denetleniyor (`TestElevatedWindowUnderCursorBlocksClickAndWheel`).
- **Önemli:** Başlatma sürerken ekrandan çıkılırsa, istemci zaman aşımına düşerse ya da bağlantı tam o anda koparsa yayın 30 sn sahipsiz kalıp yeni yayına "meşgul" dedirtiyordu. Geç gelen teklif durduruluyor, ajan kopan sahibin başlatmasını iptal ediyor, istemci süresi 30 sn'ye çıktı, sahipsiz yayın sınırı 15 sn (`TestConnClosedDuringStartAborts`, `leaving while start is pending stops the late stream`).
- **Önemli:** Yardımcı hemen çıkarsa "Ekran izleniyor" göstergesi yayın bittikten sonra açık kalabiliyordu. Gösterge artık yayın görünür olmadan açılıyor (`TestIndicatorOffWhenHelperExitsImmediately`).

**Elle demoda denetlenecekler (inceleyicinin karara bırakmadığı):** çıkış yapıp yeniden girişte oturum kimliği aynı gelirse `session_change` olayı; %150 ölçekli ikincil monitörde tıklama konumu.

**Ertelenen küçük bulgular:**
1. Ekran yardımcısı kapanırken tuşlar FFmpeg durdurulduktan sonra bırakılıyor; FFmpeg takılır da servis yardımcıyı öldürürse tuşlar bırakılmaz. Önce `ReleaseAll` yapılmalı.
2. Wi-Fi koptuğunda basılı tuşlar ICE `failed` olana kadar (~10 sn) basılı kalır; `disconnected`'da bırakılabilir.
3. `touch_to_pc.dart` `up()` içindeki uzun basma yedeği ölü kod; ekran döndürülürse `normalize(startPos)!` hata verebilir.
4. Sürükleme sırasında Doğrudan/Touchpad değiştirmek sol düğmeyi yayın sonuna kadar basılı bırakır.
5. FFmpeg'e profil/düzey verilmiyor, SDP ise `42e01f` (Constrained Baseline 3.1) ilan ediyor. Demoda doğrulanmalı; ya profil sabitlenmeli ya ilan düzeltilmeli.
6. Monitör listesi yalnız ilk ekran kartının çıkışlarını gösterir; hibrit dizüstünde harici GPU'ya bağlı monitör sessizce listede olmaz.
7. Parolanın yalnız UTF-16 kopyası sıfırlanıyor; Go dizesi ve ham JSON bellekte kalır (dilin sınırı). Açıklama bunu abartmamalı.
8. "PC'de onay" yöntemi kilit ekranında/UAC'de 60 sn bekleyip zaman aşımı veriyor; güvenli masaüstündeyse hemen gerekçeli hata dönmeli.
9. Parola kilidi denetimi yayınlar arası atomik değil; yayın yeniden başlatılırken en çok bir ek deneme yapılabilir.
