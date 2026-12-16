# Faz 3 — PC Dosya Yönetimi

| | |
|---|---|
| **Branch** | `phase-3-pc-files` |
| **Durum** | ✅ Tamamlandı — elle demo 2026-12-16; kullanıcı onayıyla `main`'e fast-forward merge edildi ve push edildi. |
| **Projeler** | `windows-agent`, `mobile-app`, `packages/rc_core`, `packages/rc_ui`, `protocol` |

## Amaç
Telefondan PC dosyalarında gezinme ve dosya aktarımı.

## Kabul Ölçütleri (faz sonu demo)
- [x] Sürücü listesi, klasörde gezinme, sıralama.
- [x] İndirme (HTTPS, Range ile kaldığı yerden devam) ve yükleme; ilerleme listesi.
- [x] Silme (Geri Dönüşüm Kutusu), yeniden adlandırma, klasör oluşturma; silmede onay.
- [x] Büyük dosya (≥ 2 GB) aktarımı kesilip devam ettirilebiliyor.

## Faz Başında Karara Bağlanacaklar

| Konu | Öneri | Durum |
|---|---|---|
| `fs.*` metotları, yol biçimi, indirme (Range/`If-Range`), devam ettirilebilir yükleme (`.rcpart` + `HEAD`), çakışma, kimlik doğrulama | [ADR-0022](../adr/0022-file-transfer-protocol.md) | ✅ Kabul |
| Erişim kapsamı (SYSTEM, tüm yerel sürücüler; ajanın veri klasörü yasak), Geri Dönüşüm Kutusu (oturumda `rc-session` üzerinden, yoksa kalıcı silme onayı), bağlar, gizli dosyalar | [ADR-0023](../adr/0023-file-system-access-scope.md) | ✅ Kabul — kullanıcı: tüm yerel sürücülere tam erişim |
| Faz 2 demo önerisi: kabuk süreçleri (`explorer.exe`, `dwm.exe`) sonlandırılmadan önce ek uyarı | Bu fazda küçük görev olarak (`rc_ui` İşlemler sekmesi) — Task 11 | Öneri |
| Faz 1 (11) ve Faz 2 (10) ertelenen küçük bulgular | Liste depoda yok; kullanıcı paylaşınca dosya ile ilgili olanlar bu faza alınır | Bekliyor |

# Faz 3 Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Telefondan PC dosyalarında gezinme (sürücüler, kısayollar, sıralama, gizli dosyalar), klasör oluşturma, yeniden adlandırma, silme (oturumda Geri Dönüşüm Kutusu'na, yoksa onaylı kalıcı silme) ve HTTPS üzerinden kesilince kaldığı yerden devam eden indirme/yükleme (≥ 2 GB), ilerleme listesiyle.

**Architecture:** `rc-service` iki yeni modül kazanır: `internal/fsops` (yol normalleştirme ve yasak klasör denetimi, liste/stat/klasör/ad değiştirme/kalıcı silme, kökler) ve `internal/transfer` (`/files/download` ve `/files/upload` HTTP işleyicileri: Range/`If-Range`, `.rcpart`, `HEAD` ile ofset, token doğrulama, eşzamanlılık sınırı, eski `.rcpart` temizliği). Kontrol sunucusu `fs.*` metotlarını `fsops`'a, geri dönüşümlü silmeyi IPC ile `rc-session`'a (`fs.recycle`, `SHFileOperationW` + `FOF_ALLOWUNDO`) yönlendirir; `/files` aynı TLS dinleyicisinde `/ws` ile aynı `ServeMux`'tadır. Dart'ta `rc_core` `FsClient` (komutlar) + `TransferClient` (sabitlenmiş `HttpClient` ile akışlı, devam ettirilebilir aktarım); `rc_ui` panelde **Dosyalar** sekmesi ve aktarım listesi; uygulamalar indirme hedefini sağlar (Android: Kotlin kanalıyla MediaStore `Download/RemoteControl`, Windows: kullanıcının İndirilenler klasörü).

**Tech Stack:** Go: standart `net/http` (`http.ServeContent` Range/`If-Range` için), `golang.org/x/sys/windows` (`GetFinalPathNameByHandle`, `GetLogicalDrives`, `GetDriveType`, `SHFileOperationW` shell32'den, `FILE_FLAG_OPEN_REPARSE_POINT`). Dart: `dart:io` `HttpClient` (yeni bağımlılık yok). Flutter: `file_picker` (yükleme için dosya seçimi), `path_provider` (yarım indirmelerin geçici klasörü). Kotlin: `MediaStore.Downloads` (Android 10+).

**Spec:** [`docs/design/2026-12-10-remote-control-design.md`](../design/2026-12-10-remote-control-design.md) (§5.2 dosyalar, §5.3 `/files`, §6 "Dosyalar") · ADR: [0009](../adr/0009-tls-websocket-json-control-protocol.md), [0022](../adr/0022-file-transfer-protocol.md), [0023](../adr/0023-file-system-access-scope.md), [0020](../adr/0020-service-session-helper-ipc.md) · Sözleşme: [`protocol/README.md`](../../protocol/README.md)

## Global Constraints

- Branch: `phase-3-pc-files` (`main`'den). Commit: Conventional Commits, kapsam = proje. ⚠️ Hiçbir commit mesajında Claude / yapay zekâ etiketi yok. ⚠️ Push ve merge yalnız kullanıcı onayıyla.
- Her görevin commit'i: bu dosyada kutucuklar, dokunulan projenin `docs/code-overview.md`'si, protokol değiştiyse `protocol/README.md` ve vektörler güncel.
- ⚠️ **Testler yalnız `t.TempDir()` / geçici klasörlerde dosya oluşturur, siler, yeniden adlandırır.** Kullanıcının gerçek dosyalarına dokunulmaz; gerçek Geri Dönüşüm Kutusu'na gönderme yalnız elle demoda (testte `SHFileOperationW` sahte katmanla). Büyük dosya testleri seyrek/`Truncate` ile oluşturulur ve test sonunda silinir.
- Protokol sürümü `1` kalır. Yeni metotlar ve `/files` yalnız **eşleşmiş** kumanda: WS'te eşleşmemiş → `unauthorized`; HTTP'de token yok/geçersiz/iptal → `401`.
- Yeni hata kodları: `not_found` (yol yok), `conflict` (hedef var). HTTP eşlemesi: `invalid_params`→400, `unauthorized`→401, `permission_denied`→403, `not_found`→404, `conflict`→409, Range dışı→416, sınır→429, `unavailable`→503, `internal`→500; gövde `{ "code", "message" }`.
- Yetenekler: `fs.read`, `fs.write` (her zaman `available`), `fs.recycle` (`available` | `no_session`).
- Yol kuralları: mutlak yerel yol; `..` bileşeni, göreli yol, `\\?\`, `\\.\`, UNC, ADS (`dosya:akış`) → `invalid_params`. Yasak kökler (bağlar çözüldükten sonra, büyük/küçük harf duyarsız): `%ProgramData%\RemoteControl` (her işlem) ve ajanın kurulum klasörü (yazma işlemleri) → `permission_denied`.
- Aktarım: aynı istemciden en fazla 4 eşzamanlı aktarım (5. → 429); indirme ve yükleme akışlı (bellekte tam dosya yok), 1 MiB'lik tampon; yükleme parçası `Content-Range` ile; `.rcpart` gizli öznitelikli, 24 saatten eski olanlar başlangıçta ve 24 saatte bir silinir. Ad çakışmasında `overwrite=false` → 409.
- `fs.list` en fazla 10 000 girdi döner; fazlası `truncated: true` (arayüz uyarır).
- Arayüz metinleri Türkçe, yalnız `rc_ui` ARB üzerinden; Material importu `package:material_ui/material_ui.dart`.

## Review Focus

1. **Yol kaçışı** — `..`, karışık ayırıcılar, sondaki nokta/boşluk, 8.3 kısa adları, junction/symlink ile `C:\ProgramData\RemoteControl`'e ulaşma, ADS → hepsi reddedilir; denetim normalleştirme **ve** son yol çözümlemesinden sonra yapılır. → Task 2.
2. **Bağlar** — kalıcı silme junction'ın içine inmez (hedefteki dosyalar yerinde kalır); bağın yeniden adlandırılması hedefi etkilemez. → Task 2.
3. **Devam ettirme doğruluğu** — dosya indirme sırasında değişirse `If-Range` tam yanıt verir ve kumanda yarım dosyayı atar; yükleme ofseti `HEAD` ile hep diskteki gerçek boyuttur; aynı hedefe iki eşzamanlı yükleme `.rcpart`'ı bozamaz (ikinci → 409); son baytta boyut uyuşmazsa hedef oluşmaz. → Task 3, Task 7.
4. **Kimlik ve iptal** — eşleşmesi iptal edilen cihazın süren aktarımı bir sonraki istekte 401 alır; token loglara yazılmaz. → Task 3, Task 5.
5. **Silme yolu** — oturum yokken geri dönüşüm `unavailable` (sessizce kalıcı silme **yok**); kalıcı silme yalnız `permanent: true` ile; çoklu silmede kısmi başarı tek tek raporlanır. → Task 4, Task 5, Task 9.
6. **Arayüz** — bağlantı kopunca aktarım "Duraklatıldı" olur ve "Devam et" kaldığı yerden sürer; uygulama kapanınca liste sıfırlanır ama yarım dosya kalır ve aynı dosya yeniden indirilince devam eder. → Task 8, Task 10.

---

### Task 1: Protokol — `fs.*`, `/files` ve yeni hata kodları

**Files:**
- Modify: `protocol/README.md` (§3 hata kodları + `not_found`, `conflict`; §5.2 yetenekler `fs.read|fs.write|fs.recycle`; yeni §5.8 `fs.*`; yeni §9 "Dosya aktarımı (`/files`)"; §8 IPC'ye `fs.recycle`)
- Create: `protocol/vectors/valid/{fs_roots_result,fs_list_request,fs_list_result,fs_delete_request,fs_delete_result,not_found_error}.json`

**Interfaces — Produces (tüm sonraki görevler):**
- `fs.roots {}` → `{ "separator": "\\", "roots": [ { "path", "label", "kind": "drive|desktop|documents|downloads", "totalBytes"?, "freeBytes"? } ] }`.
- `fs.list { "path", "showHidden": bool }` → `{ "path", "entries": [ { "name", "type": "file|dir|link", "linkTarget": "file|dir"|null, "size", "modified": "<RFC3339>", "hidden", "readOnly" } ], "truncated": bool }`.
- `fs.stat { "path" }` → tek girdi + `"path"`; `fs.mkdir { "path" }` → `{}`; `fs.rename { "path", "newName" }` → `{ "path": "<yeni>" }` (`newName` ayırıcı içeremez).
- `fs.delete { "paths": [..] (1..500), "permanent": bool }` → `{ "results": [ { "path", "ok": bool, "code"?: "<hata kodu>" } ] }`; `permanent: false` ve oturum yok → tüm istek `unavailable` (`data.reason: "no_session"`).
- HTTP: `GET /files/download?path=…` (Range, `ETag`, `If-Range`, `Content-Disposition`); `HEAD /files/upload?path=…` → `Upload-Offset`; `PUT /files/upload?path=…&size=N&overwrite=0|1` (`Content-Range: bytes S-E/N` isteğe bağlı) → `201` tamamlandı | `204` parça alındı (+ `Upload-Offset`).
- IPC: `fs.recycle { "paths": [..] }` → `{ "results": [ … ] }`.

- [x] **Adım 1:** README bölümlerini, hata/HTTP eşlemesini, yol kurallarını ve aktarım örneğini (kesilen yüklemenin devamı) yaz.
- [x] **Adım 2:** Vektörleri ekle; Go `go test ./internal/protocol` ve Dart `dart test test/protocol` → PASS (yeni hata kodları iki tarafın sabitlerine eklenir).
- [x] **Adım 3: Commit** — `docs(protocol): Faz 3 dosya metotları, /files aktarımı ve yeni hata kodları`

### Task 2: `windows-agent` — yol denetimi ve dosya işlemleri (`internal/fsops`)

**Files:** Create `windows-agent/internal/fsops/{path.go,path_windows.go,ops.go,roots_windows.go,fsops_test.go}`

**Interfaces — Produces:**
- `fsops.New(opts Options) *FS` — `Options{ Forbidden []string; ReadOnly []string; MaxEntries int; ProfileDir func() (string, bool) }`.
- `(*FS).Resolve(p string, write bool) (string, error)` — normalleştirir, bağları `GetFinalPathNameByHandle` ile çözer, yasak/salt okunur köke göre `ErrForbidden`; biçim hatası `ErrInvalidPath`; yok → `ErrNotFound` (oluşturma işlemlerinde üst klasör çözülür).
- `List(p string, showHidden bool) (Listing, error)`, `Stat(p) (Entry, error)`, `Mkdir(p) error`, `Rename(p, newName string) (string, error)`, `DeletePermanent(p string) error` (bağları izlemez), `Roots() ([]Root, error)`; hatalar `ErrForbidden`, `ErrNotFound`, `ErrExists`, `ErrInvalidPath`, `ErrAccessDenied`.

- [x] **Adım 1: Başarısız testler** (hepsi `t.TempDir()`): `TestResolveRejectsMalformed` (göreli, `..`, UNC, `\\?\`, ADS, boş), `TestResolveForbiddenRoot` (yasak kök, alt klasörü, farklı büyük/küçük harf, sondaki `\`), `TestResolveForbiddenThroughJunction` (geçici klasörde yasak köke işaret eden junction → `ErrForbidden`), `TestResolveReadOnlyRoot` (okuma serbest, yazma `ErrForbidden`), `TestListTypesAndHidden` (dosya, klasör, junction `link`/`dir`, gizli yalnız `showHidden` ile), `TestListTruncates` (MaxEntries=3), `TestMkdirExists` (`ErrExists`), `TestRenameRejectsSeparator`, `TestRenameExisting` (`ErrExists`), `TestDeletePermanentDoesNotFollowJunction` (junction silinir, hedefteki dosya yerinde), `TestDeletePermanentRecursive`, `TestRootsIncludesSystemDrive`.
- [x] **Adım 2:** `go test ./internal/fsops` → FAIL. **Adım 3:** Uygula. **Adım 4:** PASS, `go vet` temiz.
- [x] **Adım 5: Commit** — `feat(windows-agent): yol denetimi ve dosya işlemleri (liste, klasör, ad değiştirme, kalıcı silme)`

### Task 3: `windows-agent` — `/files` aktarım işleyicileri (`internal/transfer`)

**Files:** Create `windows-agent/internal/transfer/{handler.go,upload.go,download.go,cleanup.go,transfer_test.go}`

**Interfaces — Consumes:** Task 2 `FS.Resolve`. **Produces:** `transfer.New(fs *fsops.FS, auth func(token string) (clientID string, ok bool), opts Options) *Handler` (`http.Handler`, `/files/download`, `/files/upload`); `Options{ MaxPerClient int (4); StaleAfter time.Duration (24 sa); Now func() time.Time }`; `(*Handler).Cleanup(roots []string)`.

- [x] **Adım 1: Başarısız testler** (`httptest`, geçici klasör, sahte `auth`): `TestDownloadRequiresToken` (yok/yanlış → 401), `TestDownloadFullAndRange` (`Range: bytes=10-` → 206, doğru bayt), `TestDownloadIfRangeChanged` (dosya değişti → 200 tam), `TestDownloadForbiddenAndMissing` (403/404), `TestDownloadLargeOffset` (`Truncate` ile 3 GiB seyrek dosya, `Range: bytes=2684354560-` → doğru uzunluk), `TestUploadWholeFile` (201, içerik aynı, `.rcpart` yok), `TestUploadResume` (ilk parça kesilir → `HEAD` ofset = alınan → kalan `Content-Range` ile → 201), `TestUploadWrongOffset` (ofset uyuşmaz → 409 + doğru `Upload-Offset`), `TestUploadConflict` (hedef var, `overwrite=0` → 409; `overwrite=1` → 201), `TestUploadSizeMismatch` (fazla bayt → 400, hedef oluşmaz), `TestUploadConcurrentSameTarget` (ikinci → 409), `TestPerClientLimit` (5. eşzamanlı → 429), `TestRcpartHidden`, `TestCleanupRemovesStale` (sahte saat: 25 sa önceki silinir, 1 sa önceki kalır), `TestTokenNotLogged`.
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula (`http.ServeContent`; yükleme `O_WRONLY` + `Seek`, `fsync` sonra `MoveFileEx(REPLACE_EXISTING)` yalnız `overwrite=1`). **Adım 4:** PASS (`-count=2`).
- [x] **Adım 5: Commit** — `feat(windows-agent): devam ettirilebilir indirme ve yükleme (/files)`

### Task 4: `windows-agent` — `rc-session` geri dönüşüm (`fs.recycle`)

**Files:** Modify `windows-agent/internal/helper/{helper.go,helper_test.go}`; Create `internal/helper/recycle_windows.go`

**Interfaces — Produces:** `Ops` + `Recycle(path string) error`; `WindowsOps.Recycle` → `SHFileOperationW(FO_DELETE, FOF_ALLOWUNDO|FOF_NOCONFIRMATION|FOF_NOERRORUI|FOF_SILENT)`; işleyicide `fs.recycle { paths }` → yol başına sonuç (`ok` / `permission_denied` / `not_found` / `unavailable`).

- [x] **Adım 1: Başarısız testler** (sahte Ops): `TestRecycleDispatch` (her yol için Recycle çağrılır, sonuçlar sırayla), `TestRecycleParamsValidated` (boş liste, 501 yol, göreli yol → `invalid_params`), `TestRecycleErrorMapping` (erişim reddi → `permission_denied`, yok → `not_found`). **Gerçek `SHFileOperationW` testte çağrılmaz.**
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** PASS.
- [x] **Adım 5: Commit** — `feat(windows-agent): rc-session Geri Dönüşüm Kutusu'na silme`

### Task 5: `windows-agent` — kontrol sunucusuna bağlama, yetenekler

**Files:** Modify `internal/server/{control.go,capabilities.go,control_test.go,testutil_test.go}`, `internal/agent/{agent.go,agent_test.go}`, `cmd/rc-service/main.go`, `cmd/rc-testagent/main.go`; Create `internal/server/fs.go`

**Interfaces — Consumes:** Task 2–4. **Produces:** `ControlDeps` + `FS *fsops.FS`, `Files http.Handler`; `fs.*` metotları; `Handler()` mux'ına `/files/`; yetenekler `fs.read`, `fs.write`, `fs.recycle`. `agent.Run`: yasak kökler (`DataDir`, kurulum klasörü yazma), `.rcpart` temizliği başlangıçta + 24 saatte bir. `rc-testagent --fs-root <klasör>` (interop için yalnız bu kök altına izin; verilmezse dosya yetenekleri `unsupported`).

- [x] **Adım 1: Başarısız testler:** `TestFsMethodsRequirePairing`, `TestFsListAndStat`, `TestFsErrorCodes` (yasak → `permission_denied`, yok → `not_found`, var → `conflict`, biçim → `invalid_params`), `TestFsDeleteRecycleWithoutSession` (`unavailable`, `data.reason`, dosya yerinde), `TestFsDeleteRecycleForwarded` (sahte yardımcı), `TestFsDeletePermanentPartial` (biri yasak, biri başarılı → sonuçlar ayrı), `TestCapabilitiesFsRecycleNoSession`, `TestFilesRouteUsesPairedToken` (eşleşmiş token 200, iptal edilen 401), `TestDataDirForbidden` (gerçek `agent.Run` ile `paired.json` indirilemez → 403).
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** PASS; `scripts\build.ps1` exit 0.
- [x] **Adım 5: Commit** — `feat(windows-agent): fs metotları, /files yolu ve dosya yetenekleri`

### Task 6: `rc_core` — `FsClient`

**Files:** Create `packages/rc_core/lib/src/client/{fs_client.dart,fs_models.dart}`, `test/client/fs_client_test.dart`; Modify `lib/rc_core.dart`, `lib/src/protocol/error_codes.dart`

**Interfaces — Produces:** `FsRoot`, `FsEntry` (`isDir`, `isLink`), `FsListing`, `DeleteResult`; `class FsClient { FsClient(RcConnection c); Future<FsRoots> roots(); Future<FsListing> list(String path, {bool showHidden = false}); Future<FsEntry> stat(String path); Future<void> mkdir(String path); Future<String> rename(String path, String newName); Future<List<DeleteResult>> delete(List<String> paths, {bool permanent = false}); String join(String dir, String name); }` — `unavailable` + `no_session` → `RcNoSessionException`; yanlış tipli yanıt → `RcProtocolMismatchException`.

- [x] **Adım 1: Başarısız testler** (sahte ajan): her metodun parametreleri ve ayrıştırması, `join` (`C:\` + `a` → `C:\a`; `C:\x` + `a` → `C:\x\a`; `/` ayırıcı), yeni hata kodları, `RcNoSessionException`.
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** `dart test`, `dart analyze` → PASS/temiz.
- [x] **Adım 5: Commit** — `feat(rc_core): dosya işlemleri istemcisi`

### Task 7: `rc_core` — `TransferClient` (devam ettirilebilir indirme/yükleme)

**Files:** Create `packages/rc_core/lib/src/client/transfer_client.dart`, `test/client/transfer_client_test.dart`; Modify `lib/src/client/connection.dart` (sabitlenmiş `HttpClient` üreticisini paylaş), `test/interop/interop_test.dart`

**Interfaces — Produces:** `class TransferClient { TransferClient(PairedAgent a, {required String token}); Transfer download(String remotePath, File partial, {String? etag}); Transfer upload(File local, String remotePath, {bool overwrite = false}); }`; `class Transfer { Stream<TransferProgress> get progress; Future<TransferResult> get done; void cancel(); }`; `TransferProgress{ transferred, total }`; `TransferResult{ etag, completed }`; hatalar: `RcTransferConflict` (409), `RcTransferChanged` (`If-Range` → 200: yarım dosya sıfırlandı ve baştan alındı bilgisi), `RcConnectionClosedException`.

- [x] **Adım 1: Başarısız testler** (yerel sahte HTTPS sunucusu): indirme baştan ve `partial` dosyası varsa `Range: bytes=<boyut>-` + `If-Range`; 200 gelirse yarım dosya kesilip baştan yazılır; yükleme `HEAD` → kalan parça `Content-Range`; 409 → `RcTransferConflict`; iptal akışı durdurur ve yarım dosya kalır; ilerleme olayları artan. Birlikte çalışma (gerçek `rc-testagent --fs-root`): 8 MiB dosya indir, 3 MiB'de iptal, devam et → SHA-256 aynı; aynı şekilde yükleme.
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** `dart test`, `dart test --tags interop --run-skipped`, `dart analyze` → PASS/temiz.
- [x] **Adım 5: Commit** — `feat(rc_core): devam ettirilebilir dosya aktarımı`

### Task 8: `rc_ui` — Dosyalar sekmesi (gezinme ve işlemler)

**Files:** Create `packages/rc_ui/lib/src/screens/panel/{files_tab.dart,file_actions.dart}`, `lib/src/state/files_providers.dart`, `test/panel_files_test.dart`; Modify `device_panel_screen.dart`, `lib/src/state/agent_session.dart` (`AgentSession` + `fs`), `lib/l10n/rc_tr.arb`, `test/fakes.dart`

**Interfaces — Produces:** `fsListingProvider.family((deviceId, path, showHidden))`; sekme yalnız `fs.read` yeteneği varsa; kökler → klasör → üst klasöre dön, yol çubuğu (breadcrumb); sıralama ad / boyut / tarih (klasörler önce); "Gizli dosyaları göster" (varsayılan kapalı, cihaz başına hatırlanır); uzun basma/menü: yeniden adlandır, sil, indir; "Yeni klasör"; çoklu seçim + sil.

- [x] **Adım 1: Başarısız widget testleri** (sahte oturum): `roots then navigate into folder and back`, `sort by size keeps folders first`, `hidden files toggle`, `mkdir validates name and refreshes`, `rename rejects separators`, `delete asks confirmation and recycles`, `delete without session offers permanent delete` (ikinci onay "Kalıcı olarak silinecek"), `partial delete failures listed`, `forbidden folder shows permission message`, `truncated listing shows warning`, `files tab hidden without fs.read`.
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** `flutter test`, `flutter analyze` → PASS/temiz.
- [x] **Adım 5: Commit** — `feat(rc_ui): dosyalar sekmesi — gezinme, klasör, ad değiştirme, silme`

### Task 9: `rc_ui` — aktarım listesi

**Files:** Create `packages/rc_ui/lib/src/state/transfers.dart`, `lib/src/screens/panel/transfers_sheet.dart`, `test/transfers_test.dart`; Modify `files_tab.dart`, `rc_tr.arb`, `pubspec.yaml` (`file_picker`, `path_provider`)

**Interfaces — Produces:** `abstract class DownloadSink { Future<File> partialFile(String deviceId, String remotePath, int size, DateTime modified); Future<String> finish(File partial, String fileName); }` (uygulamalar sağlar); `abstract class UploadSource { Future<List<PickedFile>> pick(); }`; `transfersProvider` (`Notifier`): kuyruk (en fazla 2 eşzamanlı), durumlar `bekliyor | sürüyor | duraklatıldı | tamamlandı | hata`; bağlantı kopunca `duraklatıldı`; "Devam et", "İptal", "Yeniden dene"; çakışmada "Üzerine yaz / Atla".

- [x] **Adım 1: Başarısız testler:** `download progresses and completes via sink`, `connection loss pauses and resume continues from offset`, `upload conflict asks overwrite`, `queue runs two at a time`, `cancel keeps partial and retry resumes`, `changed remote file restarts with notice`.
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** `flutter test`, `flutter analyze` → PASS/temiz.
- [x] **Adım 5: Commit** — `feat(rc_ui): dosya aktarım listesi (kuyruk, duraklatma, devam)`

### Task 10: Uygulamalar — indirme hedefi ve dosya seçimi

**Files:** Create `mobile-app/lib/download_sink_android.dart`, `mobile-app/android/app/src/main/kotlin/.../DownloadsChannel.kt`, `desktop-app/lib/download_sink_windows.dart`; Modify `mobile-app/lib/main.dart`, `desktop-app/lib/main.dart`, uygulama testleri

**Interfaces — Produces:** Android: yarım dosyalar uygulamanın önbelleğinde (`path_provider`), bitince Kotlin kanalıyla `MediaStore.Downloads` → `Download/RemoteControl/<ad>` (akışla kopyalanır, aynı ad varsa `ad (1).uzantı`); Windows: yarım dosya `%LOCALAPPDATA%\RemoteControl\partial`, bitince kullanıcının İndirilenler klasörüne taşınır. Yükleme kaynağı `file_picker` (Android'de seçilen dosya önbelleğe kopyalanır — bilinen sınırlama).

- [x] **Adım 1: Başarısız testler:** Dart tarafında sahte kanal ile `finish` çağrısı ve ad çakışması; uygulama testleri: Dosyalar sekmesi iki uygulamada açılır.
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** `mobile-app`, `desktop-app` `flutter test` + `flutter analyze` → PASS/temiz; `flutter build apk --debug` ve `flutter build windows --debug` → PASS.
- [x] **Adım 5: Commit** — `feat(mobile-app): indirilenler hedefi ve dosya seçimi` (+ `desktop-app` aynı commit'te değilse ayrı `feat(desktop-app): …`)

### Task 11: `rc_ui` — kabuk süreçleri için ek uyarı (Faz 2 demo önerisi)

**Files:** Modify `packages/rc_ui/lib/src/screens/panel/processes_tab.dart`, `rc_tr.arb`, `test/panel_processes_test.dart`

- [x] **Adım 1: Başarısız test:** `killing explorer warns desktop will close` (`explorer.exe`, `dwm.exe`, büyük/küçük harf duyarsız → onay penceresinde ek uyarı "Masaüstü ve görev çubuğu kapanır"; diğer işlemlerde yok).
- [x] **Adım 2:** FAIL. **Adım 3:** Uygula. **Adım 4:** PASS.
- [x] **Adım 5: Commit** — `feat(rc_ui): kabuk süreçleri sonlandırılırken ek uyarı`

### Task 12: Uçtan uca demo ve faz kapanışı

- [x] **Adım 1:** Tüm doğrulamalar: `scripts\build.ps1`; `rc_core` `dart test` + interop; `rc_ui`/`mobile-app`/`desktop-app` `flutter test` + `flutter analyze`; `flutter build apk --debug`, `flutter build windows --debug`.
- [x] **Adım 2: Elle demo (kullanıcı — yönetici PowerShell ile `Restart-Service RemoteControlAgent`, telefon aynı Wi-Fi'de, ağ profili Özel):**
  1. Telefonda panel → **Dosyalar**: sürücüler ve Masaüstü/Belgeler/İndirilenler görünüyor; klasöre gir, geri çık; boyuta/tarihe göre sırala; gizli dosyalar düğmesi.
  2. `C:\ProgramData\RemoteControl` açılamıyor ("İzin yok").
  3. Yeni klasör oluştur, yeniden adlandır; içine telefondan bir fotoğraf yükle.
  4. Bir dosyayı sil → PC'de **kendi** Geri Dönüşüm Kutunda görünüyor. Oturumu kapat → silme "Kalıcı olarak silinsin mi?" soruyor.
  5. ≥ 2 GB dosya indir; yarıda Wi-Fi'yi kapat → "Duraklatıldı"; aç → "Devam et" kaldığı yerden sürüyor; telefonda `Download/RemoteControl` içinde tam boyutta.
  6. Aynı şekilde büyük bir dosya yükle, kes, devam ettir; PC'de boyut ve açılabilirlik.
  7. İşlemler: `explorer.exe` için ek uyarı görünüyor (sonlandırmadan vazgeç).
- [x] **Adım 3:** Etiket denetimi: `git log main..phase-3-pc-files --format=%B | grep -ciE "claude|generated with|co-authored"` → `0`.
- [x] **Adım 4:** Kabul ölçütleri, ilerleme notları; `docs/README.md` Faz 3 = 👀.
- [x] **Adım 5:** Bağımsız tam branch gözden geçirmesi → Kritik/Önemli testle düzeltilir; küçükler **bu dosyaya** yazılır (önceki fazlarda olduğu gibi yalnız sohbette kalmaz).
- [x] **Adım 6: Commit** — `docs(phase-3): faz kapanışı, gözden geçirmeye hazır`. Merge/push yalnız kullanıcı onayıyla.

## İlerleme Notları

- **Task 1–11 tamamlandı** (2026-12-16). Doğrulama: `scripts\build.ps1` ✅; `rc_core` 133 test + 4 birlikte çalışma testi (gerçek `rc-testagent --fs-root`: 8 MiB indirme/yükleme 3 MiB'de kesilip sürdürülür, SHA-256 aynı) ✅; `rc_ui` 76, `mobile-app` 8, `desktop-app` 13 widget/birim testi ✅; `flutter analyze` temiz; `flutter build apk --debug` ve `flutter build windows --debug` ✅. Commit mesajlarında imza: 0.
- **Plandan sapmalar (kararlar):** HEAD `/files/upload` `overwrite` ile çakışmayı gövde gönderilmeden bildirir (protokol §9; Dart istemcisi büyük gövde yazarken Go'nun erken 409'unu göremiyordu). `TransferClient` `idleTimeout` (30 sn) ve hatada da korunan `Transfer.etag`. "Gizli dosyaları göster" tercihi ayrı `FilePrefsStore`'da. İptal = "Duraklatıldı". `path_provider` yalnız uygulamalarda; `rc_ui` `file_picker` 13 kullanır. Uygulama testleri Dosyalar sekmesini açmak yerine indirme hedefinin bağlandığını doğrular (sekme `rc_ui` testlerinde).
- **Elle demo (2026-12-16):** kullanıcı telefondan tüm adımları denedi; hepsi başarılı (gezinme/sıralama/gizli, yasak veri klasörü, klasör/ad değiştirme/yükleme, Geri Dönüşüm Kutusu ve oturumsuz kalıcı silme onayı, ≥ 2 GB indirme/yüklemenin kesilip sürmesi, `explorer.exe` uyarısı).

## Gözden Geçirme

Son inceleme: tam branch, yazarın kendi gözden geçirmesi (bağımsız inceleyici ajan bu oturumda başlatılmadı). Review Focus maddeleri tek tek denetlendi.

**Düzeltilenler (testle, kırmızı → yeşil):**
- `fs.list` yanıtı uzun adlı çok girdili klasörde (ör. `WinSxS`) 1 MiB mesaj sınırını aşabiliyordu → `fitListing` ile bayt bütçesine göre de kesilir (`TestFitListingRespectsMessageLimit`).
- Review Focus 6: uygulama kapanınca ETag kayboluyor, aynı dosya baştan iniyordu → ETag yarım dosyanın yanında `.etag` dosyasında (`download resumes after app restart via etag next to partial`).

**Ertelenen küçük bulgular:**
1. ~~Süren indirme listeden kaldırılınca yarım dosya henüz açık olabilir; silme sessizce başarısız olur ve önbellekte sahipsiz `.rcdl` kalır.~~ Faz 4 / Task 13'te düzeltildi (silme tutamaç bitince).
2. ~~Yüklemede yazma/boşta kalma süresi yok (indirmede 30 sn); sessiz ağ kopuşunda yükleme TCP zaman aşımına kadar asılı kalır.~~ Faz 4 / Task 13'te düzeltildi (`upload idles out after idleTimeout`).
3. Eşleşmesi iptal edilen cihazın o an süren GET/PUT'u kesilmez; bir sonraki istekte 401 alır (Review Focus 4'ün izin verdiği davranış).
4. Kotlin `DownloadsChannel` için birim testi yok (ad kuralı Dart'takinin aynısı); yalnız derleme ve elle demoyla doğrulanır.
5. HEAD ile PUT arasındaki yarışta (hedef meşgul / eski ofset) PUT'un 409'u bağlantı kopması olarak görünür → "Duraklatıldı"; "Devam et" yeniden HEAD yapıp düzelir.
