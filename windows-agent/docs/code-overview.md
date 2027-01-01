# windows-agent — Kod Açıklaması

## Özet

- **Ne yapar:** PC'yi kontrol edilebilir kılan Windows ajanı. İki ikili dosyadan oluşur ([ADR-0005](../../docs/adr/0005-windows-agent-service-and-session-helper.md)):
  - `rc-service.exe` — SYSTEM olarak çalışan Windows servisi; ağa açılan tek kapı (Faz 1+), güç/dosya/işlem işleri.
  - `rc-session.exe` — servis tarafından kullanıcı oturumunda başlatılan yardımcı; ekran, giriş, ses, tepsi simgesi (Faz 2+).
- **Şu anki kapsam (Faz 2):** Protokol v1 zarfı ve sınırlar; SYSTEM servisi (kur/kaldır/kurtarma, güvenlik duvarı kuralı, korumalı veri klasörü); cihaz kimliği (sertifika + DPAPI anahtar); TLS WebSocket kontrol sunucusu (`hello` kapısı, QR ve SAS eşleştirme, `device.info`); yerel yönetim kanalı (`127.0.0.1`, eşleştirme başlatma/onay/iptal); mDNS duyurusu; PC kontrol metotları (güç, sistem bilgisi, işlem listesi/sonlandırma, kilit, ses, medya tuşları) ve yetenek bildirimi; servis ↔ `rc-session` named pipe kanalı ve oturum izleme.
- **Dil ve kütüphaneler:** Go ([ADR-0006](../../docs/adr/0006-go-for-windows-agent.md)); `golang.org/x/sys/windows` (servis, Win32 çağrıları), `github.com/coder/websocket` (WebSocket), `github.com/libp2p/zeroconf/v2` (mDNS), `github.com/shirou/gopsutil/v4` (sistem bilgisi). Her birinin seçilme nedeni ilgili bölümde.
- **Çalıştırma:**
  ```powershell
  cd windows-agent
  .\scripts\build.ps1          # go vet + go test + go build -o bin/ ./cmd/...
  .\bin\rc-session.exe --version
  # Yönetici PowerShell:
  .\bin\rc-service.exe debug      # konsolda servis gibi çalışır (Ctrl+C)
  .\bin\rc-service.exe install    # kurar + başlatır
  .\bin\rc-service.exe uninstall  # durdurur + kaldırır
  # Geliştirme (yönetici gerekmez; 127.0.0.1, rastgele portlar, güç eylemleri yalnız loglanır; hazır olunca portları JSON satırı olarak yazar):
  .\bin\rc-testagent.exe --data $env:TEMP\rc-dev --auto-approve
  ```
- **Log:** `%ProgramData%\RemoteControl\logs\service.log` (slog metin biçimi).
- **Klasör yapısı:**
  ```
  cmd/rc-service/      # servis giriş noktası + komut satırı (install|uninstall|run|debug|version)
  cmd/rc-session/      # oturum yardımcısı (kullanıcı oturumunda; kilit, ses, medya tuşları)
  cmd/rc-testagent/    # yalnız geliştirme: servissiz ajan (interop testleri bunu kullanır)
  internal/agent/      # her şeyi birleştiren Run (servis worker'ı)
  internal/service/    # servis yaşam döngüsü (Execute), kurulum/kaldırma, güvenlik duvarı
  internal/server/     # TLS WebSocket kontrol sunucusu, PC metotları, yerel yönetim kanalı
  internal/protocol/   # protokol v1 mesaj zarfı (Decode/Encode), sınırlar, hata kodları
  internal/db/         # SQLite, modül başına şema numarası (ADR-0064)
  internal/audit/      # denetim günlüğü ve özet zinciri (ADR-0063)
  internal/authz/      # yetki listesi, Yönetici Modu oturumu, kalıcı kilit (ADR-0063)
  internal/pairing/    # eşleştirme durum makinesi, SAS/taahhüt
  internal/identity/   # cihaz kimliği, sertifika, DPAPI anahtar, yönetim token'ı
  internal/store/      # eşleşmiş kumandalar (paired.json, yalnız token özeti)
  internal/config/     # config.json (portlar)
  internal/discovery/  # mDNS duyurusu (_rcontrol._tcp)
  internal/netutil/    # birincil IPv4 adresi (QR için)
  internal/secdir/     # korumalı veri klasörü, bağlantıya karşı güvenli dosya açma/yazma
  internal/paths/      # %ProgramData%\RemoteControl yolları
  internal/logging/    # dosyaya (ve debug'da konsola) yazan slog
  internal/power/      # kapatma/yeniden başlatma/uyku/hazırda bekletme (+ DryRunOS)
  internal/sysinfo/    # CPU, bellek, disk, ağ, pil, açık kalma süresi
  internal/process/    # işlem listesi ve korumalı sonlandırma
  internal/ipc/        # servis ↔ yardımcı named pipe (çerçeveli çağrılar)
  internal/session/    # konsol oturumu izleme, rc-session başlatma/yeniden başlatma
  internal/helper/     # rc-session'ın metot işleyicileri ve Windows uygulamaları (Core Audio, SendInput)
  internal/apps/       # yüklü uygulama ve oyunlar: Başlat menüsü/Store, Steam, Epic; katalog, açma, simge (Faz 10)
  internal/clipboard/  # oturum panosu: düz metin okuma ve yazma, hassas işaretleri (Faz 11)
  internal/winlist/    # açık pencereler: liste, öne getirme, kapatma (Faz 10)
  internal/shellcom/   # kabuk COM çağrıları için küçük yardımcılar
  internal/fsops/      # dosya işlemleri: yol denetimi (yasak/salt okunur/izinli kökler, bağlar), liste, klasör, ad değiştirme, kalıcı silme, kökler
  internal/transfer/   # /files/download ve /files/upload: Range/If-Range, .rcpart ile devam ettirilebilir yükleme, token, eşzamanlılık sınırı, temizlik
  internal/screenhelper/ # rc-session --screen: masaüstü izleme, yakalama, giriş, yönetici kapısı (SYSTEM)
  internal/screen/     # ekran yayını (Faz 5): capture (FFmpeg yakalayıcı), input (giriş eşleme), WebRTC yayını, yayın yöneticisi
  internal/version/    # ikili dosyaların sürümü
  scripts/build.ps1    # vet + test + build (UTF-8 BOM'lu: Windows PowerShell 5.1 için)
  bin/                 # derleme çıktısı (git'e girmez)
  ```
- **Ana akış:**
  1. Servis başlar → `agent.Run`: veri klasörü korunur, kimlik/depolar yüklenir, kontrol (`:47800`, TLS) ve yönetim (`127.0.0.1:47801`) dinleyicileri açılır, mDNS duyurulur, oturum yöneticisi `rc-session`'ı kullanıcı oturumunda başlatır.
  2. Kumanda bağlanır → sertifika parmak izini sabitler → ilk mesaj `hello`. Token geçerliyse bağlantı eşleşmiş sayılır; değilse yalnız `pairing.*` (QR sırrı veya kod + SAS, PC onayı yönetim kanalından).
  3. Eşleşmiş bağlantıdaki istek → `internal/server` metodu: güç/sistem/işlem işleri doğrudan serviste; kilit/ses/medya tuşu/aktif pencere named pipe üzerinden `rc-session`'a iletilir. Yanıt aynı `id` ile döner; yardımcı gelip gidince `device.capabilitiesChanged` olayı yayılır.

## Detaylı

### `internal/protocol`

- **Sorumluluk:** WebSocket'ten gelen JSON metnini tipli bir `Message`'a çevirmek ve geri kodlamak. Sözleşme depo kökündeki `protocol/README.md`; aynı vektörleri Dart tarafı (`packages/rc_core`) da test eder.
- **`Message` yapısı:** Dört mesaj türü tek bir yapıda, hangi alanların anlamlı olduğunu `Kind` (`KindRequest`, `KindResponse`, `KindError`, `KindEvent`) belirler. Dart'taki gibi ayrı tipler yerine tek yapı seçildi: Go'da sealed tip yok, arayüz + tip anahtarı daha fazla kod üretir ve WebSocket işleyicisinde zaten `switch m.Kind` yazılacak.
- **`Params`, `Result`, `Data` → `json.RawMessage`:** Zarf, gövdeleri çözmez; her metot işleyicisi kendi `params` yapısını çözer. Böylece zarf katmanı metotlardan bağımsız kalır.
- **`error.code`/`error.message`:** `decodeString` ile çözülür; alan eksikse veya JSON `null` ise geçersiz (Go'nun `json.Unmarshal`'ı `null`'ı hatasız `""` yapar — Dart ile farkı Faz 0 gözden geçirmesi yakaladı, vektörler `error_code_null`, `error_message_null`).
- **`Decode`:** Önce `map[string]json.RawMessage`'a çözer — alanın *var olup olmadığını* (`result: null` ile `result` yok farkı) ayırt etmenin yolu budur. Sonra `protocol/README.md` §2'deki sırayı uygular.
- **`id` doğrulaması:** `json.Decoder.UseNumber()` + `strconv.ParseInt` — `1.5`, `1e3`, negatif ve 2^53−1 üstü değerleri reddeder; float64'e dönüşüm olmadığı için büyük id'ler kayıpsızdır.
- **Hatalar:** Tüm doğrulama hataları `ErrInvalidMessage`'ı sarmalar (`errors.Is(err, ErrInvalidMessage)`), mesaj kısmı Türkçe açıklama taşır. Hata kodu sabitleri `Code…` adlarıyla `errors.go`'da (Faz 3: `CodeNotFound`, `CodeConflict`); `AllCodes` listesi `TestErrorCodesMatchReadme` ile README §3 tablosuna karşı denetlenir — şartnameye eklenen kod Go'da unutulamaz. Geçerli vektör sayısı 26.
- **`Encode`:** Kanonik biçim — istekte `params`, olayda `data` boşsa `{}`; yanıtta `Result` boşsa `null`; hata `data`'sı yoksa veya `null` ise yazılmaz. Önce `validate`: id aralığı, boş `method`/`event`/`error.code`, nesne olmayan `params`/`data`, geçersiz JSON `result` → `ErrInvalidMessage` (geçersiz mesaj ağa hiç çıkmaz).
- **Sınırlar (`limits.go`):** `MaxMessageBytes` (1 MiB, WebSocket okuma sınırında kullanılır), `MaxDepth` (64). `checkDepth` ham baytta dize dışındaki `{`/`[` sayar ve `json.Unmarshal`'dan **önce** çalışır — Dart da aynı algoritmayı kullanır, böylece iki dil aynı girdide aynı kararı verir (Faz 0 gözden geçirmesi, Önemli #3).
- **`error.data: null`:** Çözücü alan yokmuş gibi işler (Dart ile aynı kanonik çıktı).
- **Fuzz:** `FuzzDecode` — çözülen her mesaj yeniden kodlanıp çözülebilmeli, panik yok. Çalıştırma: `go test ./internal/protocol -run '^$' -fuzz FuzzDecode -fuzztime 30s`.

### `internal/pairing`

- **`sas.go`:** `Commitment(na)` ve `SAS(na, nc, fingerprint, clientID)` — `protocol/README.md` §6'nın birebir uygulaması; `protocol/vectors/sas/` vektörleriyle (Python başvurusu ve Dart ile aynı) test edilir.
- **`manager.go` — `Manager`:** Ajandaki tek eşleştirme oturumu (ağdan bağımsız; saat ve rastgele kaynağı enjekte edilir). `Start` 6 haneli kod (`crypto/rand`, düzgün dağılım) + 32 baytlık QR sırrı üretir, önceki oturumu bitirir. `Claim` yalnız QR sırrını, `Begin` yalnız kodu kabul eder (ADR-0017: kodu ele geçiren SAS'ı atlayamaz). Sırlar sabit zamanlı karşılaştırılır; hatalı denemeler **oturumun** sayacından düşer (5 → oturum biter, yeniden bağlanmak sıfırlamaz). Süre 5 dk; bitmiş oturum sonraki çağrılara nedenini (`ErrExpired`, `ErrTooManyAttempts`, `ErrNoSession`) döner.
- **`Flow`:** `Begin`'in döndürdüğü SAS akışı; yalnız onu başlatan bağlantı ilerletir. `Reveal(nc)` Na'yı açıklar, SAS'ı hesaplar, `sasPending` olayı yayar. `Confirm(ctx)` PC kararını (`Manager.Decide`) bekler — karar önce gelirse 1 tamponlu kanalda saklanır; ret, `ctx` zaman aşımı, `Cancel`/`Start` oturumu bitirir. `Abort` bağlantı kopunca çağrılır; eski bir akış yeni oturumu etkilemez (`m.sess != f.s` denetimi).
- **Olaylar:** `Events()` tek tüketicili, 64 tamponlu kanal (yönetim kanalı tüketir; dolarsa olay düşer, eşleştirme hiç bloklanmaz).

### `cmd/rc-service`

- `main` önce `svc.IsWindowsService()` ile servis yöneticisi tarafından başlatılıp başlatılmadığına bakar; öyleyse doğrudan servis olarak çalışır (kurulumda servis komutuna `run` argümanı da verilir).
- Değilse `parseCommand` (`cli.go`) alt komutu seçer. Hatalar `userMessage` ile Türkçe kullanıcı mesajına çevrilir: yönetici değil → "Bu komut yönetici olarak çalıştırılmalı", zaten kurulu → "Servis zaten kurulu", kurulu değil → "Servis kurulu değil". Çıkış kodları: 0 başarı, 1 işlem hatası, 2 kullanım hatası.
- `runService` log dosyasını açar (debug'da konsola da yazar) ve `service.Run`'ı `service.Idle` worker'ı ile çağırır.

### `internal/service`

- **`handler.Execute`** — Windows servis yöneticisinin çağırdığı yaşam döngüsü: `StartPending` → worker'ı goroutine'de başlat → `Running` ("servis başladı" + sürüm logu) → `Stop`/`Shutdown` gelince `StopPending`, `ctx` iptal, worker'ın dönmesini bekle, "servis durdu". Worker kendiliğinden hatayla dönerse çıkış kodu 1 (servis yöneticisi kurtarma ayarına göre yeniden başlatır).
- **`Worker`** — `func(ctx, log) error`: servisin asıl işi; Faz 1'den itibaren `agent.Run`. Durdurmada worker en fazla 10 sn beklenir (aşılırsa çıkış 1); durdurma istenmeden dönen worker — `nil` dahil — hatadır (çıkış 1 → kurtarma yeniden başlatır). Bu ayrım sayesinde yaşam döngüsü, Windows servis yöneticisi olmadan birim testlerle denenebiliyor (`handler_test.go`).
- **`Install`** — otomatik başlangıç, görünen ad/açıklama, kurtarma: hata halinde 5 sn sonra yeniden başlat (3 kez, sayaç 24 saatte sıfırlanır), ardından başlatır. `SetRecoveryActionsOnNonCrashFailures(true)` da ayarlanır: worker hatayla dönünce `Execute` çıkış kodu 1 ile *temiz* durur ve bu bayrak olmadan servis yöneticisi yeniden başlatmaz. Ardından güvenlik duvarına gelen kural ekler (`Remote Control Agent`, TCP `<port>`, **yalnız Private profil**, program = exe). Başlatmadan önceki bir adım başarısız olursa servis kaydı ve kural geri alınır. **`Uninstall`** — durdurur (en fazla 15 sn bekler), siler, kuralı ve olay günlüğü kaynağını kaldırır. Yalnız `ERROR_SERVICE_DOES_NOT_EXIST` → `ErrNotInstalled`; servis zamanında durmazsa veya silinmek üzere işaretliyse `ErrMarkedForDelete` ("bilgisayarı yeniden başlatın"). Tipli hatalar: `ErrAccessDenied`, `ErrAlreadyInstalled`, `ErrNotInstalled`, `ErrMarkedForDelete`.
- **Bilinen sınırlama:** `Install`/`Uninstall` yönetici yetkisi ister; birim testleri yoktur, elle doğrulanır (Faz 0 Task 6 Adım 6).
- `Run(isDebug, log, worker, onSessionChange)`: servis `AcceptSessionChange` bildirir; her `SessionChange` isteği `onSessionChange`'i çağırır (konsol/debug modunda bildirim yoktur).

### `internal/paths`, `internal/logging`

- `paths.DataDir()` → `%ProgramData%\RemoteControl` (`ProgramData` boşsa hata), `paths.LogDir()` → `…\logs`. Unicode klasör adları korunur (test: `TestDataDirUnicode`).
- `logging.Open(path, extra...)` — klasörü oluşturur, dosyanın sonuna ekler; `extra` yazıcılara da aynı satırları gönderir.
- **Log dosyası:** `logging.Open` dosyayı `secdir.OpenAppend` ile açar — log yolu sembolik bağ veya sabit bağ (hard link) ise reddeder; böylece SYSTEM yetkisiyle başka bir dosyaya yazdırılamaz.

### `internal/secdir`

- **Neden:** Standart kullanıcılar `%ProgramData%` altında klasör açabilir. Servis kurulmadan önce açılmış bir `RemoteControl` klasörü veya bağlantılı bir log dosyası, LocalSystem servisini saldırganın seçtiği yere yazdırmak için kullanılabilirdi (Faz 0 gözden geçirmesi, Önemli #4). Token ve sertifika bu klasörde duracağı için önce bu kapatıldı.
- **`Ensure(path, opt)`:** Klasör yoksa `O:BA D:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)` ile oluşturur (yalnız SYSTEM ve Administrators; devralma kapalı). Varsa: reparse point (junction/symlink) veya klasör değilse ya da sahibi SYSTEM/Administrators değilse `ErrUntrustedDir`. Ardından **tüm alt öğeler** (özyinelemeli; bağlantıların içine inilmez) denetlenir: herhangi biri reparse point ise veya sahibi izinli değilse yine `ErrUntrustedDir` — klasör önceden standart kullanıcıların dosya bırakabildiği izinlerle var olmuş olabilir (Faz 0) ve bırakılmış `paired.json`/kimlik dosyaları DACL yeniden uygulansa da sahiplerinde kalırdı. Güvenilirse korumalı DACL'yi yeniden uygular. Belirteç `BA` sahibini atayamazsa (`ERROR_INVALID_OWNER`) sahipsiz SDDL ile yeniden dener.
- **`OpenAppend(path)`:** `FILE_FLAG_OPEN_REPARSE_POINT` ile açar; tutamaç reparse point ise veya `NumberOfLinks > 1` ise `ErrUntrustedFile`.
- **`WriteFileAtomic(path, data, extraACE)`:** Geçici dosyaya yazar, `MoveFileEx` ile yerine taşır. `extraACE` (ör. `admin.token` için `(A;;FR;;;IU)`) `SetNamedSecurityInfo` + `UNPROTECTED_DACL_SECURITY_INFORMATION` ile eklenir — `CreateFile`'a açık DACL verilince Windows klasörden devralınan ACE'leri eklemiyor (testle görüldü).
- **Testler:** `Options.ExtraSDDL`/`AllowedOwners` ile geçerli kullanıcıya izin verilerek yönetici olmadan çalışır. Junction testi yetki istemez; sembolik bağ testi Geliştirici Modu kapalıysa atlanır.
- **Başlangıç (`cmd/rc-service`):** Servis `DataDir` ve `logs` için `Ensure` çağırır; başarısızsa mesaj Windows olay günlüğüne (kaynak `RemoteControlAgent`, `install` kaydeder, `uninstall` siler) ve stderr'e yazılır, çıkış 1. `debug` modu yönetici yetkisi ister: yöneticisiz çalışma klasörü kullanıcı sahipli oluşturur ve servis onu güvenilmez sayardı.

### `internal/server` — kontrol kanalı (`control.go`, `conn.go`, `registry.go`)

- **Kütüphane:** `github.com/coder/websocket` (bağlam tabanlı, eşzamanlı yazmaya uygun, okuma sınırı destekli).
- **Bağlantı yaşam döngüsü:** `Accept` → okuma sınırı `MaxMessageBytes` (aşılırsa kütüphane bağlantıyı kapatır) → `hello` gelene kadar her okuma `HelloTimeout` (10 sn) ile sınırlı → döngü. Döngü bitince (kopma/kapatma): süren SAS akışı `Flow.Abort` ile bitirilir, bağlantı iptal kaydından çıkarılır.
- **Kapı:** İlk istek `hello` değilse `invalid_message` + kapat; çözülemeyen ilk mesaj da kapatır. `hello`'dan sonra çözülemeyen mesaj → `invalid_message` (`id: 0`), bağlantı açık kalır. İkili çerçeve ve geçersiz UTF-8 aynı şekilde. Kumandadan gelen yanıt/olaylar yok sayılır. Eşleşmemiş bağlantı yalnız `hello` + `pairing.*`; `device.info` → `unauthorized`; bilinmeyen → `unknown_method`.
- **`hello`:** sürüm ≠ 1 → `unsupported_version` + kapat. Token geçerliyse bağlantı eşleşmiş sayılır ve `lastSeenAt` güncellenir; geçersizse `tokenRejected: true`. İkinci `hello` → `invalid_params`.
- **Eşleştirme:** `pairing.claim`/`begin`/`reveal` sırayla işlenir. `pairing.confirm` ayrı goroutine'de PC kararını bekler (`ConfirmTimeout` 120 sn) — okuma döngüsü sürdüğü için bağlantı koparsa bağlam iptal olur ve akış biter. Başarıda `complete`: token (`identity.RandomToken`) → `store.Add` (yalnız özet) → bağlantı eşleşmiş. Hata eşlemesi `pairingErr` (§5.1 tablosu); yanlış sırda `data.remainingAttempts`.
- **İstemci alanları:** `clientId` ≤ 64, `clientName` ≤ 200 bayt, `platform` ∈ `android|windows`; aksi `invalid_params`.
- **`registry` / `CloseClient`:** eşleşmiş bağlantıları `clientId`'ye göre tutar; iptalde hepsini önce yetkisiz kılar, sonra `StatusPolicyViolation` ile eşzamanlı kapatır; çağıran karşı tarafı beklemez, yanıtlamayan bağlantı en çok 5 sn sonra kesilir.
- **Yazma:** tek `writeMu` (confirm goroutine'i ile döngü aynı anda yazabilir); her giden mesaj `protocol.Encode` doğrulamasından geçer.
- **Testler:** `httptest` TLS sunucusu + gerçek kimlik sertifikası; istemci parmak izini `VerifyPeerCertificate` ile sabitler (kumandanın yapacağı gibi). Kapsam: ilk-mesaj kuralı, sürüm, hello zaman aşımı, QR ve SAS uçtan uca, ret, onay zaman aşımı, kopan SAS bağlantısı, iptal, yeniden bağlanmayla sıfırlanmayan sayaç, 2 MiB çerçeve, derin JSON, 50 rastgele çerçeve.

### `internal/server` — PC kontrol metotları (`pc.go`)
- `ControlDeps` + `Power`, `SysInfo`, `Processes`, `Session` (`SessionGateway`: `Helper()`, `Changes()`). Nil olan özellik `unsupported`, yardımcı yoksa oturum gerektirenler `no_session`.
- Faz 2 metotları (`isPCMethod`) eşleşme denetiminden sonra ayrı goroutine'de işlenir (`startPC`; bağlantı başına en fazla 8, dolunca okuma döngüsü bekler) — yavaş yardımcı bağlantıyı kilitlemez.
- `capabilities()` → `device.capabilities`; `WatchCapabilities(ctx)` yardımcı gelip gidince tüm eşleşmiş bağlantılara `device.capabilitiesChanged` yayar (kayıt defteri artık `*conn` tutar).
- Eşlemeler: `power.*` → `power.Controller` (uyarıdaki ad = depodaki kumanda adı; `ErrInvalidDelay` → `invalid_params`, `ErrUnsupported` → `unavailable`); `power.lock` → `session.lock`, `power.logoff` → `session.logoff`; `system.info` → `Collector` + yardımcıdan `activeWindow` (1 sn sınır; `model` her zaman `null`); `process.kill {pid, name?}` → `ErrProtected`/`ErrAccessDenied` → `permission_denied`, `ErrNotFound`/`ErrChanged` → `invalid_params`; `audio.*` parametreleri aynen yardımcıya. Yardımcının `*protocol.Error`'ı aynen, diğer hatalar `unavailable`.

### `internal/server` — dosya metotları (`fs.go`, Faz 3)
- `ControlDeps` + `FS *fsops.FS`, `Files http.Handler`. `Handler()` `Files` varsa `/files/`'ı `/ws` ile aynı mux'a bağlar (aynı TLS dinleyicisi ve sertifika). Yetenekler: `fs.read`/`fs.write` = `FS` varsa `available`, yoksa `unsupported`; `fs.recycle` = yardımcı varsa `available`, yoksa `no_session`.
- `fs.*` metotları `pcMethodSet`'te: eşleşme denetiminden sonra Faz 2 metotları gibi ayrı goroutine'de (`dispatchFS`). Hata eşlemesi `fsErr`: `ErrInvalidPath` → `invalid_params`, `ErrForbidden`/`ErrAccessDenied` → `permission_denied`, `ErrNotFound` → `not_found`, `ErrExists` → `conflict`, diğerleri `internal` (loglanır).
- `fs.list` yanıtı `fitListing` ile tek mesaja sığdırılır (§1, 1 MiB − 4 KB zarf payı; ikili aramayla en uzun sığan önek, `truncated: true`) — uzun adlı çok girdili klasörde 10 000 girdi 1 MiB'yi aşabiliyordu.
- `fs.stat` sonucu girdi + çözülmüş `path`; `fs.roots` `separator: "\\"`; `fs.mkdir`/`fs.rename`/silme kumanda adıyla loglanır.
- **`fs.delete`:** 1–500 yol. `permanent: true` → yol başına `FS.DeletePermanent`, sonuç `{path, ok, code?}`. `permanent: false` → yardımcı yoksa istek bütünüyle `unavailable` + `data.reason: "no_session"` (dosyaya dokunulmaz); varsa her yol `ResolveEntry(write)` ile çözülür, yasak/geçersiz olanlar yardımcıya **hiç gitmeden** sonuç alır, kalanlar çözülmüş yollarıyla tek `fs.recycle` çağrısında gider; yanıt kumandanın yazdığı yollarla döner.

### `internal/server` — yönetim kanalı (`admin.go`) ve ortak yazıcı (`wire.go`)

- **`AdminServer`** ([ADR-0019](../../docs/adr/0019-local-admin-channel.md)): `/admin`; `Authorization: Bearer <admin.token>` yoksa/yanlışsa WebSocket yükseltmesinden **önce** HTTP 401 (sabit zamanlı karşılaştırma). `hello` gerekmez; yalnız `admin.*` metotları (dış kanal metotları burada `unknown_method`). Dinleyicinin `127.0.0.1`'e bağlanması `agent.Run`'ın işi.
- **Metotlar:** `start` → `pairing.Manager.Start` + `QRUri` (6 haneli kodu **içermez**, yalnız QR sırrı) + `expiresAt` (RFC 3339 UTC); `cancel`; `decide` (bekleyen SAS yoksa `invalid_params`); `devices.list` (token özeti dışarı verilmez); `devices.revoke` → depodan sil + `ControlServer.CloseClient`.
- **`Run(ctx)`:** `Manager.Events()`'in tek tüketicisi; olayları bağlı tüm yönetim istemcilerine `admin.pairing.sasPending|completed|failed` olarak yayar.
- **`wire`:** kontrol ve yönetim bağlantılarının ortak, kilitli yazıcısı (`sendResult`, `sendError`, `sendEvent`).

### `internal/netutil`

- **`PrimaryIPv4()`:** varsayılan rotanın yerel adresi (`192.0.2.1`'e UDP "bağlantısı" — paket gönderilmez); loopback/link-local ise hata. QR URI'deki `host` budur.

### `internal/agent`

- **`Run(ctx, log, opt)`** — servisin worker'ı. Sıra: `secdir.Ensure` → `config.Load` → kimlik → eşleşmiş cihaz deposu → yönetim token'ı → dinleyiciler (dış: `tls.Listen`, TLS ≥ 1.2, varsayılan `:47800`; yönetim: **yalnız loopback** — başka adres verilirse başlamaz) → `AdminServer.Run` (olay yayını) → mDNS (hata yalnız uyarı: elle IP ile ekleme yine çalışır) → `OnReady`.
- **Kapanış:** `http.Server.BaseContext` ajan bağlamından türer; WebSocket'e yükseltilen bağlantılar `Shutdown` tarafından izlenmediği için bu sayede onlar da iptalde kapanır. `Shutdown` 5 sn ile sınırlı.
- **`OSVersion()`** — kayıt defterinden "Windows 11 Pro (26200)"; `ProductName` Windows 11'de de "Windows 10" yazdığı için derleme ≥ 22000 ise düzeltilir.
- Faz 3: `Options.DisableFS` (dosya erişimi kapalı) ve `FSAllowed` (yalnız bu kökler; `rc-testagent --fs-root`). `fileSystem(opt)` (`files.go`): `Forbidden` = `DataDir` (kimlik anahtarı, `paired.json`, `admin.token` telefondan okunamaz — `TestDataDirForbidden` gerçek `Run` + QR eşleştirmesiyle 403'ü doğrular), `ReadOnly` = çalışan ikilinin klasörü. `/files` işleyicisi `PairedStore.FindByToken` ile doğrular; yarım yükleme kaydı `DataDir\uploads.json`; `Cleanup` başlangıçta ve 24 saatte bir. Kısayollar için `profileDir`: konsol oturumunun token'ından (`WTSQueryUserToken`, yalnız SYSTEM) profil, yoksa `LogonUI\LastLoggedOnUserSID` → `ProfileList`.
- Faz 2: `Options.DryRunPower` (güç yalnız loglanır; `rc-testagent` her zaman açık — `powerOS` testli), `HelperExe` (boşsa oturum yöneticisi yok), `SessionEvents` (servis `SessionChange` → `Manager.Notify`). `Run` oturum yöneticisi durmadan dönmez.

### `internal/discovery`

- **`Announce`** — `github.com/libp2p/zeroconf/v2` (bakımı süren çatal; `grandcat/zeroconf` 2019 tarihli bağımlılıklar getirdiği için seçilmedi) ile `_rcontrol._tcp`; örnek adı = cihaz adı (63 bayta kırpılır). **`TXT`** — `v`, `id`, `name`, `platform=windows`, `fp`; her dize ≤ 255 bayt, UTF-8 karakter sınırında kırpılır.

### `cmd/rc-testagent` (yalnız geliştirme)
- Faz 5: `--screen-fake` ekran yayınını gerçek `Stream` (pion) ama sahte yardımcıyla açar (`screen/fake.go`: 1280×720 "FAKE1" monitörü, `configure` → `encoder: fake`, 30 fps sentetik SPS/PPS/IDR + P döngüsü, giriş yok sayılır, parola `test-parola`, `prompt` hep onaylanır). `--elevation-method password|prompt` başlamadan `config.json`'a yazar. Birlikte çalışma testleri Go ajanını bununla başlatır.

- Ajanı servis olmadan, geçerli kullanıcının klasöründe çalıştırır (`secdir` sahiplik denetimi kullanıcıya izin verir). Varsayılan `127.0.0.1` dinler (0.0.0.0 güvenlik duvarı izni penceresi açardı), mDNS kapalı. Hazır olunca tek satır JSON (`port`, `adminPort`, `fingerprint`, `code`, `qrSecret`, `adminToken`…) yazar; `--auto-approve` SAS'ı PC adına onaylar; `--fs-root <klasör>` dosya erişimini yalnız o köke açar (verilmezse dosya yetenekleri `unsupported`); stdin kapanınca durur. `rc_core` birlikte çalışma testi bunu kullanır.

### `internal/identity`

- **`LoadOrCreate(dir)`:** `device.json` (`deviceId` UUID v4, `deviceName` = bilgisayar adı), `cert.pem` (ECDSA P-256, kendinden imzalı, CN `rcontrol-<deviceId>`, 20 yıl), `key.dpapi` (PKCS#8 özel anahtar, **makine kapsamlı DPAPI** ile şifreli — debug/test kullanıcısı ve SYSTEM aynı dosyayı çözebilir; dosyanın kendisini secdir DACL'si korur). Parmak izi = SHA-256(DER).
- **Bilerek sessiz yeniden üretim yok:** Üç dosyadan biri eksik/bozuksa `ErrCorruptIdentity` (mesaj, silinecek dosyaları söyler). Yeniden üretmek eşleşmiş kumandaların sabitlediği parmak izini bozardı; kullanıcı bunu bilerek yapmalı.
- **Yazma sırası:** anahtar → sertifika → `device.json`; yarıda kalan kurulum "eksik dosya" olarak görünür.
- **`LoadOrCreateAdminToken(dir)`:** `admin.token` (43 karakter base64url) — ek ACE `(A;;FR;;;IU)`: oturum açmış kullanıcılar okuyabilir (ADR-0019). **`RandomToken()`** eşleştirme token'ları için de kullanılır.

### `internal/store`

- **`PairedStore`:** `paired.json` — `{clientId, name, platform, tokenHash, pairedAt, lastSeenAt}`. Token'ın yalnız SHA-256 hex özeti saklanır; `FindByToken` özetleri sabit zamanlı karşılaştırır. Aynı `clientId` yeniden eşleşince eski token geçersiz olur. `commit` önce diske yazar, başarılıysa belleği günceller. Bozuk dosya hata verir (sessizce boş liste dönmez — iptal edilmiş cihazların geri gelmesini önler). `Remove` `(bool, error)` döner.

### `internal/config`

- **`Load(path)`:** `config.json` → `{port, adminPort}`; varsayılan 47800/47801; aralık dışı veya eşit portlar hata.

### `internal/version`

- `Version = "0.1.0"` — iki ikili dosya ortak kullanır.

### `internal/power` — güç denetleyicisi
- `Controller`: `Schedule(action, delay, force, requester)` (0–600 sn; bekleyen istek önce iptal edilir; Windows uyarı metni `Message`), `Cancel`, `State` (süresi geçen bekleyen kendiliğinden düşer), `Suspend` (`SuspendDelay` = 1 sn sonra, yanıt önce gitsin diye), `HibernateAvailable`. Oturumu kapatma ve kilit burada değil, oturum yardımcısında.
- `OS` arayüzü: `WindowsOS` (SeShutdownPrivilege; `InitiateSystemShutdownExW` — `InitiateShutdownW` gecikmede `FORCE_SELF`, oturum açıkken `FORCE_OTHERS` istediği için kullanılmaz; argümanlar `systemShutdownArgs`, `AbortSystemShutdownW` — 1116 → `ErrNoPending`, `SetSuspendState`, `GetPwrCapabilities` S4 + hiberfile) ve `DryRunOS` (yalnız loglar; `rc-testagent` ve testler).
- Testler yalnız sahte OS ve sahte saatle; gerçek kapatma çağrısı yapılmaz.

### `internal/sysinfo` — sistem bilgisi
- `Collector.Collect(ctx)` → `Info` (§5.5 JSON). `gopsutil/v4` (WMI'sız yollar): `mem`, `cpu.Times` (yüzde iki örnek farkından; önceki örnek 10 sn'den eskiyse 250 ms arayla ikinci örnek), `cpu.Info` (model, önbellekli), `disk` (ortamsız sürücüler atlanır), `net.IOCounters` (hız önceki çağrıya göre; sayaç sıfırlanırsa 0), `host.Uptime`. Pil `GetSystemPowerStatus`, birim adı `GetVolumeInformation` (`platform_windows.go`).
- `activeWindow` burada hep `nil`; sunucu yardımcıdan doldurur.

### `internal/process` — işlemler
- `Manager.List(ctx)`: tek Toolhelp anlık görüntüsü + işlem başına `OpenProcess(QUERY_LIMITED)` → `GetProcessTimes`, `K32GetProcessMemoryInfo` (çalışma kümesi), `ProcessIdToSessionId`. CPU yüzdesi önceki listeye göre (PID + oluşturma zamanı anahtarı, yeniden kullanılan PID karışmaz).
- `Kill(pid, expectName)`: sırayla korunan PID (0, 4, kendi, verilenler) → `ErrProtected`; açılamaz: 87 → `ErrNotFound`, 5 → `ErrAccessDenied`; çıkmış → `ErrNotFound`; `expectName` verilmiş ve şu anki addan farklı (büyük/küçük harf duyarsız; PID yeniden kullanılmış) → `ErrChanged`; ajan exe adı (`rc-service/rc-session/rc-testagent.exe`) → `ErrProtected`; `IsProcessCritical` doğrulanamaz → hata, kritik → `ErrProtected`; sonra `TerminateProcess`. Testler sonlandırma fonksiyonunu sahteyle değiştirir (kritik işlem asla gerçekten denenmez).

### `internal/ipc` — servis ↔ yardımcı named pipe
- `RandomName()` → `\\.\pipe\rcontrol-session-<32 hex>`. `Listen(name, userSID)`: `FILE_FLAG_FIRST_PIPE_INSTANCE`, tek örnek, `PIPE_REJECT_REMOTE_CLIENTS`, overlapped; DACL `D:P(A;;GA;;;SY)(A;;0x12008b;;;<kullanıcı>)` — kullanıcı yeni boru örneği açamaz.
- `Listener.Accept(ctx, expectPID)`: `ConnectNamedPipe` (ctx ile iptal: `CancelIoEx`), `GetNamedPipeClientProcessId` ≠ beklenen → bağlantıyı keser, `ErrPeerMismatch`. Başarılıysa tutamaç `os.NewFile` ile Go poller'ına geçer (Close bekleyen okumayı keser).
- `Conn.Call(ctx, method, params)`: 4 bayt LE uzunluk + protokol zarfı (`frame.go`, ≤ 1 MiB); `Timeout` (varsayılan 5 sn) → `ErrTimeout`; bağlantı kapanınca bekleyenler hemen `ErrClosed`; yardımcının hata yanıtı `*protocol.Error`. Yardımcıdan gelen istek/olay yok sayılır, bozuk çerçeve bağlantıyı keser.
- `Dial(name, checkServer)`: `GENERIC_READ|FILE_WRITE_DATA`, `SECURITY_IDENTIFICATION`; `GetNamedPipeServerProcessId` + `GetNamedPipeServerSessionId` (kernel32'den; `x/sys`'te yok) → `ServerInfo{PID, SessionID}` → `checkServer` (üretimde `ServerInSession0`: oturum 0 değilse ret). Oturum **borudan** okunur, sunucu süreci açılmaz: standart kullanıcıdaki `rc-session` SYSTEM servisinin sürecini sorgulayamaz (`ProcessIdToSessionId` "Erişim engellendi" verir — Faz 2 elle demosunda yakalandı). `ClientConn.Serve(ctx, Handler)`: her isteği kendi goroutine'inde işler.
- `protocol.Error` artık `error` arayüzünü uygular.

### `internal/fsops` — yol denetimi ve dosya işlemleri
- [ADR-0023](../../docs/adr/0023-file-system-access-scope.md), protokol §5.8. Servis SYSTEM olarak her yerel sürücüye erişir; tek koruma bu paketin yol denetimidir.
- **Biçim (`cleanPath`, `path.go`):** yalnız `X:\…` mutlak yolu; `/` → `\`; göreli, `C:göreli`, `\kök`, UNC, `\\?\`, `\\.\`, NUL, `..`/`.` bileşeni, akış adı (`:`), Windows'un sessizce kırptığı **sondaki nokta/boşluk** → `ErrInvalidPath`. Sondaki nokta kuralı önemlidir: `RemoteControl.` Windows'ta `RemoteControl`'e açılır ve sözlüksel denetimi atlatırdı.
- **Kökler (`Options`):** `Forbidden` (her işlem; ajanın veri klasörü), `ReadOnly` (yazma; kurulum klasörü), `Allowed` (boş değilse yalnız bunlar; `rc-testagent --fs-root`). `New` kökleri hem temizlenmiş hem bağları çözülmüş biçimleriyle saklar. Karşılaştırma büyük/küçük harf duyarsız, bileşen sınırında (`Gizli` ≠ `GizliDegil`).
- **`Resolve(p, write)`:** okunacak/listelenecek/indirilecek nesne — önce sözlüksel denetim, sonra `CreateFile(FILE_READ_ATTRIBUTES, BACKUP_SEMANTICS)` + `GetFinalPathNameByHandle` ile **tüm bağlar izlenerek** gerçek yol ve yeniden denetim. Junction veya 8.3 kısa adla yasak köke ulaşma böylece yakalanır. Ağ yolu (`\\?\UNC\`) → `ErrForbidden`.
- **`ResolveEntry(p, write)`:** girdinin kendisi üzerinde çalışan işlemler (silme, ad değiştirme, oluşturma, stat): üst klasör çözülür, son bileşen `FILE_FLAG_OPEN_REPARSE_POINT` ile **izlenmeden** açılıp uzun adına çevrilir (kısa adla yasak klasörü silme engellenir); yoksa üst klasör + ad döner. Sürücü kökü girdi değildir.
- **İşlemler (`ops.go`):** `FindFirstFile`/`FindNextFile` ile tek geçişte öznitelik, boyut, zaman ve yeniden ayrıştırma etiketi. Yalnız `IO_REPARSE_TAG_SYMLINK` ve `MOUNT_POINT` "bağ"dır (`type: link`, `linkTarget` hedefe `os.Stat` ile); OneDrive yer tutucuları gibi diğer etiketler normal dosya/klasör. `List` gizlileri `showHidden` ile süzer, `MaxEntries`'te (10 000) keser. `Mkdir`/`Rename` hedef varsa `ErrExists` (yalnız harf değişimi aynı dosyadır), `MoveFileEx(…, 0)` üzerine yazmaz. `DeletePermanent` salt okunur özniteliği kaldırarak özyinelemeli siler, **bağların içine inmez** (bağ `RemoveDirectory`/`DeleteFile` ile kaldırılır).
- **`Roots()`:** `GetLogicalDrives` → sabit ve ortamı olan çıkarılabilir sürücüler (`Etiket (C:)`, boş etikette "Yerel Disk"/"Çıkarılabilir Disk", `GetDiskFreeSpaceEx`); ardından `ProfileDir` altındaki var olan Desktop/Documents/Downloads ("Masaüstü", "Belgeler", "İndirilenler"). `Allowed` varsa yalnız izinli kökler.
- **Hata eşlemesi (`mapErr`):** dosya/yol yok, sürücü hazır değil → `ErrNotFound`; erişim reddi, paylaşım/kilit ihlali, yazma koruması, boş olmayan klasör → `ErrAccessDenied`; var → `ErrExists`; geçersiz ad → `ErrInvalidPath`.
- **Testler:** tümü `t.TempDir()` içinde; junction'lar `mklink /J` ile (yönetici gerekmez). 8.3 testi birimde kısa adlar kapalıysa atlanır.

### `internal/transfer` — `/files` aktarımı
- Protokol §9, [ADR-0022](../../docs/adr/0022-file-transfer-protocol.md). `New(fs, auth, Options)` bir `http.Handler`'dır; kontrol sunucusu onu `/ws` ile aynı TLS dinleyicisinde `/files/` altına bağlar (Task 5).
- **Kimlik:** `Authorization: Bearer <token>` → `auth(token)` (üretimde `PairedStore.FindByToken`, her istekte — iptal edilen cihaz bir sonraki istekte 401). Log satırı (`aktarım`) yöntem, uç nokta, yol, kumanda kimliği ve durumu yazar; `Authorization` asla yazılmaz.
- **Eşzamanlılık:** kumanda başına `MaxPerClient` (4) süren `GET`/`PUT`; fazlası 429. `HEAD` sayılmaz.
- **İndirme (`download.go`):** `Resolve` (bağlar izlenir, yasak kökler) → `os.Open` → `http.ServeContent` (tek aralık, `If-Range`, 416). `ETag` = `"<boyut hex>-<mtime ns hex>"`; dosya değişince `If-Range` uyuşmaz ve tam içerik (200) gider. `Content-Type` sabit `application/octet-stream`, `Content-Disposition` RFC 5987 adıyla. Klasör → 400.
- **Yükleme (`upload.go`):** `HEAD` (`uploadOffset`) `.rcpart` boyutunu verir; `overwrite` parametresi varsa PUT'un çakışma denetimini (kilit, hedef var/klasör) önceden yapar → 409 (PUT hatası gövde okunmadan geldiği için istemci onu göremeyebilir). PUT: `ResolveEntry(path, write)` (üst klasör yoksa 404). Hedef başına kilit (`busy`: sahibi kumanda + bitiş kanalı, büyük/küçük harf duyarsız; `waitFree`/`free`): başka kumandanın aynı hedefe yüklemesi → hemen 409; **aynı kumandanın** yeni HEAD/PUT'u süren eski yüklemenin bitmesini `SameClientWait` (3 sn) bekler — Duraklat → hemen Devam et'te kesilen PUT ajanda henüz kapanmamış olabilir; bitmezse 409. HEAD de aynı kumandada bekler, ofset eksik okunmaz. Hedef var ve `overwrite=0` (veya klasör) → 409. `<hedef>.rcpart` gizli öznitelikle açılır; `Content-Range` yoksa baştan (kesilir), varsa başlangıç diskteki `.rcpart` boyutuna eşit olmalı (değilse 409 + doğru `Upload-Offset`), toplam `size`'a eşit olmalı. Gövde `size-start+1` baytla sınırlı okunur: fazlası → `.rcpart` silinir, 400. Okuma yarıda koparsa yazılan baytlar `Sync` edilir ve kalır. Son bayt gelince `MoveFileEx(WRITE_THROUGH [+ REPLACE_EXISTING])`, gizli öznitelik kaldırılır → 201; eksikse 204 + `Upload-Offset`.
- **Kayıt ve temizlik (`cleanup.go`):** `partIndex` (`IndexPath`, JSON) ajanın oluşturduğu `.rcpart` yollarını ve bildirilen toplam boyutu tutar — devamda boyut değişmişse 400; temizlik diskleri taramak yerine kayda bakar. `Cleanup()` süren yüklemelere dokunmadan `StaleAfter` (24 sa) boyunca değişmemiş `.rcpart`'ları siler, olmayanları kayıttan düşer.
- **Testler:** `httptest` + geçici klasör; 3 GiB seyrek dosyada 2,5 GiB ofsetli aralık; bloklanan gövdelerle (`io.Pipe`) eşzamanlılık ve aynı hedef kilidi (aynı kumandanın HEAD/PUT'u kesilen PUT'u bekler, başka kumanda hemen 409); sahte saatle temizlik ve kaydın yeni işleyicide okunması; token'ın loga girmediği.

### `internal/ipc` — ekran yardımcısı boruları (Faz 5)
- `ListenSystemOnly(ad)`: yalnız SYSTEM (`D:P(A;;GA;;;SY)`), ekran yardımcısı SYSTEM belirteciyle bağlanır. Adlar `RandomScreenName()` / `RandomMediaName()`.
- `Conn.Notify(metot, params)`: olay zarfı (`id`'siz); `ClientConn.Serve` bildirimleri okuma döngüsünde **sırayla** işler, yanıt yazmaz (giriş olaylarının sırası korunur). `Call` ctx'te son tarih varsa onu kullanır (`screen.confirm` 60 sn).
- Medya borusu: `ListenMedia` → `MediaListener.Accept(ctx, pid)` → `MediaReader.Next()` (tür, yük); `DialMedia` → `MediaWriter` (`WriteVideo`, `Write` = io.Writer, `WriteEvent`). Çerçeve 1 bayt tür + 4 bayt LE uzunluk + ≤ 1 MiB yük.

### `internal/screen/input` — giriş eşleme (Faz 5)
- `Parse(b)`: §10; ≤ 4096 bayt, nesne, `t` bilinmeli; `x`/`y` sayı (0–1'e sıkıştırılır), `dx`/`dy` tam sayı, `down` boolean, `b` ∈ left/right/middle, `code` `Keys`'te, `text` ≤ 64 karakter. Geçersiz → `false` (yok sayılır).
- `Keys`: W3C `code` → `{VK, Scan (set 1), Ext (E0)}`; harfler, rakamlar, F1–F24, oklar, gezinme, değiştiriciler, noktalama, Numpad.
- `Mapper.Apply`: `move` → `X + round(x·(W−1))` (monitör sanal masaüstü pikseli, negatif olabilir). Basılı tuş/düğmeler basılış sırasıyla tutulur; basılı olmayanın bırakılması yok sayılır; `ReleaseAll` (ve `releaseAll` olayı) ters sırayla bırakır. `Allow` false ise olay uygulanmaz ve `Blocked()` true — basılı olanın bırakılması yine uygulanır (takılı tuş kalmaz).
- `SendInputInjector`: `MOUSEEVENTF_ABSOLUTE|VIRTUALDESK` (0–65535, `SM_*VIRTUALSCREEN`), tuşlar `KEYEVENTF_SCANCODE` (+`EXTENDEDKEY`), metin `KEYEVENTF_UNICODE`. `SetDPIAware()` → `PER_MONITOR_AWARE_V2`. Testler sahte `Injector` ile; gerçek `SendInput` çağrılmaz.

### `internal/screenhelper` ve `rc-session --screen` — ekran yardımcısı (Faz 5)
- Servis yayın başında `rc-session --screen --pipe <kontrol> --media <medya>`'yı kullanıcı oturumunda **SYSTEM** belirteciyle başlatır ([ADR-0028](../../docs/adr/0028-secure-desktop-and-uipi.md)); kip SYSTEM değilse ya da boru önekleri yanlışsa çıkış 2. Log `%ProgramData%\RemoteControl\logs\screen.log`. Açılışta `SetDPIAware` (fiziksel piksel) ve `KeepDisplayOn` (`ES_CONTINUOUS|SYSTEM|DISPLAY_REQUIRED`; kapalı ekran yakalanamaz).
- `Helper.Handle`: `screen.monitors` (DXGI, ilk bağdaştırıcının çıkışları = ddagrab `output_idx`), `screen.configure {monitor, quality}` → yakalama yeniden başlar, kodlayıcı açılınca (≤ 5 sn) `{encoder, width, height}` (açılmadıysa `encoder: ""`), `screen.setApproved {approved}`, bildirim `screen.input` (§10, giriş iş parçacığına sıralı).
- `Helper.Run`: her `Poll`'da (250 ms) giriş masaüstü (`OpenInputDesktop` + `UOI_NAME`; Winlogon/Screen-saver güvenli, okunamazsa güvenli sayılır). Değişince yakalama durur, giriş iş parçacığı `SetThreadDesktop` ile taşınır, `desktopChanged {secure}` olayı, yakalama `winsta0\<ad>`'da yeniden başlar. Onaysız güvenli masaüstünde yakalama başlamaz, bir kez `elevationRequired {secure_desktop}`. Yakalama hatasında `Retry` (1 sn; hiç kodlayıcı yoksa 10 sn) sonra yeniden denenir.
- Giriş kapısı (`Mapper.Allow(olay)`): onay varsa her şey; yoksa güvenli masaüstünde, ön plan penceresinin süreci High bütünlükteyse ya da — düğme basma ve tekerlekte — imlecin altındaki üst düzey pencere (`WindowFromPoint` → `GetAncestor(GA_ROOT)`) High bütünlükteyse (`TokenIntegrityLevel`; okunamazsa yükseltilmiş sayılır) engellenir. SYSTEM'in `SendInput`'u UIPI'ye takılmadığı için arka plandaki yönetici penceresi de korunur ve `elevationRequired {elevated_window}` en çok 5 sn'de bir.
- Kontrol borusu kapanınca: önce giriş iş parçacığı kuyruğu boşaltıp `ReleaseAll` yapar, sonra yakalama durur (FFmpeg iş nesnesiyle ölür; durdurma takılsa da tuşlar bırakılmış olur) (uygulanamayan bırakmalar `basılı tuşlar bırakılamadı` uyarısıyla loglanır), süreç çıkar.
- Teşhis (tıklama kayması incelemesi): `screen.configure`'da seçilen monitör, monitör listesi ve `Deps.Diagnose` (`DisplayDiagnostics`: süreç DPI farkındalığı, sanal ekran, imleç, bütün DXGI bağdaştırıcıları ve çıkışları, her çıkışın etkin DPI'ı) `screen.log`'a yazılır; uygulanan her düğme olayı `tıklama` satırıyla son `move` hedefi (`Mapper.LastTarget`) ve gerçek imleç konumu (`Deps.Cursor` = `GetPhysicalCursorPos`) ile loglanır. Testler sahte masaüstü, kapı, yakalayıcı, enjektör ve saatle; Windows sorguları yalnız okuma testiyle.

### `internal/screen` — WebRTC yayını (Faz 5)
- `NewStream(cfg)`: pion `PeerConnection`; yalnız H.264 (`profile-level-id=42e01f`, `packetization-mode=1`, PT 102; NACK/PLI/REMB geri bildirimi, varsayılan önleyiciler), `SetNetworkTypes(UDP4)`, `ICEMulticastDNSMode=QueryOnly`, `SetICETimeouts(5 sn, 5 sn, 2 sn)` → 5 sn sessizlikte `disconnected`, 10 sn'de `failed`. İz `TrackLocalStaticSample`; `input` DataChannel'ı (sıralı) → `OnInput`. Gönderici RTCP'si okunur.
- `Offer()`: teklif + aday toplama bitene ya da `GatherTimeout` (2 sn) dolana kadar bekler; SDP adaylarla döner (trickle yok). `Answer(sdp)`: hatalıysa `ErrBadSDP`.
- `Pump(src)`: medya borusundan `0x01` baytları `auSplitter` ile NAL'lara ve erişim birimlerine toplanır (SPS/PPS/SEI sonraki kareyle; `first_mb_in_slice != 0` dilimi aynı karede); her kare `Sample{Duration: 33 ms}`. Bir NAL sonraki başlangıç kodu gelince tamamlandığı için en çok bir kare (33 ms) gecikme eklenir. `0x02` olayları `OnHelperEvent(ad, data)`.
- Testler aynı süreçte gerçek pion istemcisiyle (RTP, DataChannel sırası, durum) ve parçalı Annex-B ile.

### `internal/screen.Manager` ve `server/screen.go` — yayın yönetimi (Faz 5)
- `Manager.Start(ctx, owner, monitor, quality)`: FFmpeg yoksa `ErrUnsupported`; yayın varsa ya da başlatılıyorsa `ErrBusy`. Konsol oturumu `WTSGetActiveConsoleSessionId` (kullanıcı girmemiş olabilir; oturum açma ekranı da yayınlanır). `Launcher.LaunchScreen` → `screen.configure` (10 sn; yardımcı `noEncoder` bildirirse — hiçbir kodlayıcı açılmadı — `ErrNoEncoder`; `encoder` boşsa yakalama bekliyor: PC kilitli/UAC/oturum açma ekranı onaysız ya da ekran kapalı — yayın yine kurulur, `secure_desktop` isteği kumandaya gider) → `NewStream` → `Offer` → kullanıcı yardımcısına `screen.indicator {active, viewer}` (yayın `cur`'a yazılmadan önce: kapanış hep açılıştan sonra gelir) → `cur` → `Pump(medya)`. Başlatma sürerken sahibin bağlantısı koparsa (`ConnClosed` → `startAborted`) yayın `cur`'a yazılmadan kapanır. Hata yolunda akış kapanır, kontrol borusu kapanır, yardımcı 3 sn içinde çıkmazsa öldürülür.
- ICE `disconnected` (kumanda sustu): yardımcıya hemen `screen.input {releaseAll}`; yayın sürer (`failed`/`closed`'da durur).
- Durdurma (`stopActive`, tek sefer): `client` (`screen.stop`), `connection` (sahip bağlantı kapandı; olay gönderilmez), `ice` (`failed`/`closed` ya da teklif sonrası 15 sn bağlantı kurulmadı), `session_change` (konsol oturumu değişti: oturum yardımcısı değişince ve servis SessionChange'de denetlenir), `helper_exit`, `error` (servis duruyor). Sıra: akış kapanır → kontrol borusu kapanır (yardımcı tuşları bırakır) → 3 sn bekle / Kill → medya borusu kapanır → gösterge kapanır → `screen.stopped {reason}`.
- Giriş: DataChannel mesajı `input.Parse` ile doğrulanır, geçersizse düşer; geçerliyse yardımcıya `screen.input` bildirimi. Yardımcı olayları: `desktopChanged` → `screen.desktopChanged`; `elevationRequired` → `screen.elevationRequired` + `method` (`admin.settings`, varsayılan `password`); `encoderFailed` vb. yalnız günlüğe.
- `Monitors`: yayın varsa ekran yardımcısından, yoksa kullanıcı yardımcısından (DXGI); ikisi de yoksa yalnız `{index: 0, primary: true}`.
- `WindowsLauncher`: yalnız SYSTEM'e açık iki rastgele boru (`ListenSystemOnly`, `ListenMedia`), `session.LaunchSystem` (servisin belirteci `DuplicateTokenEx` → `SetTokenInformation(TokenSessionId)` → `CreateProcessAsUser`, `winsta0\default`), iki `Accept` de yardımcının PID'ini doğrular (10 sn; yardımcı erken çıkarsa beklemez).
- `server`: `screen.*` yalnız eşleşmiş bağlantı (`pcMethodSet`); `conn` `screen.Owner`'dır (`Name` = kumanda adı). Hata eşleme: busy/unsupported/not_streaming → `unavailable` + `data.reason`; SDP → `invalid_params`; kodlayıcı yok → `internal`; `monitor` 0-15, `quality` low/medium/high (varsayılan 0, medium). `device.capabilities`: `screen.view`/`screen.control` = FFmpeg varsa `available`. Bağlantı kapanınca `ConnClosed`; yardımcı değişince `SessionChanged`.
- Kullanıcı yardımcısı: `screen.indicator` gösterge penceresi (`WS_EX_TOPMOST|TOOLWINDOW|NOACTIVATE|LAYERED|TRANSPARENT`, üst orta, koyu yarı saydam, beyaz metin "● Ekranınız uzaktan izleniyor — <kumanda>", kendi iş parçacığında mesaj döngüsü); `screen.monitors` DXGI. rc-session açılışta DPI farkında (fiziksel piksel).
- Güvenlik duvarı: kurulum aynı adla ikinci kural ekler — `protocol=UDP`, port sınırı yok (pion geçici portlar), yalnız `rc-service.exe` ve Private profil. Faz 5 öncesi kurulumlarda servis yeniden kurulmalı (`rc-service uninstall` + `install`).

### Yönetici kontrolü onayı (Faz 5, `screen/elevation.go`)
- `Manager.Elevate(ctx, owner, password)`: yalnız yayının sahibi; onay yayın başınadır (yeni yayın onaysız başlar), zaten onaylıysa yalnız `screen.elevated` yeniden gider; aynı anda tek istek (`ErrElevateBusy`). Başarıda ekran yardımcısına `screen.setApproved {approved: true}` ve sahibine `screen.elevated`.
- Yöntem `config.Settings.ElevationMethod()` (her istekte okunur): `password` → `ConsoleUser(oturum)` (`WTSQuerySessionInformationW`, "ALAN\\kullanıcı") + `LogonVerifier` (`LogonUserW` etkileşimli; belirteç hemen kapanır; parolanın UTF-16 kopyası sıfırlanır). Doğrulayıcı hatası atılır (parola içerebilir); günlüğe yalnız sonuç özeti yazılır. 5 hatalı denemede (`remainingAttempts` 4…0) 5 dk kilit (`LockedOutError{RetryAfter}`); sayaç **yönetici genelinde** — yayını yeniden açmak kilidi sıfırlamaz; kilit bitince sayaç baştan. **Yönetici olarak bağlanma (ADR-0029):** `Start(…, hideIndicator)`; `ManagerDeps.AllowHiddenIndicator` (`config.Settings`) kapalıysa yardımcı başlatılmadan `ErrIndicatorNotAllowed` (`permission_denied {reason: indicator_not_allowed}`). Açıksa gösterge yine açılır, sahibine hemen `screen.elevationRequired {reason: admin_session}`; `Elevate` başarılı olunca gösterge kapanır ve "göstergesiz yayın" günlüğe yazılır; onay yoksa gösterge açık kalır. `prompt` → önce yardımcıya `screen.input {releaseAll}`, sonra kullanıcı yardımcısına `screen.confirm {viewer}` (yardımcı yoksa `ErrNoSession`; servis 62 sn'de keser → `ErrPromptTimeout`). Soru izlenen masaüstünde açıldığı için soru boyunca kumandanın girişi iletilmez (`prompting`): kumanda kendi isteğine "Evet" diyemez.
- Kullanıcı yardımcısı `screen.confirm`: `MessageBoxTimeoutW` (Evet/Hayır, varsayılan Hayır, en üstte, 60 sn) → `{approved}` / `{approved: false, reason: rejected|timeout}`. Bilinen sınır: UAC sorusu açıkken kutu güvenli masaüstünün arkasında kalır.
- `server`: `screen.elevate {password?}` (≤ 1024 bayt) → `permission_denied` `bad_password`/`rejected`/`timeout`, `unavailable` `locked_out` (`retryAfter` sn, yukarı yuvarlanır)/`no_session`/`not_streaming`/`busy`, parola yoksa `invalid_params`.
- `config`: `elevationMethod` (`password` varsayılan, `prompt`; geçersiz değer `Load` hatası) ve `allowHiddenIndicator` (varsayılan `false`). `Settings.SetElevationMethod` / `SetAllowHiddenIndicator` dosyadaki diğer alanları koruyarak geçici dosya + `Rename` ile yazar (`writeField`). Yönetim kanalı: `admin.settings.get/set` (set: alanlardan en az biri).

### `internal/session` — oturum izleme ve yardımcı yaşam döngüsü
- `Manager.Run(ctx)`: her uyanışta `reconcile` — `Platform.ConsoleSession()` (etkin konsol oturumu + kullanıcı SID'i) ile çalışan yardımcıyı karşılaştırır; oturum/kullanıcı değişti veya kullanıcı yok → durdur; kullanıcı var ve yardımcı yok → başlat. Uyanma: `Notify()` (servis `SessionChange`), `PollInterval` (5 sn) yoklaması, yardımcının çıkışı, yeniden başlatma zamanı.
- Başlatma: `ipc.RandomName` → `ipc.Listen(ad, kullanıcı SID)` → `Platform.Launch(oturum, exe, ["--pipe", ad])` → `Accept(10 sn, süreç PID'i)`. Başarısızlık ve çöküş geri çekilmeyle yeniden denenir: 1, 2, 4, 8, 16, 30 sn; `StableAfter` (60 sn) ayakta kalan yardımcının çöküşü sayacı sıfırlar; kasıtlı durdurma (oturum değişimi) sıfırlar.
- `Helper()` bağlı yardımcı (`Call`, `SessionID`, `UserName`) veya nil; `Changes()` yardımcı gelip gidince sinyal (tek tüketici). Durdurmada bağlantı kapanır → bekleyen çağrılar hemen hata alır.
- `WindowsPlatform`: `WTSGetActiveConsoleSessionId`, `WTSQueryUserToken` (SYSTEM gerekir), `CreateEnvironmentBlock`, `CreateProcessAsUser` (`winsta0\default`, `CREATE_NO_WINDOW`). `HelperExe()` servis exe'sinin klasöründeki `rc-session.exe`. Bu katman birim testli değil (SYSTEM ister); elle demoda doğrulanır.

### `internal/helper` ve `cmd/rc-session` — oturum yardımcısı
- `helper.Handler(ops, sessionID, user)` → `ipc.Handler`: `session.info` (`activeWindow` boşsa `null`), `session.lock`, `session.logoff {force}` (yanıttan 0,5 sn sonra), `audio.get|set|mute|mediaKey`. Parametreler sıkı denetlenir (`volume` 0–100 tam sayı, `muted` bool, `key` ∈ `MediaKeys`) → `invalid_params`; işletim sistemi hatası → `unavailable`; bilinmeyen metot → `unknown_method`.
- `WindowsOps`: `LockWorkStation`; `ExitWindowsEx(EWX_LOGOFF | FORCEIFHUNG veya FORCE)`; `SendInput` medya tuşu (VK 0xB3/0xB0/0xB1/0xB2, bas-bırak); `GetForegroundWindow` + `GetWindowTextW`; Core Audio (`coreaudio_windows.go`): ham COM vtable çağrıları, tek kilitli OS iş parçacığında MTA, her çağrıda varsayılan çıkış aygıtı yeniden alınır (`IMMDeviceEnumerator` → `IMMDevice.Activate` → `IAudioEndpointVolume` ana seviye/sessiz).
- **`fs.recycle {paths}`** (Faz 3, `recycle_windows.go`): 1–500 sürücü harfli mutlak yol (`..`, `/`, UNC → `invalid_params`; servis yolları zaten çözmüştür, bu savunmadır). Yol başına `Ops.Recycle` → `{path, ok, code?}`: `ErrRecycleNotFound` → `not_found`, `ErrRecycleDenied` → `permission_denied`, diğerleri (`ErrRecycleUnavailable` dahil) → `unavailable`.
- **`WindowsOps.Recycle`:** `SHFileOperationW(FO_DELETE, FOF_ALLOWUNDO|NOCONFIRMATION|SILENT|NOERRORUI|WANTNUKEWARNING)` — yardımcı kullanıcı olarak çalıştığı için dosya **kullanıcının** kutusuna gider. Windows `FOF_NOCONFIRMATION` ile kutusuz sürücüde, kutu kapalıyken (`NukeOnDelete`) veya öğe kutu sınırından (`MaxCapacity`, MB) büyükse **sormadan kalıcı siler**; `recyclePrecheck` bunları önceden `ErrRecycleUnavailable` yapar (sabit olmayan sürücü, `HKCU\…\BitBucket\Volume\{GUID}` ayarları, klasör boyutu bağlar izlenmeden ≤ 200 000 girdiyle ölçülür; ölçülemezse de reddedilir) — telefon kalıcı silmeyi sorar ([ADR-0023](../../docs/adr/0023-file-system-access-scope.md)). Yine de kalıcı silme gerekirse `FOF_WANTNUKEWARNING` PC'de sorar; sessiz yapılmaz. `shFileOpStruct` düzeni 64 bit için testle sabit.
- `helper.Run(ctx, pipe, h, checkServer)`: `ipc.Dial` + `Serve`; boru kapanınca döner.
- `rc-session --pipe <ad>`: ad önekini denetler (yoksa çıkış 2), log `%LOCALAPPDATA%\RemoteControl\session.log`, sunucu denetimi `ipc.ServerInSession0`; servis boruyu kapatınca çıkış 0.

### `internal/driversetup` — kol sürücüsü kurulumu (ADR-0044)
- `Installer.Install`: sabit sürümler (`Usbip`, `Viiper`) indirilir; SHA-256 ve imza ikisi için de sürücüye dokunulmadan denetlenir; usbip sessiz kurulur. İlerleme `{exe klasörü}\drivers\status.json`'dadır, aynı anda tek kurulum olur.
- `rc-service install-gamepad-driver` çıkış kodları `cmd/rc-service/gamepad_driver.go`'dadır; kurulum paketi ve masaüstü bunlara göre davranır. Ağdan ya da yönetim kanalından çağrılamaz.
- **Denenmedi (gerçek Windows):** gerçek sürücü kurulumu. Wine'da VIIPER'ın imzası doğrulanamadı; nedeni bilinmiyor.

### `internal/gamepad` — oyun kolu (Faz 13, ADR-0040)
- `Manager`: kumanda başına bir, toplam dört kol. `Start` sürücüyü seçer (`Backend` sırası: VIIPER, ViGEmBus), kolu takar, görüntüsüz WebRTC teklifini döner. Sürücüye yazma ayrı goroutine'dedir (`box`: yalnız en yeni durum); 500 ms sessizlikte düğmeler bırakılır, titreşim 150 ms'de bir yinelenir.
- `Viiper`: VIIPER sunucusunun belgelenmiş TCP arayüzü (kaynağından kod alınmadı). Sunucuyu kullanıcı oturumunda `helper.WindowsViiper` başlatır (`gamepad.viiper`, kapılar 47811/47812, yalnız 127.0.0.1; iş nesnesiyle `rc-session`'a bağlı). Sunucuya bilgisayarın ağ adresinden ulaşılabiliyorsa `ErrExposed`.
- `ViGEm` (`vigem_windows.go`): ViGEmBus'ın IOCTL arayüzü. İş sürerken tamponlar `runtime.Pinner` ile sabitlenir.
- `server/gamepad.go`: hata eşleme; `CloseClient` kolu bağlantının kapanmasını beklemeden çıkarır.
- `rc-testagent --gamepad-fake`: sürücüsüz (`fake.go`).
- **Denenmedi:** iki sürücü de gerçek Windows'ta çalıştırılmadı; yapı boyutları ve sürücüsüz `Probe` Wine'da, VIIPER istemcisi sahte sunucuyla sınandı. Kolun oyunda görünmesi, `usbip.exe`'nin özel kapıyla ve yönetici olmadan bağlanması, ikinci VIIPER örneği Task 1'de denenecek.

### `internal/clipboard` — pano (Faz 11, ADR-0038)
- `Manager.Get(allowSensitive)` ve `Set(text, sensitive)`: en çok 128 KiB düz metin; satır sonu ağda `\n`, panoda `\r\n`. İşler tek sıradadır; panonun sahibi yanıt vermezse 3 sn sonra `ErrBusy` döner ve yenileri birikmez. Pano başka programda açıksa ~1 sn denenir.
- **Hassas içerik:** `ExcludeClipboardContentFromMonitorProcessing` ya da `CanIncludeInClipboardHistory`/`CanUploadToCloudClipboard` = 0. İzinsiz okunmaz; yazarken üçü de konur.
- `helper.WithClipboard` metotları yardımcıda işler. İzni (`allowClipboard`, varsayılan açık) servis denetler; değişince yetenekler yayılır. Metin günlüğe yazılmaz, yalnız yön ve karakter sayısı yazılır.
- **İzleme (ADR-0043):** `Watch` pano değişince `Changes`'e yazar; `RemoteControlClipboard` biçimi taşıyan metin (bizim yazdığımız) yerel sayılmaz. Servis `clipboard.wait` ile bekler (`server/clipboard.go` `WatchClipboard`), 200 ms içindeki değişiklikleri birleştirir ve isteyen bağlantılara yalnız kimlik yollar.
- Wine'da canlı denendi (`RC_LIVE_WINDOWS=1`, `go test ./internal/clipboard -run Canlı`; panoyu değiştirir). **Denenmedi (gerçek Windows):** diğer programlarla alışveriş, parola yöneticisi, Win+V geçmişi, yönetici programı, kilitli ekran.

### `internal/apps`, `internal/winlist` — uygulamalar ve pencereler (Faz 10, ADR-0037)
- **Kaynaklar:** `StartMenu` (`shell:AppsFolder`, `IShellItem2`), `Steam` (`libraryfolders.vdf` + `appmanifest_*.acf`; yarım kurulum, Proton ve Redistributables elenir), `Epic` (`Manifests\*.item`; eklenti ve yarım kurulum elenir). `Sources()` bu PC'ninkileri döner. `Merge` mağaza kaydını Başlat menüsü kısayoluna tercih eder, kaldırma/yardım/belge kısayollarını atar, 2000 kayıt ve ~900 KiB ile sınırlar.
- **`Catalog`:** arka planda tek tarama; çağıran beklemez (`ready: false`). 5 dk'dan eski liste yeniden taranır. Kaynak başına hata yalnız o kaynağı düşürür; 30 sn takılan kaynak bitene kadar yeniden başlatılmaz. `ForWindow` pencereyi uygulamayla eşler (AUMID → oyun klasörü → tek uygulamaya giden `.exe`).
- **`Open`:** `ShellExecuteEx`, argümansız, yalnız katalogdaki adres. Yönetici onayı sorulursa 2 sn sonra istek verilmiş sayılır. `Icon`: `IShellItemImageFactory` → 48 px PNG.
- **`winlist.Manager`:** `OnTaskbar` süzgeci; kimlik `tutamaç-pid-başlangıç`, her işlemde yeniden denetlenir. `Activate` sırayla `foregroundMethods`'u dener, sonucu `GetForegroundWindow` ile doğrular. `Close` = `PostMessage(WM_CLOSE)`.
- **`helper.WithApps`:** `app.*`/`window.*` işleyicisi; pencere başlığı günlüğe yazılmaz. `WindowsApps` gerçek uygulaması, simgeleri bellekte tutar (en çok 500, aynı anda tek okuma).
- **Denenmedi (gerçek Windows):** `AppsFolder` listesi ve hedef yolları, simgeler, Steam/Epic açma, öne getirme, yönetici penceresi. Wine'da: Not Defteri listelendi, öne geldi, kapandı. Canlı denemeler: `$env:RC_LIVE_WINDOWS="1"; go test ./internal/winlist -run Canlı -v` ve `go test ./internal/apps -run Canlı -v`.

### `internal/screen/capture` — FFmpeg yakalayıcı (Faz 5)
- `Args(enc, monitor, q)`: `ddagrab=output_idx=<monitor>:framerate=30:draw_mouse=1` → kodlayıcı seçenekleri → `-bf 0 -g 30`, CBR (`-b:v`=`-maxrate`=bit hızı, `-bufsize`=yarısı) → `-f h264 -` (stdout). Kalite: `low` 2, `medium` 4, `high` 8 Mbit/sn. Hibrit GPU için QSV dışındaki kodlayıcılarda kareler `hwdownload,format=bgra` ile sistem belleğine iner.
- `Runner.Run`: `EncoderOrder` (nvenc → qsv → amf → mf; son başarılı önce) sırayla dener. Bayt yazmadan çıkan kodlayıcı → `encoderFailed {encoder, message}` olayı ve sıradaki; stderr yakalama hatasıysa (ddagrab/DXGI: ekran kapalı, ekran koruyucu, kilit) `ErrCapture` — sıra ilerlemez, çağıran yeniden dener. Akış başladıktan sonra süreç çıkarsa `ErrExited`; ctx bitince süreç öldürülür, beklenir, hata `nil`.
- `WindowsStarter`: `CreateProcess` + `STARTUPINFOEX` (`lpDesktop`, yalnız NUL/stdout/stderr tutamaçları miras — `PROC_THREAD_ATTRIBUTE_HANDLE_LIST`), askıda başlatılıp `KILL_ON_JOB_CLOSE` iş nesnesine konur (yardımcı ölürse FFmpeg de ölür). stderr'in ilk 4 KiB'ı saklanır ve günlüğe yazılır.
- Testler sahte `Starter` ile; gerçek FFmpeg yalnız `-tags spike` testlerinde.

### `internal/digitalbalance`, `internal/parent` — Dijital denge köprüsü (ADR-0099)
- `digitalbalance`: ayrı kurulan motora yerel kanaldan bağlanır (`Bridge`); karşısındakinin SYSTEM olduğunu denetler, eski veriyi bir kez taşır, durumunu ve olayları iletir. Sözleşme: `protocol/digitalbalance`.
- `parent`: ebeveyn parolası, onay anahtarları, eski tabloların dışa aktarılması, motor yokken hesapların son durumu.
- `server/balance.go`, `quick.go`: yetki, parola denetimi, günlük; isteğin içeriğini motor çözer.
- Gerçek motorla sınama: `DIGITAL_BALANCE_ENGINE` deneme motorunun yolu; boşsa o testler atlanır (`docs/development-setup.md`).

## Değişiklik Geçmişi

| Tarih | Faz/Adım | Değişiklik |
|---|---|---|
| 2026-12-11 | Faz 0 / Task 5 | Go modülü, protokol zarfı, sürüm, rc-session taslağı, build.ps1 |
| 2026-12-11 | Faz 0 / Task 6 | rc-service: Windows servisi, kurulum/kaldırma, yollar, loglama |
| 2026-12-11 | Faz 0 / gözden geçirme | `null` error alanları geçersiz; çökmesiz hatalarda da yeniden başlatma |
| 2026-12-11 | Faz 1 / Task 2 | Derinlik sınırı, kodlayıcı doğrulaması, `error.data: null`, fuzz testi, SAS/taahhüt |
| 2026-12-11 | Faz 1 / Task 4 | secdir: korumalı veri klasörü, bağlantıya karşı log, olay günlüğü; debug yönetici ister |
| 2026-12-11 | Faz 1 / Task 5 | Kimlik (sertifika + DPAPI anahtar), yönetim token'ı, eşleşmiş cihaz deposu, ayarlar |
| 2026-12-11 | Faz 1 / Task 6 | Eşleştirme durum makinesi: QR sırrı/kod ayrımı, deneme sayacı, SAS akışı ve PC onayı |
| 2026-12-11 | Faz 1 / Task 7 | TLS WebSocket kontrol sunucusu: hello kapısı, eşleştirme metotları, device.info, iptal |
| 2026-12-11 | Faz 1 / Task 8 | Yerel yönetim kanalı (eşleştirme başlatma/onay/iptal, cihaz listesi), QR URI, PrimaryIPv4 |
| 2026-12-11 | Faz 1 / Task 9 | agent.Run birleştirmesi, mDNS, güvenlik duvarı, servis sağlamlaştırma, rc-testagent |
| 2026-12-11 | Faz 1 / Son inceleme | secdir: var olan klasörün alt öğeleri (bağlantı/yabancı sahip) denetlenir; gofmt |
| 2026-12-11 | Faz 2 / Task 1 | Vektör sayısı testi 20'ye güncellendi (Faz 2 protokol vektörleri) |
| 2026-12-11 | Faz 2 / Task 2 | Güç denetleyicisi: gecikmeli kapatma/yeniden başlatma, iptal, uyku/hazırda bekletme, oturumu kapatma |
| 2026-12-11 | Faz 2 / Task 3 | Sistem bilgisi (gopsutil v4) ve işlem listesi/sonlandırma (Toolhelp, kritik işlem koruması) |
| 2026-12-11 | Faz 2 / Task 4 | Servis-yardımcı named pipe kanalı: rastgele ad, sertleştirilmiş DACL, iki uçlu PID/oturum doğrulaması, çerçeveli çağrılar |
| 2026-12-11 | Faz 2 / Task 5 | Oturum yöneticisi (konsol oturumu uzlaştırma, geri çekilmeli yeniden başlatma), servis SessionChange bildirimi |
| 2026-12-11 | Faz 2 / Task 6 | rc-session: kilit, oturumu kapatma, Core Audio ses/sessiz, medya tuşları, aktif pencere |
| 2026-12-11 | Faz 2 / Task 7 | Kontrol sunucusu: güç, sistem bilgisi, işlem, ses metotları; yetenek bildirimi ve olayı; ajan/servis bağlantısı |
| 2026-12-11 | Faz 2 / Son inceleme | Kapatma InitiateSystemShutdownExW ile (gecikmeli/zorlamasız istekler); process.kill isteğe bağlı name (PID yeniden kullanımı) |
| 2026-12-15 | Faz 2 / Doküman tamamlama | Özet Faz 2 kapsamına güncellendi: tüm paketlerin klasör haritası, kütüphaneler, ana akış, rc-testagent çalıştırma |
| 2026-12-16 | Faz 2 / Elle demo | `rc-session` sunucu denetimi oturumu borudan okur (`GetNamedPipeServerSessionId`); SYSTEM sürecini açmaya çalışıp "Erişim engellendi" ile çıkıyordu |
| 2026-12-16 | Faz 3 / Task 1 | `not_found`, `conflict` hata kodları ve `AllCodes`; README §3 ile eşleşme testi; vektör sayısı 26 |
| 2026-12-16 | Faz 3 / Task 2 | `internal/fsops`: yol denetimi (bağlar ve kısa adlar çözülerek), liste, stat, klasör, ad değiştirme, kalıcı silme (bağları izlemez), kökler |
| 2026-12-16 | Faz 3 / Task 3 | `internal/transfer`: Range/If-Range indirme, .rcpart ile devam ettirilebilir yükleme, token, eşzamanlılık sınırı, kalıcı kayıtla temizlik |
| 2026-12-16 | Faz 3 / Task 4 | rc-session `fs.recycle`: kullanıcının Geri Dönüşüm Kutusu'na silme; kutusuz/kapalı/sınırı aşan durumlarda kalıcı silme yerine `unavailable` |
| 2026-12-16 | Faz 3 / Task 5 | `fs.*` metotları, `/files` yolu, `fs.read|write|recycle` yetenekleri; ajan: veri klasörü yasak, kurulum klasörü salt okunur, yükleme temizliği; `rc-testagent --fs-root` |
| 2026-12-16 | Faz 3 / Task 7 | `HEAD /files/upload` `overwrite` ile çakışma ön denetimi (gerçek istemcide erken 409 görünmüyordu) |
| 2026-12-16 | Faz 3 / Son inceleme | `fs.list` 1 MiB mesaj sınırına göre de kesilir |
| 2026-12-17 | Faz 4 / Task 1 | `system.info` sonucunda `model: null` (Android ile ortak alan) |
| 2026-12-17 | Faz 5 / Task 2 | `build.ps1` FFmpeg n9.1 LGPL'i (BtbN `autobuild-2026-11-30-12-45`, SHA-256 sabit) `bin/ffmpeg.exe`'ye indirir; pion `webrtc/v4` v4.2.30; `internal/screen` sivri uç testi (`-tags spike`) |
| 2026-12-17 | Faz 5 / Task 3 | `internal/screen/capture`: FFmpeg komut satırı (`Args`, kalite → bit hızı), kodlayıcı sırası ve son başarılının hatırlanması, yakalama hatası (`ErrCapture`) ile kodlayıcı hatasının ayrımı; `WindowsStarter` (masaüstü seçimi, yalnız stdio tutamaçları miras, KILL_ON_JOB_CLOSE iş nesnesi) |
| 2026-12-17 | Faz 5 / Task 4 | IPC: `ListenSystemOnly` (`D:P(A;;GA;;;SY)`), ekran boru adları, `Conn.Notify` (olay zarfı, sırayla işlenir, yanıtsız), `Call` ctx son tarihini kullanır; medya borusu (`MediaWriter`/`MediaReader`, 1 bayt tür + 4 bayt LE uzunluk, ≤ 1 MiB, büyük video bölünür) |
| 2026-12-17 | Faz 5 / Task 5 | `internal/screen/input`: §10 ayrıştırma (sıkı türler, sınırlar), W3C kodu → VK/scancode/E0 tablosu, normalize konum → monitör pikseli, basılı tuş takibi ve ters sırayla bırakma, `Allow` kapısı; `SendInputInjector` (mutlak sanal masaüstü, scancode, Unicode metin), `SetDPIAware` |
| 2026-12-17 | Faz 5 / Task 6 | `internal/screenhelper` ve `rc-session --screen`: masaüstü yoklaması ve yakalamanın yeni masaüstünde yeniden başlaması, onaysız güvenli masaüstünde görüntü kesilir, yükseltilmiş ön plana giriş kapısı (olay en çok 5 sn'de bir), giriş tek kilitli OS iş parçacığında (`SetThreadDesktop`), boru kapanınca tuşlar bırakılır; DXGI monitör listesi, ekranı açık tutma, SYSTEM denetimi; `capture.Runner.RunNotify` |
| 2026-12-17 | Faz 5 / Task 7 | `internal/screen.Stream`: pion uç noktası (yalnız H.264 42e01f, UDP4, mDNS yalnız sorgu, ICE 5+5 sn), `input` DataChannel'ı, trickle'sız teklif (≤ 2 sn toplama), medya borusundan erişim birimi (kare) toplama ve yardımcı olayları |
| 2026-12-17 | Faz 5 / Task 8 | `screen.Manager` (tek yayın, başlatma/durdurma, durdurma tetikleri, yardımcı olaylarının iletimi), `screen.WindowsLauncher` + `session.LaunchSystem` (SYSTEM belirteci kopyası, `TokenSessionId`), `server`: `screen.monitors/start/answer/configure/stop`, `screen.view`/`screen.control` yetenekleri, bağlantı kapanışı; kullanıcı yardımcısında `screen.indicator` (üst orta gösterge penceresi) ve `screen.monitors`; rc-session DPI farkında; güvenlik duvarına aynı adlı UDP kuralı |
| 2026-12-18 | Faz 5 / Task 9 | Yönetici kontrolü onayı: `Manager.Elevate` (parola: `LogonUserW`, 5 hatalı denemede 5 dk kilit — yayınlar arası; PC'de soru: kullanıcı yardımcısında `screen.confirm`, 60 sn), `screen.elevate` hata eşlemesi, `config.Settings` + `admin.settings.get/set` (`elevationMethod`, `config.json`'a atomik), `screen.ConsoleUser` |
| 2026-12-18 | Faz 5 / Task 10 | `rc-testagent --screen-fake [--elevation-method]`: `screen.NewFakeManager` (sahte yardımcı, sentetik H.264 döngüsü, parola `test-parola`, PC sorusu hep onay) + `agent.Options.ScreenFake` |
| 2026-12-18 | Faz 5 / Son inceleme | Kilitli/ekranı kapalı PC'de yayın başlar (`encoder` boş = bekliyor, `noEncoder` = hata; configure yakalama yeniden denemelerini bekler); PC'de onay sorusu beklerken uzak giriş düşer; imleç altındaki yönetici penceresine tıklama/tekerlek engellenir (`Gate.CursorElevated`); gösterge yayın görünmeden açılır; başlatma sırasında kopan sahip yayını iptal eder; `AnswerTimeout` 15 sn |
| 2026-12-18 | Faz 5 / ADR-0029 | Yönetici olarak bağlanma: `screen.start.hideIndicator`, `ErrIndicatorNotAllowed`, `admin_session` onay isteği, onaydan sonra gösterge kapanır; `config.allowHiddenIndicator` + `admin.settings` alanı |
| 2026-12-21 | Faz 6 / Fare kayması teşhisi | Ekran yardımcısı teşhis loglaması: yayın monitörü, DXGI bağdaştırıcı/çıkış/DPI listesi, sanal ekran, tıklama hedefi ↔ gerçek imleç; `Mapper.ReleaseAll` hata döner ve loglanır |
| 2026-12-21 | Faz 7 / Task 2 | Ekran yardımcısı kapanışta önce tuşları bırakır, sonra yakalamayı durdurur; ICE `disconnected`'da `releaseAll` |
| 2026-12-21 | Faz 7 / Task 3 | `internal/version` `0.7.0`; `version_test.go` sürümü `desktop-app`/`mobile-app` `pubspec.yaml` ve rc_ui `rcAppVersion` ile karşılaştırır. Kurulum paketi derlemesi `installer/build.ps1` (ajan betiğini çağırır) |
| 2026-12-21 | Faz 7 / Task 4 | `rc-service` `exitCode` (kurulum paketiyle sözleşme: 3 kurulu değil, 4 işaretli, 5 yönetici, 6 zaten kurulu); `service.retryWhile`: `Install` işaretli kayıtta yeniden dener, `Uninstall` kaydın kalkmasını bekler. Kurulum paketi `installer/remote-control.iss` |
| 2026-12-21 | Faz 7 / 409 + inceleme | `transfer`: hedef kilidi sahibini tutar (`activeUpload`, `waitFree`/`free`, `Options.SameClientWait` 3 sn): aynı kumandanın yeni HEAD/PUT'u kesilen PUT'u bekler, başka kumanda hemen 409. `service.Install` ön `OpenService` denetimi yerine `createWithRetry`/`createErr` (işaretli kayıt artık "zaten kurulu" sanılmaz) |
| 2026-12-22 | Faz 8 / Task 1 | `input`: yan düğmeler (`back`/`forward` → XBUTTON1/2, `buttonInput`); her `SendInput` olayı `InputMark` (`0x52434931`) taşır, kumandanın klavye kancası onu yakalamaz |
| 2026-12-22 | Faz 8 / Task 2 | `internal/sas`: `SendSAS` ve `SoftwareSASGeneration` ilkesi (`Apply`/`SetAllow`/`Sync`/`Cleanup`; yalnız bizim açtığımız bit geri alınır, değer yokken varsayılan 2 sayılır). `screen.sendSas` (`Manager.SendSas`, `ErrSasNotAllowed`), `admin.settings` `allowSas` ve `deviceId`; servis açılışta izni ilkeye uygular, `Uninstall` geri alır |
| 2026-12-22 | Faz 8 / Task 10 | `internal/version` `0.8.0` (dört kaynakta aynı) |
| 2026-12-22 | Faz 9 / Task 11 | `admin.settings` yanıtında `port` ve `appVersion` |
| 2026-12-22 | Faz 9 / Task 12 | `rc-service export-logs <yeni zip yolu>` (`cmd/rc-service/export_logs.go`): yalnız günlük klasöründeki normal `*.log` dosyaları, var olan hedefin üzerine yazmaz |
| 2026-12-22 | Faz 9 / Task 14 | `export-logs` yarım dosyayı yoldan değil açık tutamaçtan siler; sürüm 0.9.0 |
| 2026-12-22 | Faz 10 / Task 3 | Yeni `internal/apps` (Steam, Epic, Başlat menüsü/Store, birleştirme, katalog, açma, simge) ve `internal/shellcom` |
| 2026-12-22 | Faz 10 / Task 4 | Yeni `internal/winlist`: görev çubuğu pencereleri, kimlik denetimi, öne getirme (`foregroundMethods`, gerçek Windows'ta denenmedi), `WM_CLOSE`; canlı test `RC_LIVE_WINDOWS=1` |
| 2026-12-22 | Faz 10 / Task 5 | `helper.WithApps`, `WindowsApps`; serviste `app.*`/`window.*` metotları ve `app.launch`, `window.control` yetenekleri; yardımcı hatasının `data`'sı kumandaya iletilir |
| 2026-12-22 | Faz 10 / inceleme | Okunamayan kaynağın son listesi korunur; açık sorusu olan pencereye ikinci `WM_CLOSE` gönderilmez; `shellcom.AllowForeground`; pencere listesinde tek sıra |
| 2026-12-22 | Faz 11 / Task 2 | Yeni `internal/clipboard`; `helper.WithClipboard`, `rc-session` bağlantısı |
| 2026-12-22 | Faz 11 / Task 3 | `clipboard.get`/`set`, `clipboard.read`/`write` yetenekleri, `allowClipboard` ayarı; ayar değişince `device.capabilitiesChanged` |
| 2026-12-22 | Faz 11 / inceleme | Büyük istek yardımcı bağlantısını kapatmaz (`ErrFrameTooLarge`); pano: süresi geçen yazma yapılmaz, donmuş sahibin panosu açılmaz; yetenek yayını `capsDirty` ile `WatchCapabilities`'te |
| 2026-12-22 | Faz 12 / Task 1 | Yetenek `notification.read`: her zaman `unsupported` |
| 2026-12-22 | Faz 13 / Task 3 | Yeni `internal/gamepad`; `server/gamepad.go`, `helper.WithGamepad`, `rc-testagent --gamepad-fake`; `gamepad.control` yeteneği |
| 2026-12-22 | Faz 13 / inceleme | Hazır görünen sürücü kol açamazsa sıradaki denenir; `Start` kapanan eski kolu bekler; `inUse` soranın kolunu saymaz |
| 2026-12-22 | Pano eşitleme ve kol kurulumu | `clipboard.Watch`, `clipboard.watch`/`clipboard.changed`, `admin.clipboard.changed`; yeni `internal/driversetup`, `install-gamepad-driver` ve `gamepad-driver-status` komutları; sürüm 1.4.1 |
| 2026-12-23 | 1.5.1 | `input.keys` metodu ve yeteneği; `screen/input.Combo` (basılanları her durumda bırakır) |
| 2026-12-23 | 1.6.0 | Bilgisayarın sesi: WASAPI yakalama (`helper/loopback_windows.go`), `GET /audio/stream` (`internal/audio`), izin sorusu ve gösterge |
| 2026-12-23 | 1.7.1 | Sunum işaretçisi: `pointer.*` (`helper/pointer.go`, `pointer_windows.go`) |
| 2026-12-23 | 1.8.0 | Yedekleme için yükleme ekleri: `parents`, `modified`, `Existing-*` (`transfer/upload.go`, `fsops.EnsureParent`) |
| 2026-12-23 | 1.8.2 | Yüklemeden önce boş yer denetimi (`HEAD …&size=`) |
| 2026-12-23 | 1.9.0 | Uyarılar: `alerts` paketi, `GET /alerts` |
| 2026-12-23 | 1.9.1 | Biten işlem uyarısı: `process.watch`, `alerts/jobs.go`, `process/wait.go` |
| 2026-12-23 | 1.12.0 | Pano görseli: `clipboard.image` |
| 2026-12-23 | 1.12.1 | Gelen görseli panoya yazma: `clipboard.setImage` |
| 2026-12-23 | 1.14.0 | Otomasyonlar: `internal/automation`, ağda mı denetimi (ARP) |
| 2026-12-23 | 1.14.1 | Saat ve pil kuralları |
| 2026-12-23 | 1.14.2 | Kural geçmişi, otomasyon uyarısı |
| 2026-12-23 | 1.15.0 | `input.send`: fare ve klavye olayları oturum yardımcısında (`helper/remoteinput.go`); `internal/bluetooth` RFCOMM dinleyicisi (henüz ajana bağlı değil) |
| 2026-12-23 | 1.15.1 | Bluetooth dinleyicisi (`bluetooth/hub.go`: radyo, uyku ve ayara göre yenilenir), Bluetooth kapısı ve kısıtları (`server/transport.go`), `allowBluetooth` ayarı |
| 2026-12-23 | 1.15.2 | Bluetooth kapısında `/alerts` ve `process.watch` açıldı |
| 2026-12-23 | 1.15.3 | Yayın uyuyan ekranı uyandırır (`WakeDisplay`); `ddagrab` üst üste üç kez reddedilirse `gdigrab` yedeği, düzelince geri dönüş (`capture.Runner`) |
| 2026-12-23 | 2.0.0 | `fs.search` (ADR-0057): `fsops.FS.Search` enine gezer, bağlara girmez, 500 sonuç / 20 sn sınırı (`Options.MaxHits`, `SearchTime`); `conn.beginSearch` aynı bağlantının önceki aramasını durdurur; yanıt `fitSearch` ile tek mesaja sığar; yetenek `fs.search` |
| 2026-12-23 | 2.2.0 | Çalan medya: `media.*` (`helper/media.go` kapak ve denetim, `media_windows.go` Windows medya oturumları), `media.nowPlaying` yeteneği |
| 2026-12-24 | 5.6.1 | `balance/parent.go`: ortak hesap, ebeveyn parolası (PBKDF2 özeti), kararan ekranın kilidi; `helper/shade_pad.go` parola kutusu; `balance.share`, `balance.password` (ADR-0070) |
| 2026-12-24 | 5.6.2 | `balance/child.go`: ortak hesapta süre yalnız çocuk kullanırken işler; `authz.EndLocal` |
| 2026-12-24 | 5.6.3 | `balance/holiday.go`: tatiller ve günün hangi hafta günü sayıldığı; `Rule.DayMinutes`, `LimitDays` |
| 2026-12-24 | 5.6.4 | `balance/kid.go`: çocuk profilleri; `Engine.who` süresi işleyen hesabı verir |
| 2026-12-24 | 5.6.5 | `server/balance.go` `hideOthers`: yerel kanalda başkasının kullanımı gizlenir; `AccountState.Own` |
| 2026-12-24 | 5.6.6 | `balance/guard.go`: kapalı kalma, yeni hesap, açık kapılar (`Doors`) |
| 2026-12-24 | 5.6.7 | `balance/quick.go` (`Pause`, `Give`, `Prove`), `server/quick.go`: işlem başına kanıt |
| 2026-12-24 | 5.6.8 | `balance/gate.go`: izinli ve engelli uygulamalar; `helper/front.go` `systemFile` |
| 2026-12-24 | 5.6.9 | `balance/newapp.go`: yeni uygulama onayı, izin istekleri |
| 2026-12-24 | 5.6.10 | `balance/category.go`: kategori tahmini, ortak süre |
| 2026-12-24 | 5.6.11 | `balance/homework.go`: ödev saati |
| 2026-12-24 | 5.6.12 | `balance/week.go`: haftalık özet, ek süre kaydı |
| 2026-12-24 | 5.6.13 | `balance/breaks.go`: mola ve göz dinlendirme |
| 2026-12-24 | 5.6.14 | `balance/tasks.go`: görevle kazanılan süre |
| 2026-12-24 | 5.7.1 | `internal/netguard`: Güvenlik ağı motoruna köprü (bağlantı, sürüm, yönetici kimlikleri, durdu bildirimi); `server/netguard.go`: kanıt, denetim günlüğü, iletme (ADR-0085) |
| 2026-12-24 | 5.7.4 | `driversetup/guard.go`, `rc-service install-network-guard` ve `network-guard-status`: Güvenlik ağı motorunu indirme, SHA-256 denetimi, kurma (ADR-0088) |
| 2026-12-24 | 5.7.6 | `CloseClient` kumandayı hemen yetkisiz kılar, aktarımlarını ve yayınını keser, kapanışı beklemez; `fsops.ResolveRemove` korunan klasörü içeren klasörün silinmesini ve ad değişimini reddeder; ad sınırı 255 UTF-16 birimi |
| 2026-12-24 | 5.8.0 | `rc-service uninstall-network-guard`, `driversetup.RemoveGuard` (ADR-0089) |
| 2026-12-24 | 5.12.0 | `internal/lang`: ajanın pencerelerinin dili; `admin.language.set`, `rc-session --lang` (ADR-0093) |
| 2026-12-25 | 6.0.0 | `driversetup/update.go`: imzalı `update.json`, indirme, SHA-256 denetimi, sessiz kurulum; `rc-service check-update`, `install-update`, `update-status`; `rc-session` güncellemeden sonra uygulamayı açar (ADR-0094) |
| 2026-12-25 | 6.1.0 | Klasör eşitlemenin bilgisayar yanı: `fsops/sync.go` (`SyncTree`, `SyncTrashFile`, `SyncReplace`, `SyncPurge`), `transfer/sync.go` (`/files/sync`, `/files/sync/hash`), `/files/upload`'ta `root`+`rel`; yetenek `sync.folder` (ADR-0095) |
| 2026-12-25 | 6.2.0 | Ekran kaydı (ADR-0096): `internal/screen/record.go`, `screen.record`, yetenek `screen.record`; yayının kareleri `record` DataChannel'ından da gider, gösterge "KAYDEDİLİYOR" yazar ve gizlenemez |
| 2026-12-25 | 6.3.0 | Misafir erişimi (ADR-0097): `internal/server/guest.go` izin listesi ve süre, `internal/store/paired.go` `GuestUntil` (olağan aramalar misafiri vermez, `FindSession` verir), `pairing.StartGuest`, `screen.Owner.ViewOnly` |
| 2026-12-27 | 6.4.3 | `driversetup/guard.go`: kurulan Güvenlik ağı motoru 1.1.0; 1.0.0 hiç yayımlanmadığı için **Kur** 404 alıyordu |
| 2026-12-28 | 6.5.0 | Dijital denge ayrı motora taşındı (ADR-0099): `internal/balance`, `internal/shade` ve yardımcıdaki süre işleri çıkarıldı; `internal/digitalbalance`, `internal/parent`, `driversetup/balance.go` eklendi |
| 2026-12-28 | 6.5.1 | `balance.limit` motor kurulu değilken de `available`, uzaktan `balance.get` motorun durumunu döner. Kurulum ekranındaki eklenti tikleri `install-digital-balance` ve `install-network-guard`'ı çalıştırır (ADR-0100, `installer_test.go`) |
| 2026-12-28 | 6.5.3 | `driversetup/balance.go`: kurulan Dijital denge motoru 1.1.0 (bir güne kadar her dakika ek süre) |
| 2026-12-30 | 6.6.2 | `agent/balance.go` `noticeOf` ve `authz.Notice`: `elevation.status` yönetici hesabı isterken kimin sınırı olduğunu ve onaylayabilecek yöneticilerin adlarını döner |
| 2026-12-31 | 7.2.1 | `GET /files/preview` (`transfer/preview.go`) |
| 2026-12-31 | 7.4.0 | `internal/devicelock`: kilit ve onay isteği. `authz` `LockedBy`: kilitliyken Yönetici Modu'nu yalnız ebeveyn parolası açar. `lock.*`, `lock.settings` yeteneği |
| 2026-12-31 | 7.4.1 | `devicelock` `Own`: verilen hesap yalnız başkasındayken kilitli. `digitalbalance.Bridge.Handed`: hesabı kimin kullandığı |
| 2026-12-31 | 7.4.2 | `devicelock`: izin, kurtarma kodu, yedek yönetici. `authz` `Permitted`: izin sürerken parolasız Yönetici Modu. `alerts` `lock` türü |
| 2026-12-31 | 7.4.4 | `devicelock.Functions`, `Closed`; `lock.set` `functions` alır, durumda `functions` ve `closed` |
| 2026-12-31 | 7.4.5 | `devicelock.App`; durumda `known` |
| 2026-12-31 | 7.5.1 | `internal/sharedtime`: iki ajan aynı kişinin süresini aralarında bildirir (`/balance/shared`). `server/shared_time.go` (`balance.link*`), `digitalbalance.Bridge.Exchange`, `discovery.Find` |
| 2026-12-31 | 7.6.0 | `authz.Grant` (kanıtın derecesi), `BeginKey`, `Prove`; `parent/keys.go` anahtarı tanıtan parolayı saklar; `server/elevation_key.go`: `elevation.nonce`, `elevation.key`, imzalı `elevation.begin` |
| 2027-01-01 | 7.7.3 | `internal/driversetup/balance.go`: kurulan Dijital denge motoru 1.8.0 |
| 2027-01-01 | 7.8.1 | `screenhelper.sendCursor`: imlecin ekranı ve yeri, değişince ve en sık 50 ms'de bir. `screen.cursor` metodu ve olayı (ADR-0115) |
| 2027-01-01 | 7.9.0 | `support.Manager.Request(…, direct)`: soru yerine `support.ready`, gösterge ve geri sayım. `server.directCall` iki koşula istek gelince bakar (ADR-0116) |
| 2027-01-01 | 7.9.1 | `support.Manager.Add(…, direct)`: geri sayım boyunca ortam ne göstergede açık yazar ne teklif edilebilir. `support.notify` artık `kind` alır |
| 2027-01-01 | 7.10.0 | `balance.shutdownLock` (`server/balance.go`) kanıtını kendi taşır, parola motora gitmez. `Bridge.ShutdownLock`; `Limits.AnyShared` yerine `NeedsOpener`: kapatma şifresi açıkken de doğrulanabilecek bir parola kalmalı |
| 2027-01-01 | 7.10.2 | `driversetup.Balance` 1.9.0 |
