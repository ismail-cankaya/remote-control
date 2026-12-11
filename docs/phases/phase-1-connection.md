# Faz 1 — Bağlantı + Güvenlik (PC Servisi)

| | |
|---|---|
| **Branch** | `phase-1-connection` |
| **Durum** | ✅ Tamamlandı — yerelde `main`'e merge edildi (2026-12-11); **push edilmedi** (kullanıcı kararı). Elle demo kullanıcıda. |
| **Projeler** | `protocol`, `windows-agent`, `packages/rc_core`, `packages/rc_ui`, `mobile-app`, `desktop-app` |

## Amaç
Telefonun PC'yi güvenli şekilde bulup eşleşmesi ve bağlanması.

## Kabul Ölçütleri (faz sonu demo)
- [x] `rc-service` TLS WebSocket dinliyor, kendinden imzalı sertifika ve cihaz ID'si üretip saklıyor. _(agent + interop testleri)_
- [ ] PC, mDNS ile `_rcontrol._tcp` olarak duyuruluyor; mobil uygulama listede görüyor. _(otomatik testlerle doğrulandı; gerçek cihazda elle demoda işaretlenecek)_
- [x] Eşleştirme: QR (QR sırrı + parmak izi) ve elle kod + SAS onayı ([ADR-0017](../adr/0017-sas-pairing-for-manual-code-entry.md)); token üretimi; sertifika sabitleme; 5 hatalı denemede oturum geçersiz. _(Go birim testleri + gerçek ajana karşı interop testi)_
- [x] Eşleşmemiş bağlantı yalnızca `hello` ve `pairing.*` kullanabiliyor. _(server testleri)_
- [ ] Mobil uygulama eşleşmiş PC'nin `device.info` bilgisini gösteriyor; IP ile elle ekleme çalışıyor. _(otomatik testlerle doğrulandı; gerçek cihazda elle demoda işaretlenecek)_
- [ ] Masaüstü uygulamasında "Bu cihaz" ekranı eşleştirme kodu/QR gösteriyor, SAS onayı veriyor, eşleşmiş cihazı iptal edebiliyor. _(otomatik testlerle doğrulandı; gerçek cihazda elle demoda işaretlenecek)_
- [x] Veri klasörü açık DACL ile korunuyor; JSON derinlik ve mesaj boyutu sınırı iki dilde aynı. _(secdir testleri, protokol vektörleri iki dilde)_

## Faz Başında Karara Bağlanacaklar
- [x] **JSON iç içe derinlik sınırı** (Faz 0 gözden geçirmesi, Önemli #3) → derinlik ≤ 64, mesaj ≤ 1 MiB; Task 1–3.
- [x] **Veri klasörü izinleri** (Faz 0 gözden geçirmesi, Önemli #4) → `secdir` paketi; Task 4.
- [x] Elle kod girişinde eşleştirme güvenliği → SAS, [ADR-0017](../adr/0017-sas-pairing-for-manual-code-entry.md) (kullanıcı kararı).
- [x] Flutter durum yönetimi → Riverpod, [ADR-0018](../adr/0018-riverpod-state-management.md).
- [x] Masaüstü ↔ yerel servis → loopback yönetim kanalı, [ADR-0019](../adr/0019-local-admin-channel.md).

---

# Faz 1 Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Telefon PC'deki `rc-service`'i ağda bulur, QR veya kod + SAS ile güvenle eşleşir, sabitlenmiş TLS kanalı üzerinden `device.info` alır; PC'de "Bu cihaz" ekranı eşleştirmeyi başlatır, onaylar ve iptal eder.

**Architecture:** `rc-service`'in worker'ı (`agent.Run`) önce veri klasörünü açık DACL ile güvenceye alır, kimliği (cihaz ID + ECDSA P-256 kendinden imzalı sertifika, özel anahtar DPAPI ile) yükler, iki dinleyici açar — dış `wss://0.0.0.0:47800/ws` ve yerel `ws://127.0.0.1:47801/admin` ([ADR-0019](../adr/0019-local-admin-channel.md)) — ve mDNS ile duyurur. Eşleştirme durum makinesi (`internal/pairing`) ağdan bağımsızdır, sahte saatle test edilir. Dart'ta bağlantı/eşleştirme/SAS mantığı saf Dart `rc_core`'da; Riverpod sağlayıcıları ve ekranlar `rc_ui`'de; platforma özgü parçalar (QR tarama → `mobile-app`, "Bu cihaz" → `desktop-app`) uygulamalarda.

**Tech Stack:** Go: `github.com/coder/websocket`, `github.com/grandcat/zeroconf`, `crypto/ecdsa`, `crypto/x509`, `golang.org/x/sys/windows` (güvenlik tanımlayıcıları, DPAPI, olay günlüğü). Dart: `package:crypto`, `dart:io` (`WebSocket`, `HttpClient`). Flutter: `flutter_riverpod`, `bonsoir`, `flutter_secure_storage`, `mobile_scanner` (yalnız `mobile-app`), `qr_flutter` (yalnız `desktop-app`). Paketlerin güncel kararlı sürümü kullanılır; kesin sürümler `go.sum`/`pubspec.lock`'ta, özet `docs/development-setup.md`'de.

**Spec:** [`docs/design/2026-12-10-remote-control-design.md`](../design/2026-12-10-remote-control-design.md) (§5.3–5.5, §6) · ADR: [0012](../adr/0012-pairing-and-certificate-pinning.md), [0017](../adr/0017-sas-pairing-for-manual-code-entry.md), [0018](../adr/0018-riverpod-state-management.md), [0019](../adr/0019-local-admin-channel.md) · Sözleşme: [`protocol/README.md`](../../protocol/README.md)

## Global Constraints

- Branch: `phase-1-connection` (`main`'den). Commit: Conventional Commits, kapsam = proje (`feat(windows-agent): …`, `docs(phase-1): …`).
- ⚠️ Hiçbir commit mesajında Claude / yapay zekâ etiketi (`Co-Authored-By`, "Generated with") **yok**. ⚠️ Push ve merge **yok** — kullanıcı onayı olmadan yapılmaz.
- Her görevin commit'i: bu dosyada kutucuklar işaretli; dokunulan projenin `docs/code-overview.md`'si güncel; protokol değiştiyse `protocol/README.md` güncel.
- Protokol sürümü `1` kalır (henüz yayımlanmadı; eklemeler geriye uyumlu).
- Portlar: dış `47800` (TLS, tüm arayüzler), yönetim `47801` (**yalnız** `127.0.0.1`). `%ProgramData%\RemoteControl\config.json` → `{"port":47800,"adminPort":47801}`; dosya yoksa bu varsayılanlar.
- Sınırlar: WebSocket mesajı ≤ **1 048 576 bayt**; JSON iç içe derinlik ≤ **64** (kök nesne = 1, her `{`/`[` +1).
- Süreler: istek yanıtı **10 sn**; bağlantıdan sonra **10 sn** içinde `hello` gelmezse kapat; `pairing.confirm` PC kararı için **120 sn**; eşleştirme oturumu **5 dk**; **5** hatalı deneme → oturum geçersiz.
- Kriptografi: sertifika ECDSA P-256, kendinden imzalı, CN `rcontrol-<deviceId>`, geçerlilik 20 yıl; parmak izi = SHA-256(DER), 64 küçük harf hex. Token = 32 rastgele bayt base64url (dolgusuz); ajan yalnız `SHA-256(token)` hex saklar. Kod = `crypto/rand` ile düzgün dağılımlı 6 hane. QR sırrı = 32 bayt base64url. Na/Nc = 32 bayt, JSON'da base64url (dolgusuz). SAS/taahhüt: [ADR-0017](../adr/0017-sas-pairing-for-manual-code-entry.md). Sırlar sabit zamanlı karşılaştırılır.
- QR URI: `rcontrol://pair?v=1&host=<ipv4>&port=<port>&id=<deviceId>&fp=<hex64>&s=<qrSecret>&name=<url-kodlu ad>`.
- Ajan veri dosyaları (`%ProgramData%\RemoteControl`, klasör DACL `D:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)`): `device.json`, `cert.pem`, `key.dpapi`, `paired.json`, `admin.token` (dosyaya ek `(A;;FR;;;IU)`), `config.json`, `logs\service.log`.
- Kumanda depolama (`flutter_secure_storage`): `rc.clientId` (UUID v4), `rc.pairedAgents` (JSON liste).
- Arayüz metinleri Türkçe, yalnız `rc_ui` ARB üzerinden; Material importu `package:material_ui/material_ui.dart`.
- Güvenlik duvarı: `install` → gelen kural `Remote Control Agent`, TCP `<port>`, **yalnız Private profil**, program = servis exe'si; `uninstall` kaldırır. UPnP/port yönlendirme yok.

## Review Focus

1. **Eşleştirme kötüye kullanımı** — yanlış kodu tekrar deneme, süresi dolmuş/tekrar kullanılan kod, SAS beklerken ikinci `pairing.begin`, yeniden bağlanarak deneme sayacını sıfırlama, iptal edilmiş token'la bağlanma → hepsi reddedilir, sayaç bağlantıya değil oturuma bağlıdır. → Task 6, Task 7 testleri.
2. **Eşleşmemiş/kurallara uymayan istemci** — `hello`'dan önce mesaj, eşleşmeden `device.info`, 1 MiB'tan büyük çerçeve, derin JSON, rastgele bayt → tipli hata veya bağlantı kapanır; servis çalışmaya devam eder. → Task 2 (fuzz), Task 7.
3. **Sertifika değişimi** — ajan kimliği yeniden üretildi → kumanda bağlanmaz, "Cihazın kimliği değişti" uyarısı gösterir, sessizce yeniden sabitlemez. → Task 10, Task 11.
4. **Ağ kenar durumları** — ajan kapalı/ulaşılamaz, eşleştirme ortasında bağlantı kopması, VPN'de mDNS yok (elle IP) → Türkçe anlaşılır hata, sonsuz bekleme yok. → Task 10, Task 11.
5. **Önceden oluşturulmuş/bağlantılı veri klasörü** — yönetici olmayan kullanıcının önceden açtığı klasör, junction'lı klasör, sembolik/sabit bağlı log dosyası → servis içinden yazmaz, hatayı olay günlüğüne yazıp durur. → Task 4.

---

### Task 1: Protokol şartnamesi eklemeleri ve test vektörleri

**Files:**
- Modify: `protocol/README.md`, `protocol/vectors/README.md`
- Create: `protocol/vectors/valid/{error_data_null,hello_with_token,depth_64}.json`, `protocol/vectors/invalid/{null_root,string_id,params_null,trailing_garbage,id_too_large,depth_65}.json`, `protocol/vectors/sas/{basic,leading_zero,unicode_client}.json`, `protocol/tools/sas_reference.py`

**Interfaces:**
- Produces (şartname — sonraki tüm görevler buna uyar):
  - §1 Sınırlar (1 MiB, derinlik 64 ve tanımı). Çözücü derinliği `jsonDecode`/`Unmarshal`'dan **önce**, ham metinde dize dışındaki `{`/`[` sayarak denetler.
  - §2 `error.data: null` → yok sayılır (kanonik biçimde yazılmaz). Kodlayıcılar geçersiz mesajı (id aralık dışı, boş `method`/`event`, nesne olmayan `params`/`data`) kodlamayı reddeder.
  - §4 `hello`: isteğe bağlı `token`. Yanıt: ajan bilgisi + `paired` + (token verilip geçersizse) `"tokenRejected": true`. İlk mesaj `hello` değilse → `invalid_message` hatası ve kapatma. 10 sn içinde `hello` yoksa kapatma.
  - §5.1 `pairing.claim {secret, clientId, clientName, platform}` → `{token, deviceId, deviceName}`; `pairing.begin {code, clientId, clientName, platform}` → `{commitment}`; `pairing.reveal {nonce}` → `{nonce}`; `pairing.confirm {}` → `{token, deviceId, deviceName}` (PC onayından sonra). Hatalar: yanlış sır/kod → `unauthorized` + `data: {remainingAttempts}`; oturum yok/süresi doldu/deneme bitti → `unauthorized`; başka SAS sürüyor → `unavailable`; PC reddetti → `unauthorized`; 120 sn → `unavailable`.
  - §5.2 `device.info {}` → `{deviceId, deviceName, platform, osVersion, appVersion}` (yalnız eşleşmiş).
  - §5.3 `admin.*` (yalnız yönetim dinleyicisi): `admin.pairing.start {}` → `{code, qrUri, expiresAt}` (RFC 3339 UTC); `admin.pairing.cancel {}`; `admin.pairing.decide {approve}`; `admin.devices.list {}` → `{devices: [{clientId, name, platform, pairedAt, lastSeenAt}]}`; `admin.devices.revoke {clientId}`. Olaylar: `admin.pairing.sasPending {sas, clientName, platform}`, `admin.pairing.completed {clientId, name}`, `admin.pairing.failed {reason}` (`reason` ∈ `expired|attempts|rejected|cancelled|timeout`).
  - §6 SAS ve taahhüt algoritması (ADR-0017 metni, bayt düzeyinde). §7 QR URI biçimi.
  - SAS vektör biçimi: `{"description","na","nc","fingerprint","clientId","commitment","sas"}` (na/nc/commitment hex, fingerprint hex64, sas 6 hane).

- [x] **Adım 1:** `protocol/README.md`'ye yukarıdaki bölümleri yaz; ad alanı tablosuna `admin.*` (Faz 1, yalnız yerel) satırını ekle.
- [x] **Adım 2:** `sas_reference.py` (yalnız standart kütüphane: `hashlib`, `hmac`) — `--write` vektörleri üretir, `--check` mevcut vektörleri doğrular. Girdiler sabit hex. `leading_zero` vektörü, SAS'ı `0` ile başlayan bir `clientId` aranarak bulunur; `unicode_client` `clientId` = `"telefon-Çağrı-İş"`.
- [x] **Adım 3:** Zarf vektörlerini yaz. `depth_64`/`depth_65` betikle üretilir (`params` içinde iç içe diziler). `id_too_large` = `9007199254740992`. `trailing_garbage` = `{"id":1,"method":"a"} x`.
- [x] **Adım 4:** `python protocol/tools/sas_reference.py --check` → `3/3 OK`. `vectors/README.md` sayıları: valid 12, invalid 21, sas 3.
- [x] **Adım 5: Commit** — `docs(protocol): Faz 1 metotları, sınırlar, SAS ve QR biçimi; test vektörleri`

> Not: Bu commit'ten sonra Go ve Dart vektör sayısı testleri kırmızıdır; Task 2 ve 3 yeşile döndürür (iki görev de bu commit'in üzerine kurulur).

---

### Task 2: Go — protokol sınırları, kodlayıcı doğrulaması, SAS

**Files:**
- Modify: `windows-agent/internal/protocol/message.go`, `message_test.go`
- Create: `windows-agent/internal/protocol/limits.go`, `fuzz_test.go`, `windows-agent/internal/pairing/sas.go`, `sas_test.go`

**Interfaces:**
- Consumes: Task 1 vektörleri.
- Produces:
  - `protocol.MaxMessageBytes = 1 << 20`, `protocol.MaxDepth = 64`; `Decode` derinliği ham metinde önce denetler.
  - `Encode(m Message) ([]byte, error)` geçersiz mesajda `ErrInvalidMessage` sarar; `error.data` `null` ise yazılmaz.
  - `pairing.Commitment(na []byte) [32]byte`; `pairing.SAS(na, nc []byte, fingerprint [32]byte, clientID string) string` (6 hane, baştaki sıfırlarla).

- [x] **Adım 1: Başarısız testler** — vektör sayıları (12/21); `TestEncodeRejectsInvalid` (id −5, id 2^53, boş method, `Params: json.RawMessage("[1]")`, boş event); `TestErrorDataNullOmitted`; `TestSASVectors` ve `TestCommitmentVectors` (`protocol/vectors/sas/*.json`); `jsonEqual` `UseNumber` ile karşılaştırır (Faz 0 küçük bulgusu).
- [x] **Adım 2:** `go test ./internal/...` → FAIL (yeni vektörler + tanımsız `pairing`).
- [x] **Adım 3:** Uygula; `FuzzDecode` ekle (çözülebilen her mesaj yeniden kodlanabilir, panik yok; tohumlar = tüm vektörler).
- [x] **Adım 4:** `go test ./...` PASS; `go test ./internal/protocol -fuzz FuzzDecode -fuzztime 30s` → bulgu yok.
- [x] **Adım 5: Commit** — `feat(windows-agent): protokol sınırları, kodlayıcı doğrulaması ve SAS`

---

### Task 3: Dart `rc_core` — protokol sınırları, kodlayıcı doğrulaması, SAS

**Files:**
- Modify: `packages/rc_core/lib/src/protocol/codec.dart`, `message.dart`, `lib/rc_core.dart`, `pubspec.yaml` (`crypto`), `test/protocol/vectors_test.dart`
- Create: `packages/rc_core/lib/src/pairing/sas.dart`, `test/pairing/sas_test.dart`

**Interfaces:**
- Produces: `kMaxMessageBytes = 1048576`, `kMaxDepth = 64`; `decodeMessage` derinliği önce denetler; `encodeMessage` geçersiz mesajda ve JSON'a çevrilemeyen değerde `RcProtocolException` atar; çözülen `params`/`data` her zaman değiştirilemez `Map` (eksikse de). `Uint8List computeCommitment(Uint8List na)`; `String computeSas({required Uint8List na, required Uint8List nc, required Uint8List fingerprint, required String clientId})`.

- [x] **Adım 1: Başarısız testler** — vektör sayıları; `encodeMessage(RcRequest(-5,'x'))` ve `RcRequest(1,'')` ve `params: {'t': DateTime(2026)}` → `RcProtocolException`; `error_data_null` kanonik biçimi; derinlik 5000 → `RcProtocolException` (StackOverflowError değil); SAS/taahhüt vektörleri.
- [x] **Adım 2:** `dart test` → FAIL. **Adım 3:** Uygula. **Adım 4:** `dart test` PASS, `dart analyze` temiz.
- [x] **Adım 5: Commit** — `feat(rc_core): protokol sınırları, kodlayıcı doğrulaması ve SAS`

---

### Task 4: `windows-agent` — güvenli veri klasörü ve log dosyası

**Files:**
- Create: `windows-agent/internal/secdir/secdir.go`, `secdir_test.go`
- Modify: `internal/logging/logging.go` (dosyayı `secdir.OpenAppend` ile açar), `cmd/rc-service/main.go` (log açmadan önce `secdir.Ensure`), `internal/service/manage.go` (olay günlüğü kaynağı kaydı/silme)

**Interfaces:**
- Produces:
  - `type Options struct { AllowedOwners []*windows.SID; ExtraSDDL string }`; `secdir.ProductionOptions()` → SYSTEM + Administrators, `ExtraSDDL` boş.
  - `secdir.Ensure(path string, opt Options) error` — yoksa oluşturur; varsa: reparse point (junction/symlink) ise veya sahibi izinli değilse `ErrUntrustedDir`; değilse korumalı DACL `D:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)`'yı yeniden uygular. `ExtraSDDL` (ör. `(A;OICI;FA;;;<kullanıcı SID>)`) DACL'ye eklenir — testler ve `rc-testagent` kendi klasörlerini yönetebilsin diye.
  - `secdir.WriteFileAtomic(path string, data []byte, extraACE string) error` (geçici dosya + `MoveFileEx` değiştir).
  - `secdir.OpenAppend(path string) (*os.File, error)` — `FILE_FLAG_OPEN_REPARSE_POINT` ile açar; tutamaç reparse point ise veya `NumberOfLinks > 1` ise `ErrUntrustedFile`.
  - Servis, `secdir.Ensure` veya log açma başarısızsa hatayı Windows olay günlüğüne (`eventlog`, kaynak `RemoteControlAgent`) yazar, çıkış kodu 1.

- [x] **Adım 1: Başarısız testler** (`t.TempDir()`):
  - `TestEnsureCreatesProtectedDACL` — oluşan klasörün SDDL'i `P` bayrağı ve SY/BA FA ACE'leri içerir; devralınan ACE yok.
  - `TestEnsureRejectsJunction` — `mklink /J` ile junction (yetki gerektirmez) → `ErrUntrustedDir`.
  - `TestEnsureRejectsForeignOwner` — `AllowedOwners` yalnız SYSTEM iken kullanıcının açtığı klasör → `ErrUntrustedDir`.
  - `TestOpenAppendRejectsSymlink` — dosya sembolik bağı; oluşturulamıyorsa `t.Skip("sembolik bağ oluşturulamadı: Geliştirici Modu kapalı")`.
  - `TestOpenAppendRejectsHardLink` — `os.Link` ile ikinci ad → `ErrUntrustedFile`.
  - `TestWriteFileAtomicAppliesExtraACE` — `(A;;FR;;;IU)` eklenmiş SDDL.
- [x] **Adım 2:** `go test ./internal/secdir` → FAIL. **Adım 3:** Uygula (`windows.SecurityDescriptorFromString`, `SetNamedSecurityInfo` + `PROTECTED_DACL_SECURITY_INFORMATION`, `GetFileInformationByHandle`). **Adım 4:** `go test ./...` PASS, `build.ps1` PASS.
- [x] **Adım 5:** Faz 0'daki `TestLoggingOpenCreatesDirAndAppends` yeşil kalır.
- [x] **Adım 6: Commit** — `feat(windows-agent): veri klasörü DACL ve bağlantıya karşı korumalı log`

---

### Task 5: `windows-agent` — kimlik, eşleşmiş cihaz deposu, yönetim token'ı, ayarlar

**Files:**
- Create: `internal/identity/{identity.go,dpapi.go,identity_test.go}`, `internal/store/{paired.go,paired_test.go}`, `internal/config/{config.go,config_test.go}`

**Interfaces:**
- Consumes: `secdir.WriteFileAtomic`.
- Produces:
  - `identity.LoadOrCreate(dir string) (*Identity, error)`; `type Identity struct { DeviceID, DeviceName string; Cert tls.Certificate; Fingerprint [32]byte }`; `(*Identity).FingerprintHex() string`. `DeviceName` varsayılanı bilgisayar adı. Dosyalar: `device.json {deviceId, deviceName}`, `cert.pem`, `key.dpapi` (`CryptProtectData`, `CRYPTPROTECT_LOCAL_MACHINE`). Biri var biri yoksa veya bozuksa → `ErrCorruptIdentity` (**sessizce yeniden üretmez**; mesaj üç dosyanın silinmesini ve yeniden eşleştirme gerektiğini söyler).
  - `identity.LoadOrCreateAdminToken(dir string) (string, error)` — `admin.token`, 43 karakter base64url, ek ACE `(A;;FR;;;IU)`.
  - `store.Open(path string) (*PairedStore, error)`; `type Device struct { ClientID, Name, Platform string; TokenHash string; PairedAt, LastSeenAt time.Time }`; `(*PairedStore).Add(d Device, token string) error` (aynı `ClientID` varsa eski token'ın yerine geçer), `FindByToken(token string) (Device, bool)`, `Remove(clientID string) bool`, `List() []Device`, `Touch(clientID string, t time.Time) error`. Her değişiklik `WriteFileAtomic` ile diske; eşzamanlı kullanım güvenli (`sync.Mutex`).
  - `config.Load(path string) (Config, error)`; `type Config struct { Port, AdminPort int }`; dosya yoksa varsayılanlar; geçersiz port (1–65535 dışı, ikisi eşit) → hata.

- [x] **Adım 1: Başarısız testler** — `TestLoadOrCreateStable` (iki çağrı → aynı ID ve parmak izi; sertifika CN ve P-256 doğru); `TestCorruptKeyIsError`; `TestMissingCertIsError`; `TestAdminTokenFormatAndACL`; `TestPairedStoreRoundTrip` (Türkçe ad "Çağrı'nın Telefonu"); `TestFindByTokenAfterReplace` (eski token bulunmaz); `TestStoreKeepsOnlyHash` (dosyada düz token yok); `TestConfigDefaultsAndValidation`.
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** `go test ./...` PASS.
- [x] **Adım 5: Commit** — `feat(windows-agent): cihaz kimliği, sertifika, eşleşmiş cihaz deposu`

---

### Task 6: `windows-agent` — eşleştirme durum makinesi

**Files:**
- Create: `internal/pairing/{manager.go,manager_test.go}`

**Interfaces:**
- Consumes: `pairing.Commitment`, `pairing.SAS`.
- Produces:
  - `NewManager(fingerprint [32]byte, now func() time.Time, rnd io.Reader) *Manager`
  - `type Client struct { ID, Name, Platform string }`; `type Offer struct { Code, QRSecret string; ExpiresAt time.Time }`
  - `(*Manager).Start() (Offer, error)` (öncekini geçersiz kılar), `Cancel()`
  - `Claim(secret string, c Client) error` — yalnız QR sırrı; başarı oturumu tüketir.
  - `Begin(code string, c Client) (commitment [32]byte, err error)` — yalnız 6 haneli kod.
  - `Reveal(nc []byte) (na []byte, sas string, err error)`
  - `Confirm(ctx context.Context) (Client, error)` — `Decide` veya `ctx` bitene kadar bekler.
  - `Decide(approve bool) error`
  - `Events() <-chan Event` — `Event{Kind: "sasPending"|"completed"|"failed", SAS, Reason string; Client Client}`.
  - Hatalar: `ErrNoSession`, `ErrExpired`, `*WrongSecretError{Remaining int}`, `ErrTooManyAttempts`, `ErrBusy`, `ErrRejected`, `ErrBadState`.
  - Kurallar: deneme sayacı oturuma aittir; yanlış sır ve yanlış kod aynı sayaçtan düşer; reddetme ve `Confirm` zaman aşımı oturumu geçersiz kılar; QR sırrı `Begin`'i, kod `Claim`'i açmaz.

- [x] **Adım 1: Başarısız testler** (sahte saat + sabit rastgele okuyucu):
  - `TestClaimWithQRSecret`, `TestClaimRejectsCode` (kod `Claim`'de geçmez), `TestBeginRejectsQRSecret`.
  - `TestFiveWrongAttemptsInvalidate` (kalan 4,3,2,1,0; 6. denemede doğru kod → `ErrTooManyAttempts`).
  - `TestExpiresAfterFiveMinutes` (4:59 geçerli, 5:00 `ErrExpired`).
  - `TestSingleUse`, `TestStartReplacesPrevious`.
  - `TestBeginWhileSASPendingIsBusy`, `TestRevealBeforeBeginIsBadState`.
  - `TestSASFlowMatchesVector` (rastgele okuyucu `basic` vektörünün Na'sını verir → SAS vektörle aynı).
  - `TestRejectInvalidatesSession`, `TestConfirmContextTimeoutInvalidates`, `TestEventsEmitted`.
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** `go test -race ./internal/pairing` PASS.
- [x] **Adım 5: Commit** — `feat(windows-agent): eşleştirme durum makinesi (QR sırrı ve SAS)`

---

### Task 7: `windows-agent` — kontrol sunucusu (`/ws`)

**Files:**
- Create: `internal/server/{control.go,conn.go,registry.go,control_test.go,testutil_test.go}`

**Interfaces:**
- Consumes: `protocol`, `identity.Identity`, `store.PairedStore`, `pairing.Manager`.
- Produces:
  - `type ControlDeps struct { ID *identity.Identity; Store *store.PairedStore; Pairing *pairing.Manager; Log *slog.Logger; Now func() time.Time; AppVersion, OSVersion string; HelloTimeout, ConfirmTimeout time.Duration }`
  - `NewControlServer(d ControlDeps) *ControlServer`; `(*ControlServer).Handler() http.Handler` (`/ws`); `(*ControlServer).CloseClient(clientID string)` (iptalde açık bağlantıları kapatır).
  - Bağlantı başına: okuma sınırı `MaxMessageBytes`; ilk mesaj `hello` değilse `invalid_message` + kapat; sürüm ≠ 1 → `unsupported_version` + kapat; eşleşmemişken `pairing.*` dışı → `unauthorized`; bilinmeyen → `unknown_method`; çözülemeyen mesaj → `invalid_message` (id bilinmiyorsa `id: 0`) ve bağlantı açık kalır; başarılı eşleştirmede `store.Add` ve aynı bağlantı eşleşmiş sayılır. Ad alanı yönlendirmesi metot tablosuyla (Faz 2 `power.*` vb. buraya eklenecek).

- [x] **Adım 1: Başarısız testler** (`httptest` TLS sunucusu, Task 5 kimliği, `coder/websocket` istemcisi parmak izi doğrulamalı):
  - `TestFirstMessageMustBeHello`, `TestHelloVersionMismatchCloses`, `TestHelloTimeoutCloses` (`HelloTimeout` 100 ms).
  - `TestUnpairedCannotCallDeviceInfo` → `unauthorized`.
  - `TestQRClaimThenReconnectWithToken` → `paired: true`, `device.info`'da `deviceName` "Çalışma Masası PC" bozulmadan.
  - `TestSASFlowEndToEnd` — istemci `computeSas` eşdeğerini Go'da hesaplar; `sasPending` olayındaki SAS ile aynı; `Decide(true)` → `confirm` token döner.
  - `TestRevokedTokenRejected` — `paired: false`, `tokenRejected: true`; `CloseClient` açık bağlantıyı kapatır.
  - `TestAttemptsNotResetByReconnect` — 3 yanlış, yeniden bağlan, 2 yanlış → oturum geçersiz.
  - `TestOversizedFrameClosesConnection` (2 MiB) ve ardından yeni bağlantı kabul edilir.
  - `TestDeepJSONIsInvalidMessage`, `TestRandomFramesDoNotCrash` (50 rastgele çerçeve, sunucu ayakta).
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** `go test -race ./...` PASS.
- [x] **Adım 5: Commit** — `feat(windows-agent): TLS WebSocket kontrol sunucusu, hello ve yetki kapısı`

---

### Task 8: `windows-agent` — yönetim kanalı (`127.0.0.1:47801/admin`)

**Files:**
- Create: `internal/server/{admin.go,admin_test.go}`, `internal/netutil/{netutil.go,netutil_test.go}`

**Interfaces:**
- Consumes: `ControlServer.CloseClient`, `pairing.Manager` (`Start`, `Cancel`, `Decide`, `Events`), `store.PairedStore`.
- Produces:
  - `type AdminDeps struct { Token string; Pairing *pairing.Manager; Store *store.PairedStore; Control *ControlServer; ID *identity.Identity; Port int; HostIP func() (string, error); Log *slog.Logger }`
  - `NewAdminServer(d AdminDeps) *AdminServer`; `Handler() http.Handler` (`/admin`; `Authorization: Bearer` yoksa/yanlışsa yükseltme öncesi HTTP 401). `Pairing.Events()`'i tüm yönetim istemcilerine `admin.pairing.*` olayı olarak yayar.
  - `netutil.PrimaryIPv4() (string, error)` — varsayılan rotanın yerel adresi (UDP "bağlantısı", paket gönderilmez); yalnız loopback/link-local varsa hata.
  - `admin.pairing.start` QR URI'yi Global Constraints biçimiyle üretir.

- [x] **Adım 1: Başarısız testler** — `TestAdminRejectsMissingOrWrongToken` (401); `TestAdminPairingStartReturnsValidQRUri` (URI ayrıştırılır; `fp` = kimlik parmak izi, `s` 43 karakter, `name` Türkçe ad URL-kodlu); `TestAdminSASPendingEventAndApprove` (kontrol + yönetim sunucusu birlikte; uçtan uca SAS); `TestAdminRejectFailsPairing` (`failed`, `reason: "rejected"`); `TestAdminDevicesListAndRevoke` (iptalden sonra açık kontrol bağlantısı kapanır); `TestAdminCancel`; `TestPrimaryIPv4NotLoopback`.
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** `go test -race ./...` PASS.
- [x] **Adım 5: Commit** — `feat(windows-agent): yerel yönetim kanalı (eşleştirme başlatma, onay, iptal)`

---

### Task 9: `windows-agent` — ajan birleştirme, mDNS, güvenlik duvarı, servis sağlamlaştırma

**Files:**
- Create: `internal/agent/{agent.go,agent_test.go}`, `internal/discovery/{mdns.go,mdns_test.go}`, `internal/service/firewall.go`, `cmd/rc-testagent/main.go`
- Modify: `internal/service/{service.go,manage.go,handler_test.go}`, `cmd/rc-service/{main.go,cli.go}`, `windows-agent/docs/code-overview.md`, `docs/development-setup.md`

**Interfaces:**
- Consumes: Task 4–8'in tamamı.
- Produces:
  - `agent.Run(ctx context.Context, log *slog.Logger, opt agent.Options) error` — `Options{DataDir string; SecDir secdir.Options}`; sırası: config → kimlik → depo → yönetim token'ı → dinleyiciler (`tls.Listen` tüm arayüzler; yönetim `127.0.0.1`) → mDNS; `ctx` bitince hepsi 5 sn içinde kapanır. Service worker'ı: `func(ctx, log) error { return agent.Run(ctx, log, prodOptions) }`.
  - `discovery.TXT(i Info) []string` → `v=1`, `id=`, `name=`, `platform=windows`, `fp=`; `name` UTF-8 karakter sınırında kırpılarak her dize ≤ 255 bayt. `discovery.Announce(ctx, i Info, port int) error` (`zeroconf.Register`, örnek adı = cihaz adı).
  - `cmd/rc-testagent`: `--data <klasör> --port 0 [--auto-approve]` — geçerli kullanıcı sahipliğine izin vererek ajanı servis olmadan çalıştırır; stdout'a tek satır JSON `{port, adminPort, fingerprint, deviceId, code, qrSecret, adminToken}` yazar (Task 10 birlikte çalışma testi için). Yalnız geliştirme aracı.
  - Servis sağlamlaştırma (Faz 0 ertelenen bulguları): `Execute` durdurmada 10 sn sınır (aşılırsa çıkış 1); worker durdurma istenmeden `nil` dönerse hata sayılır (çıkış 1 → kurtarma yeniden başlatır); `Install` `Create` sonrası hata olursa servisi siler; güvenlik duvarı kuralı + olay günlüğü kaynağı ekler; `Uninstall` yalnız `ERROR_SERVICE_DOES_NOT_EXIST`'i `ErrNotInstalled` sayar, durdurma zaman aşımında `ErrMarkedForDelete` ("Servis silinmek üzere işaretlendi; bilgisayarı yeniden başlatın"); `install` sırasında `ERROR_SERVICE_MARKED_FOR_DELETE` → aynı mesaj; `run` konsoldan hata verirse stderr'e de yazar.
  - `firewallArgs(op string, port int, exe string) []string` (`netsh advfirewall firewall add|delete rule …`).

- [x] **Adım 1: Başarısız testler** — `TestTXTRecord`, `TestTXTLongTurkishNameTruncatedOnRuneBoundary`; `TestStopDeadline` (worker `ctx`'i yok sayar, sınır 100 ms → çıkış 1); `TestWorkerNilReturnIsFailure`; `TestFirewallArgs` (`profile=private`, `localport=47800`, `program=` exe); `TestAgentRunStartsAndStops` (geçici klasör, port 0, `ctx` iptali → 5 sn içinde döner, dinleyiciler kapanır).
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** `go test -race ./...` PASS; `build.ps1` PASS.
- [ ] **Adım 5: Elle doğrulama (yönetici PowerShell — kullanıcı):** _(kullanıcıda; önce Faz 0'dan kalan veri klasörü silinmeli — development-setup.md)_
  1. `rc-service install` → `sc.exe query RemoteControlAgent` RUNNING; `Get-NetFirewallRule -DisplayName "Remote Control Agent" | Select Profile` → `Private`.
  2. `(Get-Acl "$env:ProgramData\RemoteControl").Sddl` → `D:P` ile başlar, `SY` ve `BA` içerir, `BU`/`AU` içermez.
  3. `Test-NetConnection localhost -Port 47800` → `TcpTestSucceeded : True`; `netstat -ano | findstr 47801` → yalnız `127.0.0.1:47801`.
  4. `uninstall` → kural silinir.
- [x] **Adım 6: Commit** — `feat(windows-agent): ajan birleştirme, mDNS duyurusu, güvenlik duvarı ve servis sağlamlaştırma`

---

### Task 10: `rc_core` — bağlantı, sabitleme, eşleştirme istemcisi, QR URI, yönetim istemcisi

**Files:**
- Create: `packages/rc_core/lib/src/client/{connection.dart,errors.dart,hello.dart,pairing_client.dart,pairing_uri.dart,paired_agent.dart,admin_client.dart}`, `test/client/{connection_test.dart,pairing_uri_test.dart,pairing_client_test.dart,admin_client_test.dart,fake_agent.dart}`, `test/fixtures/{test_cert.pem,test_key.pem}` (yalnız test; `openssl` ile üretilir), `test/interop/interop_test.dart`, `dart_test.yaml` (`interop` etiketi varsayılan olarak atlanır)
- Modify: `lib/rc_core.dart`, `pubspec.yaml`

**Interfaces:**
- Consumes: Task 3 (`computeSas`, `computeCommitment`, codec).
- Produces:
  - `class RcConnection { static Future<RcConnection> connect({required String host, required int port, String? pinnedFingerprint, Duration timeout = const Duration(seconds: 10)}); String get peerFingerprint; Future<Object?> request(String method, [Map<String, Object?> params = const {}]); Stream<RcEvent> get events; Future<void> close(); }` — TLS doğrulaması `HttpClient.badCertificateCallback` içinde SHA-256(DER) ile; sabit parmak izi uyuşmazsa `RcPinMismatchException(expected, actual)`.
  - Hatalar: `RcRemoteException(code, message, data)`, `RcTimeoutException`, `RcConnectionClosedException` (bekleyen istekler bununla biter), `RcUnreachableException`, `RcPairingException(reason)`.
  - `class ClientIdentity { String clientId, name, platform, appVersion; }`; `Future<HelloResult> hello(RcConnection c, ClientIdentity me, {String? token})` → `HelloResult{deviceId, deviceName, platform, paired, tokenRejected}`.
  - `class DeviceInfo { deviceId, deviceName, platform, osVersion, appVersion; }`; `Future<DeviceInfo> deviceInfo(RcConnection c)`.
  - `class PairingOffer { code, qrUri; DateTime expiresAt; }`; `class PairedClient { clientId, name, platform; DateTime pairedAt, lastSeenAt; }`.
  - `PairingUri.parse(String s)` → `PairingUri{host, port, deviceId, fingerprint, secret, name}`; hatada `FormatException`.
  - `class PairedAgent { deviceId, name, host, port, fingerprint, token; toJson(); fromJson(); }`
  - `Future<PairedAgent> pairWithQr(PairingUri u, ClientIdentity me)`.
  - `class SasPairing { static Future<SasPairing> begin({required String host, required int port, required String code, required ClientIdentity me}); String get sas; Future<PairedAgent> confirm(); Future<void> cancel(); }` — taahhüt uyuşmazsa `RcPairingException('commitment')`; SAS `peerFingerprint` ile hesaplanır.
  - `class AdminClient { static Future<AdminClient> connect({int port = 47801, required String token}); Future<PairingOffer> startPairing(); Future<void> cancelPairing(); Future<void> decide(bool approve); Future<List<PairedClient>> listDevices(); Future<void> revoke(String clientId); Stream<RcEvent> get events; }`
  - `Future<String> readAdminToken({String? programData})` → `%ProgramData%\RemoteControl\admin.token`.

- [x] **Adım 1: Başarısız testler** (`fake_agent.dart`: fixture sertifikalı `HttpServer.bindSecure`):
  - `connection_test`: `pinned match`, `pin mismatch throws RcPinMismatchException`, `unpinned records fingerprint`, `request timeout`, `pending requests fail on close`, `remote error mapped`, `unreachable host fails within timeout` (kapalı port, ≤ 11 sn).
  - `pairing_uri_test`: geçerli; Türkçe ad; yanlış şema; `v=2`; kısa `fp`; eksik `s`; port aralık dışı.
  - `pairing_client_test`: QR eşleştirme; SAS akışı (sahte ajan vektör Na'sını kullanır → SAS vektörle aynı); taahhüt uyuşmazlığı; eşleştirme ortasında bağlantı kopması → `RcConnectionClosedException`.
  - `admin_client_test`: start/decide/list/revoke ve olay akışı.
- [x] **Adım 2:** `dart test` → FAIL. **Adım 3:** Uygula. **Adım 4:** `dart test` PASS, `dart analyze` temiz.
- [x] **Adım 5: Birlikte çalışma testi** — `interop_test.dart` `go run ./cmd/rc-testagent --auto-approve` başlatır, gerçek Go ajanına karşı QR ve SAS eşleştirmesini ve `device.info`'yu doğrular. Çalıştır: `dart test --tags interop` → PASS.
- [x] **Adım 6: Commit** — `feat(rc_core): TLS sabitlemeli bağlantı, eşleştirme ve yönetim istemcisi`

---

### Task 11: `rc_ui` — Riverpod, kalıcı depolama, keşif ve kumanda ekranları

**Files:**
- Create: `packages/rc_ui/lib/src/state/{providers.dart,paired_agent_store.dart,agent_discovery.dart,agent_gateway.dart}`, `lib/src/screens/{add_device_screen.dart,device_detail_screen.dart,sas_dialog.dart}`, `test/{devices_screen_test.dart,add_device_screen_test.dart,device_detail_screen_test.dart,sas_dialog_test.dart,fakes.dart}`
- Modify: `lib/src/screens/devices_screen.dart`, `lib/l10n/rc_tr.arb`, `lib/rc_ui.dart`, `pubspec.yaml` (`flutter_riverpod`, `flutter_secure_storage`, `bonsoir`, `uuid`; `intl` `any` yerine `flutter_localizations`'ın kilitlediği sürüme sabitlenir — Faz 0 küçük bulgusu)

**Interfaces:**
- Consumes: Task 10 API'si.
- Produces:
  - `abstract class PairedAgentStore { Future<List<PairedAgent>> load(); Future<void> save(List<PairedAgent> agents); Future<String> clientId(); }` + `SecurePairedAgentStore`.
  - `class DiscoveredAgent { deviceId, name, host, port, fingerprint; }`; `abstract class AgentDiscovery { Stream<List<DiscoveredAgent>> watch(); }` + `BonsoirAgentDiscovery` (`_rcontrol._tcp`).
  - `abstract class AgentGateway { Future<PairedAgent> pairWithQr(String uri); Future<SasSession> beginSas({required String host, required int port, required String code}); Future<DeviceInfo> deviceInfo(PairedAgent a); }` + `RcAgentGateway` (rc_core ile); `abstract class SasSession { String get sas; Future<PairedAgent> confirm(); Future<void> cancel(); }`.
  - Sağlayıcılar: `pairedAgentStoreProvider`, `agentDiscoveryProvider`, `agentGatewayProvider` (uygulamada/testte `overrides` ile), `pairedAgentsProvider` (`AsyncNotifier`: ekle/sil), `discoveredAgentsProvider` (eşleşmişleri hariç tutar), `deviceInfoProvider.family(deviceId)`.
  - `AddDeviceScreen({QrScanner? qrScanner})` — `typedef QrScanner = Future<String?> Function(BuildContext context)`; `null` ise QR düğmesi gizli.
  - Ekran davranışları: `DevicesScreen` "Eşleşmiş cihazlar" ve "Ağda bulunanlar" bölümleri; bulunan cihaza dokununca adres önceden dolu `AddDeviceScreen`. `DeviceDetailScreen` `device.info` alanlarını gösterir; hata durumları: ulaşılamıyor ("Cihaza ulaşılamadı"), parmak izi değişti ("Cihazın kimliği değişti — güvenlik için bağlanılmadı. Cihazı kaldırıp yeniden eşleştirin."), token reddedildi ("Bu cihazla eşleştirme iptal edilmiş"). Bekleme göstergesi en fazla istek süresi kadar.

- [x] **Adım 1: Başarısız widget testleri** (sahte store/discovery/gateway ile `ProviderScope(overrides: …)`):
  - `shows paired and discovered sections` (eşleşmiş cihaz "Ağda bulunanlar"da tekrar görünmez).
  - `manual add validates port and 6-digit code` (`0`, `70000`, `12a456` → Türkçe hata).
  - `qr button hidden without scanner`.
  - `sas dialog shows code and confirm returns agent`; `sas dialog cancel calls session.cancel`.
  - `device detail shows info`; `pin mismatch shows identity-changed warning and does not retry`; `unreachable shows error, no endless spinner`; `token rejected shows revoked message`.
- [x] **Adım 2:** `flutter test` → FAIL. **Adım 3:** Uygula; ARB'ye yeni metinler. **Adım 4:** `flutter test` PASS, `flutter analyze` temiz.
- [x] **Adım 5: Commit** — `feat(rc_ui): Riverpod durumu, cihaz keşfi, eşleştirme ve cihaz ayrıntı ekranları`

---

### Task 12: `mobile-app` — kumanda bağlantısı ve QR tarama

**Files:**
- Modify: `mobile-app/lib/{main.dart,app.dart}`, `pubspec.yaml` (`flutter_riverpod`, `mobile_scanner`), `android/app/src/main/AndroidManifest.xml` (`INTERNET`; `CAMERA` eklentinin belgesine göre), `test/app_test.dart`, `docs/code-overview.md`
- Create: `mobile-app/lib/qr_scanner_page.dart`

**Interfaces:**
- Consumes: Task 11 sağlayıcıları ve `AddDeviceScreen(qrScanner:)`.
- Produces: `main()` → `ProviderScope(child: RcMobileApp())`; gerçek `SecurePairedAgentStore`, `BonsoirAgentDiscovery`, `RcAgentGateway`; `qrScanner` tam ekran tarayıcı sayfasını açar, `rcontrol://` ile başlayan ilk kodu döndürür.

- [x] **Adım 1: Başarısız test** — `app opens devices screen inside ProviderScope` (sahte sağlayıcılarla); `manifest declares INTERNET in main` (`AndroidManifest.xml` metninde `android.permission.INTERNET`).
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** `flutter test`, `flutter analyze`, `flutter build apk --debug` PASS.
- [x] **Adım 5: Commit** — `feat(mobile-app): eşleştirme, keşif ve QR tarama`

---

### Task 13: `desktop-app` — "Bu cihaz" ekranı

**Files:**
- Create: `desktop-app/lib/this_device/{this_device_screen.dart,admin_gateway.dart,pairing_offer_card.dart,paired_clients_list.dart}`, `test/this_device_screen_test.dart`
- Modify: `desktop-app/lib/{main.dart,app.dart}` (`NavigationRail`: "Cihazlar" / "Bu cihaz"), `pubspec.yaml` (`flutter_riverpod`, `qr_flutter`), `packages/rc_ui/lib/l10n/rc_tr.arb`, `test/app_test.dart`, `docs/code-overview.md`

**Interfaces:**
- Consumes: `AdminClient`, `readAdminToken`.
- Produces: `abstract class AdminGateway { Future<PairingOffer> startPairing(); Future<void> cancelPairing(); Future<void> decide(bool approve); Future<List<PairedClient>> listDevices(); Future<void> revoke(String clientId); Stream<RcEvent> get events; }` + `RcAdminGateway`; `adminGatewayProvider` (`FutureProvider`; token okunamaz veya bağlantı kurulamazsa hata durumu).
  - Ekran: "Yeni cihaz eşleştir" → QR (`qr_flutter`, `qrUri`) + büyük 6 haneli kod + geri sayım; `sasPending` olayında "Telefondaki kod ile aynı mı?" iletişim kutusu (SAS, istemci adı; Onayla/Reddet); `completed`/`failed` sonrası liste yenilenir; eşleşmiş cihazlar listesi + "İptal et" (onay iletişim kutusu); servis erişilemezse "Servis çalışmıyor veya bu kullanıcının yetkisi yok" + "Yeniden dene".

- [x] **Adım 1: Başarısız widget testleri** (sahte `AdminGateway`): `service unavailable shows retry`; `start pairing shows code, QR and countdown`; `sasPending opens dialog; approve calls decide(true)`; `reject calls decide(false)`; `revoke asks confirmation then calls revoke`.
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** `flutter test`, `flutter analyze`, `flutter build windows --debug` PASS.
- [x] **Adım 5: Commit** — `feat(desktop-app): Bu cihaz ekranı — eşleştirme, SAS onayı ve iptal`

---

### Task 14: Uçtan uca demo ve faz kapanışı

**Files:**
- Modify: bu dosya (kabul ölçütleri, ilerleme notları), `docs/README.md`, `docs/development-setup.md`, `docs/prompts/sessions/…`

- [x] **Adım 1:** Tüm doğrulamalar _(hepsi yeşil; istisnalar: `-race` yerine `-count=2` — makinede cgo yok; `flutter build windows` Geliştirici Modu ister — kullanıcı adımı)_: `rc_core` (`dart test`, `dart test --tags interop`, `dart analyze`), `rc_ui`/`desktop-app`/`mobile-app` (`flutter test`, `flutter analyze`), `windows-agent` (`build.ps1`, `go test -race ./...`), `flutter build windows --debug`, `flutter build apk --debug`.
- [ ] **Adım 2: Elle demo (kullanıcı — yönetici PowerShell + telefon aynı Wi-Fi'de):**
  1. `rc-service install` → servis çalışıyor, güvenlik duvarı kuralı var (Wi-Fi ağ profili **Özel** olmalı).
  2. Telefonda uygulama → "Ağda bulunanlar"da PC görünüyor (mDNS).
  3. PC'de "Bu cihaz" → "Yeni cihaz eşleştir" → telefonda QR ile eşleş → telefonda cihaz ayrıntısı (`device.info`).
  4. PC'de telefonu iptal et → telefonda "eşleştirme iptal edilmiş".
  5. Elle yol: telefonda IP + kod → iki ekranda aynı 6 haneli SAS → PC'de Onayla → eşleşti.
  6. 5 kez yanlış kod → oturum geçersiz mesajı.
  7. Kimlik değişimi: `uninstall`, `device.json`/`cert.pem`/`key.dpapi` sil, `install` → telefonda "Cihazın kimliği değişti" uyarısı.
  8. (İsteğe bağlı) Tailscale IP'si ile elle ekleme.
- [x] **Adım 3:** Commit mesajlarında etiket denetimi: `git log main..phase-1-connection --format=%B | grep -ciE "claude|generated with|co-authored"` → `0`.
- [x] **Adım 4:** Kabul ölçütlerini ve ilerleme notlarını işaretle; `docs/README.md` Faz 1 = 👀.
- [x] **Adım 5: Commit** — `docs(phase-1): faz kapanışı, gözden geçirmeye hazır`
- [x] **Adım 6:** Bağımsız tam branch gözden geçirmesi (en yetenekli model) → Kritik/Önemli bulgular testle düzeltilir; küçük bulgular kayda geçer. Merge/push yalnız kullanıcı onayıyla.

## İlerleme Notları

- 2026-12-11: 14 görev tek oturumda satır içi uygulandı (TDD, görev başına commit). Kararlar (ruling) ve gerekçeleri: `.superpowers/sdd/phase-1-connection/progress.md` özeti kullanıcı raporunda.
- Otomatik doğrulama: Go `go test -count=2 ./...` + `build.ps1`; `rc_core` 81 test + gerçek Go ajanına karşı interop; `rc_ui` 22, `desktop-app` 9, `mobile-app` 3 widget testi; `flutter build apk --debug` başarılı.
- Kullanıcıda kalanlar: Geliştirici Modu → `flutter build windows --debug`; Faz 0'dan kalan `C:\ProgramData\RemoteControl` silinmeli; yönetici ile `rc-service install` ve Task 9 Adım 5 + Task 14 Adım 2 elle demosu; mümkünse gcc'li ortamda `go test -race ./...`.

## Gözden Geçirme

- **Son tam branch incelemesi (Opus, bağımsız):** Kritik yok, Önemli 3 — hepsi testle düzeltildi (`fix(phase-1): son inceleme bulguları…`):
  1. Masaüstü: sekme değişince eşleştirme teklifi ve bekleyen SAS onayı kayboluyordu → `IndexedStack`.
  2. `secdir`: var olan klasörün alt öğeleri denetlenmiyordu (önceden bırakılmış kullanıcı sahipli `paired.json`/kimlik) → özyinelemeli sahip/bağlantı denetimi.
  3. Telefon: PC'nin IP'si değişince adres güncellenmiyordu → mDNS'te aynı parmak iziyle görülen yeni adres benimsenir.
- Ertelenen küçük bulgular (11) kullanıcı raporunda listelendi; sonraki fazlarda ele alınabilir.
