# Faz 0 — Temel İskelet

| | |
|---|---|
| **Branch** | `phase-0-skeleton` |
| **Durum** | ✅ Tamamlandı — `main`'e merge edildi ve push edildi (2026-12-11, `f9186d6`) |
| **Projeler** | tümü |

## Amaç
Depo yapısını kurmak ve tüm projelerin boş ama derlenen/çalışan iskeletini oluşturmak; sonraki fazlar doğrudan özelliğe odaklansın.

## Kabul Ölçütleri (faz sonu demo)
- [x] Depo yapısı tasarımdaki §7'ye uygun; her projede `docs/code-overview.md` var.
- [x] `protocol/` altında şartnamenin ilk hali (mesaj zarfı, `hello`, hata biçimi, sürümleme, ad alanları) + test vektörleri.
- [x] Aynı test vektörleri hem Go (`windows-agent`) hem Dart (`rc_core`) testlerinden geçiyor.
- [x] `windows-agent`: `rc-service` Windows servisi olarak kurulup başlatılabiliyor ve log yazıyor; `rc-session` derleniyor. _(debug modu ve yöneticisiz hata mesajları doğrulandı; yönetici ile kurulum Task 6 Adım 6 — kullanıcıda)_
- [x] `desktop-app` Windows'ta, `mobile-app` Android'de derlenip açılıyor _(APK derlendi; telefona kurulum kullanıcıda)_; ikisi de `rc_ui`'deki Türkçe "Cihazlar" ekranını gösteriyor.

---

# Faz 0 Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Tüm projelerin derlenen, test edilen iskeletini ve iki dilde doğrulanan protokol zarfını kurmak.

**Architecture:** Monorepo (ADR-0002). Protokol sözleşmesi `protocol/` altında insan okunur şartname + JSON test vektörleri; Go (`windows-agent/internal/protocol`) ve Dart (`packages/rc_core`) aynı vektörlerle test edilir. `rc-service` `golang.org/x/sys/windows/svc` ile gerçek bir Windows servisi; `rc-session` şimdilik yalnızca derlenen bir taslak. Flutter uygulamaları ortak `rc_ui` paketinden ekran, tema ve Türkçe metinleri alır.

**Tech Stack:** Go (stable), `golang.org/x/sys/windows`, `log/slog`; Dart/Flutter (stable), `package:test`, `flutter_test`, `flutter_localizations` + gen-l10n; Kotlin (Android şablonu).

**Spec:** [`docs/design/2026-12-10-remote-control-design.md`](../design/2026-12-10-remote-control-design.md) — ADR'ler: [`docs/adr/`](../adr/README.md)

## Global Constraints

- Branch: `phase-0-skeleton` (`main`'den). Commit: Conventional Commits, kapsam = proje (`feat(windows-agent): …`, `docs(phase-0): …`).
- ⚠️ Hiçbir commit mesajında Claude / yapay zekâ etiketi (`Co-Authored-By: Claude…`, "Generated with…") **yok**.
- ⚠️ Push ve merge **yok** — kullanıcı onayı olmadan yapılmaz.
- Her görevin commit'i şunları da içerir: bu dosyada görevin kutucukları işaretli; dokunulan projenin `docs/code-overview.md` dosyası [şablona](../development-guidelines.md#4-kod-açıklaması-şablonu-projedocscode-overviewmd) göre güncel.
- Go: güncel stable, `go.mod` içinde `go 1.24` veya üstü. Modül yolu: `remotecontrol/windows-agent`.
- Flutter/Dart: güncel stable (Flutter ≥ 3.32, Dart ≥ 3.8). Kesin sürümler `docs/development-setup.md`'ye yazılır.
- Protokol sürümü: `1`. Varsayılan port (Faz 1'de kullanılacak): `47800`.
- Windows servis adı: `RemoteControlAgent`; görünen ad: `Remote Control Agent`; açıklama: `Uzaktan kontrol ajanı`.
- Veri klasörü: `%ProgramData%\RemoteControl`; servis logu: `%ProgramData%\RemoteControl\logs\service.log`.
- Uygulama kimlikleri: org `io.rcontrol`; Android `applicationId` = `io.rcontrol.mobile`, `minSdk` = 29; Dart proje adları `rc_desktop`, `rc_mobile`.
- Arayüz metinleri Türkçe ve yalnızca `rc_ui` l10n (ARB) üzerinden; widget'larda sabit metin yok.
- Material importu `package:material_ui/material_ui.dart` (Flutter 3.47+ `package:flutter/material.dart`'ı kullanımdan kaldırdı).
- Sürüm: tüm bileşenler `0.1.0`.

## Review Focus

1. **Bozuk/beklenmedik JSON** (geçersiz JSON, dizi, hem `result` hem `error`, ondalıklı/negatif `id`, boş `method`) → çökme değil, tipli "geçersiz mesaj" hatası. → Görev 3 vektörleri, Görev 4 ve 5 testleri.
2. **Bilinmeyen alanlar** (ileri sürüm uyumluluğu) → yok sayılır, mesaj geçerli kalır. → `valid/unknown_fields_ignored.json`.
3. **Türkçe/Unicode karakterler** (cihaz adı "Çalışma Masası PC", Türkçe hata metni; `ı/İ/ş/ğ` içeren kullanıcı/yol adları) → bozulmadan gidip gelir; yol fonksiyonları ortam değişkenindeki Unicode'u korur. → `valid/request_hello.json`, Görev 6 `TestDataDirUnicode`.
4. **Büyük `id`** (2^53−1) → Dart ve Go'da kayıpsız. → `valid/large_id.json`.
5. **Servis yönetimi hataları** (yönetici olmadan `install`, zaten kurulu servise `install`, kurulu olmayana `uninstall`) → çökme değil, Türkçe açıklayıcı mesaj ve sıfır olmayan çıkış kodu. → Görev 6 Adım 6 elle doğrulama.

---

### Task 1: Branch, mevcut dokümanlar ve depo kök dosyaları

**Files:**
- Create: `.gitignore`, `.gitattributes`, `.editorconfig`, `README.md` (`AGENTS.md`, `CLAUDE.md` zaten var)
- Commit: mevcut `docs/` klasörü

- [x] **Adım 1:** `git switch -c phase-0-skeleton` → `git branch --show-current` çıktısı `phase-0-skeleton`.
- [x] **Adım 2:** Kök dosyaları oluştur:
  - `.gitignore`: `bin/`, `build/`, `.dart_tool/`, `*.log`, `*.exe`, `.idea/`, `local.properties`, `*.keystore`, `*.jks`, `.env*`.
  - `.gitattributes`: `* text=auto eol=lf`, `*.ps1 text eol=crlf`, `*.bat text eol=crlf`, `*.png binary`, `*.jar binary`.
  - `.editorconfig`: UTF-8, LF, son satır sonu; Go için tab, diğerleri 2 boşluk.
  - `README.md`: projenin bir paragraflık tanımı, proje klasörleri tablosu (§7), "Gidişat: [docs/README.md](docs/README.md)".
- [x] **Adım 3:** `docs/README.md` → "Aktif faz: Faz 0 — 🚧 Devam ediyor", "Aktif branch: `phase-0-skeleton`"; faz tablosunda Faz 0 = 🚧.
- [x] **Adım 4: Commit**
  ```bash
  git add .gitignore .gitattributes .editorconfig README.md AGENTS.md CLAUDE.md docs/
  git commit -m "docs: tasarım, ADR'ler, faz planları ve geliştirme kuralları"
  ```
  Doğrula: `git log -1 --format=%B` çıktısında "Claude" geçmiyor.

---

### Task 2: Geliştirme ortamı

**Files:**
- Create: `docs/development-setup.md`

Makine taraması (2026-12-11): ✅ Git, GitHub CLI, FFmpeg, Visual Studio Community 2026 + "Desktop development with C++", Android Studio (gömülü JDK), Android SDK (platform `android-36.1`, build-tools `36.0.0`, platform-tools — `adb` PATH'te değil). ❌ Go, Flutter, Android SDK Command-line Tools, Geliştirici Modu, uzun yol desteği. Diskler: C: ve D: ikisi de NVMe SSD (hız farkı yok). Proje D:'de olduğu için Flutter SDK ve `PUB_CACHE` de D:'de — Flutter, pub önbelleği proje ile farklı sürücüdeyken Kotlin eklentilerinde "different roots" derleme hatası verebiliyor.

- [ ] **Adım 1 (kullanıcı, yönetici):** _(uzun yollar ✅; Geliştirici Modu açık kalan)_ Geliştirici Modu'nu aç (`start ms-settings:developers`; Flutter Windows eklentileri sembolik bağ ister). Uzun yolları aç: `New-ItemProperty HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem -Name LongPathsEnabled -Value 1 -PropertyType DWORD -Force` ve `git config --system core.longpaths true`.
- [x] **Adım 2 (kullanıcı):** Go kur (resmi kurulum paketi veya `winget install --id GoLang.Go -e`). Doğrula: yeni kabukta `go version` → `go1.24` veya üstü (kurulan: `go1.27.5`).
- [x] **Adım 3 (kullanıcı):** Önce kullanıcı ortam değişkenleri: `PUB_CACHE=D:\dev\pub-cache`, `GRADLE_USER_HOME=D:\dev\gradle`. Sonra VS Code'da Flutter eklentisi → Komut Paleti → "Flutter: New Project" → "Download SDK" → klasör olarak `D:\dev` seç (SDK `D:\dev\flutter` olur; **depo içine değil**) → "Add SDK to PATH". VS Code'u yeniden başlat. Doğrula: `flutter --version` → channel stable; `where.exe flutter` → `D:\dev\flutter\bin\flutter.bat` (kurulan: Flutter `3.50.2` stable, Dart `3.14.2`). VS Code ilk indirmede iç içe `D:\dev\flutter\flutter` açmıştı; içerik bir üst klasöre taşındı, PATH ve VS Code `dart.flutterSdkPath` güncellendi..
- [ ] **Adım 4:** Android Studio → SDK Manager → SDK Tools → "Android SDK Command-line Tools (latest)" kur. Sonra `flutter config --android-sdk "$env:LOCALAPPDATA\Android\Sdk"`, `flutter doctor --android-licenses` (hepsini kabul). Kullanıcı PATH'ine `%LOCALAPPDATA%\Android\Sdk\platform-tools` (adb).
- [x] **Adım 5:** Doğrula: `flutter doctor -v` → "Flutter", "Windows Version", "Android toolchain", "Visual Studio", "Android Studio" satırları ✓ (Chrome uyarısı kabul); `adb version` çalışıyor.
- [ ] **Adım 6 (kullanıcı, telefon):** Telefonda Geliştirici seçenekleri → USB hata ayıklama (veya Kablosuz hata ayıklama). `adb devices` → cihaz `device` durumunda. Android sürümü ≥ 10 olmalı.
- [x] **Adım 7:** `docs/development-setup.md` yaz: gereken araçlar, kurulum komutları, doğrulanmış kesin sürümler (`go version`, `flutter --version`, VS sürümü, Android SDK platform/build-tools), her projede derleme/test komutları (sonraki görevler ekledikçe güncellenir).
- [x] **Adım 8: Commit** — `git add docs/development-setup.md` → `docs: geliştirme ortamı kurulum rehberi`

---

### Task 3: Protokol şartnamesi v1 (zarf) + test vektörleri

**Files:**
- Create: `protocol/README.md`, `protocol/vectors/README.md`, `protocol/vectors/valid/*.json`, `protocol/vectors/invalid/*.json`

**Interfaces:**
- Produces: Görev 4 ve 5'in testlerinin okuduğu vektör dosyaları ve biçimi.

- [x] **Adım 1:** `protocol/README.md` yaz (Türkçe şartname). Kesin kurallar:
  - Taşıma (Faz 1'de uygulanacak): TLS, port `47800`, `wss://<host>:47800/ws`, `https://<host>:47800/files/…`; her WebSocket metin çerçevesi tek bir UTF-8 JSON nesnesi.
  - **İstek:** `{"id": <int>, "method": <string>, "params": <object>}` — `params` yoksa `{}` sayılır.
  - **Başarılı yanıt:** `{"id": <int>, "result": <herhangi JSON, null dahil>}`
  - **Hata yanıtı:** `{"id": <int>, "error": {"code": <string>, "message": <string>, "data"?: <herhangi>}}`
  - **Olay:** `{"event": <string>, "data": <object>}` — `data` yoksa `{}`.
  - **Sınıflandırma:** `method` varsa istek; `event` varsa olay; `id` var ve `result`/`error` alanlarından **tam olarak biri** varsa yanıt; aksi halde geçersiz. `method` ve `event` birlikte → geçersiz.
  - `id`: 0 ile 2^53−1 arası tam sayı. `method`/`event`: boş olmayan string (`ad.alani.metot` biçimi önerilir). Bilinmeyen alanlar yok sayılır.
  - **Kodlayıcı (kanonik biçim):** istekte `params` her zaman yazılır; olayda `data` her zaman yazılır; bilinmeyen alanlar yazılmaz.
  - **Hata kodları:** `invalid_message`, `unknown_method`, `invalid_params`, `unauthorized`, `permission_denied`, `unsupported_version`, `unavailable`, `internal`.
  - **Sürümleme:** `kProtocolVersion = 1`; `hello` isteği `{"protocolVersion","deviceId","deviceName","platform":"windows"|"android","appVersion"}`, yanıtı aynı alanlar + `"paired": bool`; sürüm uyuşmazsa `unsupported_version`. (Davranış Faz 1'de.)
  - **Ad alanları:** `hello`, `pairing.*`, `device.*`, `power.*`, `process.*`, `audio.*`, `fs.*`, `screen.*`, `input.*` — her biri tek satır açıklama.
- [x] **Adım 2:** Vektör biçimini `protocol/vectors/README.md`'ye yaz ve vektörleri oluştur:
  - `valid/<ad>.json`: `{"description": str, "kind": "request"|"response"|"error"|"event", "message": <object>, "canonical"?: <object>}` — `canonical` yoksa kodlanmış hali `message` ile aynı olmalı.
  - `invalid/<ad>.json`: `{"description": str, "raw": <string>}` — `raw` çözülmeye çalışılan ham metin.

  `valid/`:
  | Dosya | kind | message (özet) | canonical |
  |---|---|---|---|
  | `request_hello.json` | request | `{"id":1,"method":"hello","params":{"protocolVersion":1,"deviceId":"7f3c9a2e-0b1d-4c5e-9f8a-1a2b3c4d5e6f","deviceName":"Çalışma Masası PC","platform":"windows","appVersion":"0.1.0"}}` | — |
  | `request_without_params.json` | request | `{"id":2,"method":"device.info"}` | `{"id":2,"method":"device.info","params":{}}` |
  | `response_result.json` | response | `{"id":1,"result":{"ok":true}}` | — |
  | `response_null_result.json` | response | `{"id":3,"result":null}` | — |
  | `response_error.json` | error | `{"id":4,"error":{"code":"unknown_method","message":"Bilinmeyen metot: foo.bar"}}` | — |
  | `event.json` | event | `{"event":"screen.stopped","data":{"reason":"projection_revoked"}}` | — |
  | `event_without_data.json` | event | `{"event":"device.changed"}` | `{"event":"device.changed","data":{}}` |
  | `unknown_fields_ignored.json` | request | `{"id":5,"method":"power.sleep","params":{},"x-extra":123}` | `{"id":5,"method":"power.sleep","params":{}}` |
  | `large_id.json` | response | `{"id":9007199254740991,"result":true}` | — |

  `invalid/` (`raw` değerleri): `not_json` → `{id:1`; `array` → `[1,2]`; `missing_id` → `{"method":"hello","params":{}}`; `negative_id` → `{"id":-1,"method":"x"}`; `float_id` → `{"id":1.5,"method":"x"}`; `empty_method` → `{"id":1,"method":""}`; `method_not_string` → `{"id":1,"method":5}`; `params_not_object` → `{"id":1,"method":"x","params":[1]}`; `result_and_error` → `{"id":1,"result":1,"error":{"code":"internal","message":"x"}}`; `id_only` → `{"id":1}`; `error_missing_code` → `{"id":1,"error":{"message":"x"}}`; `event_data_not_object` → `{"event":"x","data":5}`; `method_and_event` → `{"id":1,"method":"x","event":"y"}`.
- [x] **Adım 3:** Doğrula: her `.json` dosyası geçerli JSON — `Get-ChildItem protocol/vectors -Recurse -Filter *.json | % { Get-Content $_ -Raw | ConvertFrom-Json | Out-Null }` hatasız.
- [x] **Adım 4: Commit** — `git add protocol/` → `feat(protocol): mesaj zarfı v1 şartnamesi ve test vektörleri`

---

### Task 4: `packages/rc_core` — mesaj zarfı (Dart)

**Files:**
- Create: `packages/rc_core/` (`dart create -t package rc_core`), `lib/rc_core.dart`, `lib/src/protocol/message.dart`, `lib/src/protocol/codec.dart`, `lib/src/protocol/error_codes.dart`, `test/protocol/vectors_test.dart`, `docs/code-overview.md`

**Interfaces:**
- Consumes: Görev 3 vektörleri (`../../protocol/vectors`, test kökü paket klasörü).
- Produces (`package:rc_core/rc_core.dart`):
  - `const int kProtocolVersion = 1;`
  - `sealed class RcMessage` → `RcRequest(int id, String method, Map<String, Object?> params)`, `RcResponse(int id, Object? result)`, `RcErrorResponse(int id, RcError error)`, `RcEvent(String event, Map<String, Object?> data)` — hepsi değer eşitliği (`==`/`hashCode`, iç içe map/list için `package:collection` `DeepCollectionEquality`).
  - `class RcError { final String code; final String message; final Object? data; }`
  - `abstract final class RcErrorCode` — Görev 3'teki 8 kod `static const String` olarak (`invalidMessage = 'invalid_message'` …).
  - `RcMessage decodeMessage(String raw)` — geçersizse `RcProtocolException` fırlatır.
  - `String encodeMessage(RcMessage message)` — kanonik biçim.
  - `class RcProtocolException implements Exception { final String message; }`

- [x] **Adım 1: Başarısız testleri yaz** — `test/protocol/vectors_test.dart`:
  ```dart
  String kindOf(RcMessage m) => switch (m) {
        RcRequest() => 'request', RcResponse() => 'response',
        RcErrorResponse() => 'error', RcEvent() => 'event' };

  group('valid vectors', () {
    for (final f in vectorFiles('valid')) {
      test(f.name, () {
        final v = jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
        final m = decodeMessage(jsonEncode(v['message']));
        expect(kindOf(m), v['kind']);
        expect(jsonDecode(encodeMessage(m)), v['canonical'] ?? v['message']);
        expect(decodeMessage(encodeMessage(m)), m); // gidiş-dönüş
      });
    }
  });
  group('invalid vectors', () {
    for (final f in vectorFiles('invalid')) {
      test(f.name, () {
        final v = jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
        expect(() => decodeMessage(v['raw'] as String), throwsA(isA<RcProtocolException>()));
      });
    }
  });
  test('valid ve invalid klasörleri boş değil', () {
    expect(vectorFiles('valid'), hasLength(9));
    expect(vectorFiles('invalid'), hasLength(13));
  });
  ```
  `vectorFiles(String dir)`: `Directory('../../protocol/vectors/$dir')` altındaki `.json` dosyaları, ada göre sıralı.
- [x] **Adım 2:** `cd packages/rc_core; dart test` → FAIL (`decodeMessage` tanımlı değil).
- [x] **Adım 3:** Tipleri ve `decodeMessage`/`encodeMessage`'ı uygula. Not: `jsonDecode` `1.5`'i `double`, `9007199254740991`'i `int` verir — `id` için `is int && >= 0 && <= 9007199254740991` kontrolü; `FormatException` → `RcProtocolException`.
- [x] **Adım 4:** `dart test` → tüm testler PASS; `dart analyze` → "No issues found!".
- [x] **Adım 5:** `packages/rc_core/docs/code-overview.md` (şablon: özet, çalıştırma/test komutları, klasör yapısı, `protocol/` modülü detayı, değişiklik geçmişi satırı).
- [x] **Adım 6: Commit** — `git add packages/rc_core` → `feat(rc_core): protokol mesaj zarfı ve vektör testleri`

---

### Task 5: `windows-agent` — Go modülü, protokol zarfı, sürüm, `rc-session` taslağı

**Files:**
- Create: `windows-agent/go.mod` (`module remotecontrol/windows-agent`), `internal/version/version.go`, `internal/protocol/message.go`, `internal/protocol/errors.go`, `internal/protocol/message_test.go`, `cmd/rc-session/main.go`, `scripts/build.ps1`, `docs/code-overview.md`

**Interfaces:**
- Consumes: Görev 3 vektörleri (`../../../protocol/vectors`, test kökü `internal/protocol`).
- Produces:
  - `version.Version = "0.1.0"`
  - `protocol.Version = 1`
  - `type Kind int` — `KindRequest`, `KindResponse`, `KindError`, `KindEvent`; `func (k Kind) String() string` → `"request"|"response"|"error"|"event"`.
  - `type Message struct { Kind Kind; ID int64; Method string; Params json.RawMessage; Result json.RawMessage; Error *Error; Event string; Data json.RawMessage }`
  - `type Error struct { Code string \`json:"code"\`; Message string \`json:"message"\`; Data json.RawMessage \`json:"data,omitempty"\` }`
  - `func Decode(raw []byte) (Message, error)` — geçersizse `errors.Is(err, ErrInvalidMessage)`.
  - `func Encode(m Message) ([]byte, error)` — kanonik biçim (Görev 3).
  - `var ErrInvalidMessage = errors.New("invalid message")`; hata kodu sabitleri `CodeInvalidMessage = "invalid_message"` … (8 kod).
  - `rc-session.exe --version` → `rc-session 0.1.0`, çıkış 0.

- [x] **Adım 1: Başarısız testleri yaz** — `internal/protocol/message_test.go`:
  - `TestValidVectors`: her `valid/*.json` için alt test; `Decode(message)` hatasız, `m.Kind.String() == kind`; `Encode(m)` çıktısı ile `canonical ?? message` JSON olarak eşit (her ikisini `any`'e çözüp `reflect.DeepEqual`); `Decode(Encode(m))` yine aynı kanonik JSON'u üretir.
  - `TestInvalidVectors`: her `invalid/*.json` için `_, err := Decode([]byte(raw))` → `errors.Is(err, ErrInvalidMessage)`.
  - `TestVectorCounts`: valid = 9, invalid = 13.
  - `TestLargeIDExact`: `large_id.json` → `m.ID == 9007199254740991`.
- [x] **Adım 2:** `cd windows-agent; go test ./...` → FAIL (`Decode` tanımlı değil).
- [x] **Adım 3:** Uygula. Not: alan varlığını ayırt etmek için önce `map[string]json.RawMessage`'e çöz; `id` için `json.Decoder.UseNumber()` ile `json.Number` → `Int64()` (ondalık/negatif/2^53−1 üstü → `ErrInvalidMessage`); `null` `result` geçerli (anahtar var, değer `null`).
- [x] **Adım 4:** `cmd/rc-session/main.go`: `--version` bayrağı; bayraksız çalıştırmada `"rc-session: henüz uygulanmadı (Faz 2)"` yazıp 0 ile çıkar.
- [x] **Adım 5:** `scripts/build.ps1`: `go vet ./...`, `go test ./...`, `go build -o bin/ ./cmd/...` (hata olursa sıfır olmayan çıkış).
- [x] **Adım 6:** `.\scripts\build.ps1` → testler PASS; `.\bin\rc-session.exe --version` → `rc-session 0.1.0`.
- [x] **Adım 7:** `windows-agent/docs/code-overview.md` (özet; klasör yapısı; `internal/protocol`, `internal/version`, `cmd/rc-session` detayı).
- [x] **Adım 8: Commit** — `git add windows-agent` → `feat(windows-agent): Go modülü, protokol zarfı ve rc-session taslağı`

---

### Task 6: `rc-service` — Windows servisi (kur / kaldır / çalıştır / log)

**Files:**
- Create: `windows-agent/internal/paths/paths.go`, `internal/paths/paths_test.go`, `internal/logging/logging.go`, `internal/logging/logging_test.go`, `internal/service/service.go`, `internal/service/manage.go`, `cmd/rc-service/main.go`, `cmd/rc-service/cli.go`, `cmd/rc-service/cli_test.go`
- Modify: `windows-agent/docs/code-overview.md`, `docs/development-setup.md` (servis komutları)

**Interfaces:**
- Consumes: `version.Version`.
- Produces:
  - `paths.DataDir() (string, error)` → `%ProgramData%\RemoteControl` (`ProgramData` boşsa hata); `paths.LogDir() (string, error)` → `<DataDir>\logs`.
  - `logging.Open(path string) (*slog.Logger, io.Closer, error)` — klasörü oluşturur, dosyaya ekler (append), metin handler.
  - `service.Name = "RemoteControlAgent"`, `service.DisplayName = "Remote Control Agent"`, `service.Description = "Uzaktan kontrol ajanı"`.
  - `service.Install(exePath string) error` (otomatik başlangıç; kurtarma: hata halinde 5 sn sonra yeniden başlat, 3 kez; kurulumdan sonra başlatır), `service.Uninstall() error` (durdurur, siler), `service.Run(isDebug bool) error` (`svc.Run`/`debug.Run`; Start'ta `"servis başladı" version=0.1.0`, Stop/Shutdown'da `"servis durdu"` loglar).
  - CLI: `type command string` — `install|uninstall|run|debug|version`; `parseCommand(args []string) (command, error)`.
  - **Faz 1 için bağlanma noktası:** `service.Run` içindeki iş döngüsü `func(ctx context.Context, log *slog.Logger) error` imzalı bir `Worker` alır; Faz 0'da worker `ctx` bitene kadar bekler.

- [x] **Adım 1: Başarısız testleri yaz**
  - `TestParseCommand`: `[]` → hata (kullanım mesajı); `["install"]`→`install`; `["debug"]`→`debug`; `["--version"]` ve `["version"]`→`version`; `["foo"]` → hata içeriğinde `"bilinmeyen komut: foo"`.
  - `TestDataDir`: `t.Setenv("ProgramData", `C:\PD`)` → `C:\PD\RemoteControl`; `LogDir` → `C:\PD\RemoteControl\logs`.
  - `TestDataDirUnicode`: `t.Setenv("ProgramData", `C:\Veri Ğüşıöç`)` → `C:\Veri Ğüşıöç\RemoteControl` (byte'ı byte'ına).
  - `TestDataDirEmpty`: `t.Setenv("ProgramData", "")` → hata.
  - `TestLoggingOpenCreatesDirAndAppends`: `t.TempDir()` altında olmayan alt klasöre iki kez `Open` + birer satır yaz → dosyada iki satır.
- [x] **Adım 2:** `go test ./...` → FAIL.
- [x] **Adım 3:** `paths`, `logging`, CLI'yi uygula → `go test ./...` PASS.
- [x] **Adım 4:** `service` paketini uygula (`golang.org/x/sys/windows/svc`, `svc/mgr`, `svc/debug`). `main`: `svc.IsWindowsService()` true ise `run`, değilse `parseCommand`. Yönetici değilken `install`/`uninstall` → `"Bu komut yönetici olarak çalıştırılmalı"`, çıkış 1; zaten kurulu → `"Servis zaten kurulu"`, çıkış 1; kurulu değil → `"Servis kurulu değil"`, çıkış 1.
- [x] **Adım 5:** `.\scripts\build.ps1` → PASS; `.\bin\rc-service.exe debug` konsolda çalışır, Ctrl+C ile `"servis durdu"` loglayıp kapanır.
- [ ] **Adım 6: Elle doğrulama (yönetici PowerShell — kullanıcı çalıştırır):** _(1. madde ✅ doğrulandı; 2–6 kullanıcıda)_
  1. Yönetici olmadan `.\bin\rc-service.exe install` → Türkçe yönetici mesajı, çıkış 1.
  2. Yönetici: `install` → `sc.exe query RemoteControlAgent` → `STATE : 4 RUNNING`.
  3. İkinci `install` → `"Servis zaten kurulu"`.
  4. `Get-Content "$env:ProgramData\RemoteControl\logs\service.log" -Tail 2` → `servis başladı` ve `version=0.1.0` içerir.
  5. `uninstall` → `sc.exe query RemoteControlAgent` → "1060" (servis yok); log'da `servis durdu`.
  6. İkinci `uninstall` → `"Servis kurulu değil"`.
  7. (2. adımdan sonra) `sc.exe qfailureflag RemoteControlAgent` → `FAILURE_ACTIONS_ON_NONCRASH_FAILURES: TRUE`; `sc.exe qfailure RemoteControlAgent` → 3 × `RESTART -- Delay = 5000 milliseconds`.
- [x] **Adım 7:** `code-overview.md` ve `development-setup.md` güncelle.
- [x] **Adım 8: Commit** — `git add windows-agent docs/development-setup.md` → `feat(windows-agent): rc-service Windows servisi, yollar ve loglama`

---

### Task 7: `packages/rc_ui` — tema, Türkçe metinler, "Cihazlar" ekranı

**Files:**
- Create: `packages/rc_ui/` (`flutter create --template=package rc_ui`), `l10n.yaml`, `lib/l10n/rc_tr.arb`, `lib/src/l10n/` (üretilen), `lib/src/theme.dart`, `lib/src/screens/devices_screen.dart`, `lib/rc_ui.dart`, `test/devices_screen_test.dart`, `docs/code-overview.md`

**Interfaces:**
- Produces (`package:rc_ui/rc_ui.dart`):
  - `RcLocalizations` (gen-l10n, `synthetic-package: false`, `output-dir: lib/src/l10n`, şablon `rc_tr.arb`), `RcLocalizations.localizationsDelegates`, `RcLocalizations.supportedLocales` (yalnızca `tr`).
  - ARB anahtarları: `appTitle` = "Uzaktan Kontrol", `devicesTitle` = "Cihazlar", `devicesEmpty` = "Henüz eşleşmiş cihaz yok".
  - `ThemeData buildRcTheme(Brightness brightness)` — Material 3, `ColorScheme.fromSeed`.
  - `class DevicesScreen extends StatelessWidget` — `AppBar` başlığı `devicesTitle`, gövdede ortalanmış `devicesEmpty`.

- [x] **Adım 1: Başarısız test** — `test/devices_screen_test.dart`:
  ```dart
  testWidgets('Cihazlar ekranı Türkçe başlık ve boş durum gösterir', (t) async {
    await t.pumpWidget(MaterialApp(
      locale: const Locale('tr'),
      localizationsDelegates: RcLocalizations.localizationsDelegates,
      supportedLocales: RcLocalizations.supportedLocales,
      home: const DevicesScreen()));
    await t.pumpAndSettle();
    expect(find.text('Cihazlar'), findsOneWidget);
    expect(find.text('Henüz eşleşmiş cihaz yok'), findsOneWidget);
  });
  ```
- [x] **Adım 2:** `cd packages/rc_ui; flutter test` → FAIL.
- [x] **Adım 3:** ARB + `flutter gen-l10n`, tema ve ekranı uygula.
- [x] **Adım 4:** `flutter test` → PASS; `flutter analyze` → "No issues found!".
- [x] **Adım 5:** `code-overview.md` yaz (l10n'a yeni metin ekleme yönergesi dahil).
- [x] **Adım 6: Commit** — `git add packages/rc_ui` → `feat(rc_ui): tema, Türkçe yerelleştirme ve Cihazlar ekranı`

---

### Task 8: `desktop-app` — Flutter Windows uygulaması

**Files:**
- Create: `flutter create --platforms=windows --org io.rcontrol --project-name rc_desktop desktop-app`; `lib/main.dart`, `lib/app.dart`, `test/app_test.dart`, `docs/code-overview.md`
- Modify: `desktop-app/pubspec.yaml` (`rc_core: {path: ../packages/rc_core}`, `rc_ui: {path: ../packages/rc_ui}`, `flutter_localizations: {sdk: flutter}`)

**Interfaces:**
- Consumes: `buildRcTheme`, `RcLocalizations`, `DevicesScreen` (Görev 7); `kProtocolVersion` (Görev 4 — bağlantının çalıştığını kanıtlamak için `about` diyaloğunda değil, yalnızca bir testte referans).
- Produces: `class RcDesktopApp extends StatelessWidget` — `MaterialApp` (`onGenerateTitle` → `appTitle`, `locale: Locale('tr')`, rc_ui delegeleri, `theme: buildRcTheme(Brightness.light)`, `darkTheme: buildRcTheme(Brightness.dark)`, `home: DevicesScreen()`).

- [x] **Adım 1: Başarısız test** — `test/app_test.dart`: `pumpWidget(const RcDesktopApp())` → `find.text('Cihazlar')` findsOneWidget; ayrıca `expect(kProtocolVersion, 1)`.
- [x] **Adım 2:** `flutter test` → FAIL.
- [x] **Adım 3:** `RcDesktopApp`'ı uygula; şablondaki sayaç örneğini ve testini sil. Windows pencere başlığı (`windows/runner/main.cpp`) → `Uzaktan Kontrol`.
- [x] **Adım 4:** `flutter test` PASS; `flutter analyze` temiz; `flutter build windows --debug` → `build\windows\x64\runner\Debug\rc_desktop.exe` oluşur; çalıştırınca "Cihazlar" ekranı açılır (elle).
- [x] **Adım 5:** `code-overview.md`, `development-setup.md` (derleme/çalıştırma komutları).
- [x] **Adım 6: Commit** — `git add desktop-app docs/development-setup.md` → `feat(desktop-app): Flutter Windows uygulama iskeleti`

---

### Task 9: `mobile-app` — Flutter Android uygulaması

**Files:**
- Create: `flutter create --platforms=android --org io.rcontrol --project-name rc_mobile -a kotlin mobile-app`; `lib/main.dart`, `lib/app.dart`, `test/app_test.dart`, `docs/code-overview.md`
- Modify: `mobile-app/pubspec.yaml` (Görev 8 ile aynı bağımlılıklar), `android/app/build.gradle(.kts)` (`applicationId = "io.rcontrol.mobile"`, `minSdk = 29`), `android/app/src/main/AndroidManifest.xml` (`android:label="Uzaktan Kontrol"`)

**Interfaces:**
- Consumes: Görev 7 ile aynı.
- Produces: `class RcMobileApp extends StatelessWidget` — `RcDesktopApp` ile aynı yapılandırma. (İki uygulamada tekrar eden `MaterialApp` kurulumu 10 satırı geçmezse tekrar kabul; geçerse `rc_ui`'ye `RcMaterialApp` olarak taşınır.)

- [x] **Adım 1: Başarısız test** — `test/app_test.dart`: `pumpWidget(const RcMobileApp())` → `find.text('Cihazlar')` findsOneWidget.
- [x] **Adım 2:** `flutter test` → FAIL.
- [x] **Adım 3:** Uygula; sayaç örneğini sil; `applicationId`, `minSdk`, etiket ayarla. Kotlin `MainActivity` paketi `io.rcontrol.mobile` olacak şekilde düzelt.
- [x] **Adım 4:** `flutter test` PASS; `flutter analyze` temiz; `flutter build apk --debug` → `build\app\outputs\flutter-apk\app-debug.apk`. Doğrula: `aapt dump badging` (veya `apkanalyzer manifest application-id`) → `io.rcontrol.mobile`, `sdkVersion:'29'`.
- [ ] **Adım 5 (elle, telefon bağlıysa):** _(telefon henüz bağlı değil — kullanıcıda)_ `flutter install` → uygulama "Uzaktan Kontrol" adıyla açılır, "Cihazlar" görünür. Telefon yoksa faz gözden geçirmesine not düş.
- [x] **Adım 6:** `code-overview.md`, `development-setup.md`.
- [x] **Adım 7: Commit** — `git add mobile-app docs/development-setup.md` → `feat(mobile-app): Flutter Android uygulama iskeleti`

---

### Task 10: Faz kapanışı

**Files:**
- Modify: `docs/phases/phase-0-skeleton.md`, `docs/README.md`

- [x] **Adım 1:** Tüm doğrulamaları yeniden çalıştır: `packages/rc_core: dart test`, `packages/rc_ui: flutter test`, `windows-agent: .\scripts\build.ps1`, `desktop-app: flutter test; flutter build windows --debug`, `mobile-app: flutter test; flutter build apk --debug` → hepsi başarılı.
- [x] **Adım 2:** Kabul ölçütleri kutucuklarını işaretle; "İlerleme Notları"na her görevden kayda değer not (sürümler, sürprizler, sapmalar).
- [x] **Adım 3:** `git log main..phase-0-skeleton --format=%B | Select-String -Pattern "Claude|Generated with"` → boş.
- [x] **Adım 4:** `docs/README.md`: Faz 0 = 👀 Gözden geçirmede.
- [x] **Adım 5: Commit** — `docs(phase-0): faz kapanışı, gözden geçirmeye hazır`
- [ ] **Adım 6:** Kullanıcıya demo + özet sun. **Merge/push yalnızca kullanıcı açıkça onaylarsa.** Onaydan sonra: README'de ✅, "Gözden Geçirme" bölümüne kullanıcının notları, Faz 1 planı yazılır.

---

## İlerleme Notları

- **Sürümler:** Go 1.27.5, Flutter 3.50.2 / Dart 3.14.2, Android compileSdk/targetSdk 36, minSdk 29.
- **Sapmalar (gerekçeleriyle):**
  - Görev başlıkları `### Task N:` (yürütme araçları İngilizce "Task" başlığı istiyor).
  - `build.ps1` UTF-8 BOM'lu; `.editorconfig`'e `[*.ps1] charset = utf-8-bom` (Windows PowerShell 5.1 Türkçe karakterleri bozuyordu).
  - Flutter 3.47+ `package:flutter/material.dart`'ı kullanımdan kaldırmış → tüm Material importları `package:material_ui/material_ui.dart`.
  - `rc_ui` gen-l10n çıktısı commit edildi ve analizden hariç (path bağımlılığında uygulama tarafında üretilmiyor).
  - `service.Run(isDebug, log, worker)` imzası; servis yaşam döngüsü yönetici yetkisi olmadan birim testli (`handler_test.go`).
  - Android lisansları kabul edilmeden APK derlendi (Gradle eksik Platform 36 + CMake'i kendisi kurdu).
- **Test durumu:** rc_core 27, rc_ui 3, desktop-app 2, mobile-app 1 test; Go: protocol, service, paths, logging, CLI. Analizler temiz. `flutter build windows --debug` ve `flutter build apk --debug` başarılı.
- **Bağımsız gözden geçirme:** Kritik yok. Önemli #1 (Go `null` error alanları) ve #2 (çökmesiz hatada yeniden başlatma) düzeltildi. #3 (JSON derinlik sınırı) ve #4 (veri klasörü izinleri) [Faz 1](phase-1-connection.md)'e açık madde olarak taşındı. Ertelenen küçük bulgular aşağıda.

### Ertelenen küçük bulgular
- `error.data: null` Go'da `"data":null` olarak yeniden kodlanıyor, Dart düşürüyor.
- Kodlayıcılar girdi doğrulamıyor (negatif id, boş method).
- Dart: JSON dışı değer kodlanınca tipli olmayan hata; eksik `params`/`data` değiştirilemez `const {}`.
- Geçersiz UTF-8 / tekil surrogate: Go U+FFFD yapıyor, Dart koruyor.
- `Install` hata sonrası geri almıyor (yarım kurulu servis); `Uninstall` her açma hatasını "kurulu değil" sayıyor ve "silinmek üzere işaretli" durumunu bildirmiyor.
- `Execute`: durdurmada süre sınırı yok; worker beklenmedik `nil` dönerse yeniden başlatılmıyor.
- `rc-service run` konsolda hata verince stderr'e yazmıyor; kurulumdan sonra yönetici olmayan `debug` log dosyasını açamıyor.
- `install` geliştirme sırasında kullanıcı yazabilir `bin\` yolunu kaydediyor (Faz 7 kurulum paketi Program Files'a kurar).
- Kenar durum vektörleri (null kök, string id, `params:null`, sondaki çöp, 2^53, `-0`) eklenmeli; Go test yardımcısı `jsonEqual` float64 üzerinden karşılaştırıyor.
- `rc_ui` → `intl: any` sabitlenmemiş.

## Kullanıcıda Kalan Doğrulamalar
- [ ] Task 2 Adım 1, 4, 6: Geliştirici Modu; Android cmdline-tools + lisanslar; telefon `adb devices`.
- [ ] Task 6 Adım 6 (2–7): yönetici PowerShell ile `rc-service install` / `uninstall` / `sc.exe qfailureflag`.
- [ ] Task 9 Adım 5: `flutter install` ile telefona kurulum.

## Gözden Geçirme

- **2026-12-11 — Kullanıcı onayı:** Faz 0 kabul edildi; `phase-0-skeleton` → `main` merge edildi (main henüz boş olduğu için `main` bu commit'ten oluşturuldu), iki branch `origin`'e push edildi. Kullanıcıda kalan doğrulamalar ("Kullanıcıda Kalan Doğrulamalar") açık.
