# Uzaktan Kontrol Protokolü — v1

Ajanlar (`windows-agent`, `mobile-app` içindeki Android ajanı) ile kumandalar (`desktop-app`, `mobile-app`) arasındaki sözleşme. Go, Kotlin ve Dart uygulamaları bu belgeye ve [`vectors/`](vectors/) altındaki test vektörlerine uymak zorundadır.

- **Protokol sürümü:** `1`
- **Karar kayıtları:** [ADR-0009](../docs/adr/0009-tls-websocket-json-control-protocol.md) (kontrol kanalı), [ADR-0010](../docs/adr/0010-webrtc-for-screen-and-input.md) (ekran/giriş), [ADR-0012](../docs/adr/0012-pairing-and-certificate-pinning.md) (eşleştirme), [ADR-0017](../docs/adr/0017-sas-pairing-for-manual-code-entry.md) (SAS), [ADR-0019](../docs/adr/0019-local-admin-channel.md) (yönetim kanalı)

## 1. Taşıma

> Faz 1'de uygulanır.

- Ajan tek bir TCP portunda **TLS** dinler. Varsayılan port: **`47800`** (ayarlanabilir).
- `wss://<host>:47800/ws` — kontrol kanalı. Her WebSocket **metin çerçevesi** tek bir UTF-8 JSON nesnesi taşır.
- `https://<host>:47800/files/…` — dosya indirme/yükleme akışı (Range desteği). Kimlik: `Authorization: Bearer <token>`.
- Sunucu sertifikası kendinden imzalıdır; kumanda **SHA-256(DER sertifika)** parmak izini (64 küçük harf hex) sabitler.

### Sınırlar

| Sınır | Değer | Aşılırsa |
|---|---|---|
| Tek WebSocket mesajı | **1 048 576 bayt** (1 MiB) | Ajan bağlantıyı kapatır |
| JSON iç içe derinlik | **64** | `invalid_message` |
| İstek yanıt süresi (kumanda) | 10 sn | Kumanda isteği zaman aşımına uğratır |
| `hello` bekleme (ajan) | Bağlantıdan sonra 10 sn | Ajan bağlantıyı kapatır |

**Derinlik tanımı:** Kök nesne derinlik 1'dir; her `{` veya `[` bir artırır, `}` veya `]` bir azaltır; dize içindeki (`"…"`, kaçış dizileri dahil) parantezler sayılmaz. Çözücü derinliği JSON ayrıştırmasından **önce**, ham metin üzerinde denetler; böylece her dil aynı sınırı uygular ve derin girdi yığın taşmasına yol açmaz.

## 2. Mesaj Zarfı

Dört mesaj türü vardır.

### İstek

```json
{ "id": 12, "method": "power.sleep", "params": {} }
```

- `params` yoksa `{}` sayılır.

### Başarılı yanıt

```json
{ "id": 12, "result": { "ok": true } }
```

- `result` herhangi bir JSON değeri olabilir, `null` dahil.

### Hata yanıtı

```json
{ "id": 13, "error": { "code": "unknown_method", "message": "Bilinmeyen metot: foo.bar", "data": {} } }
```

- `code` ve `message` zorunlu string (`null` geçersiz); `data` isteğe bağlı, herhangi bir JSON değeri. `"data": null` alan yokmuş gibi işlenir.

### Olay

```json
{ "event": "screen.stopped", "data": { "reason": "projection_revoked" } }
```

- `data` yoksa `{}` sayılır.

### Sınıflandırma kuralları

Bir mesaj şu sırayla sınıflandırılır:

1. Kök değer JSON **nesnesi** değilse → geçersiz.
2. `method` ve `event` alanlarının ikisi birden varsa → geçersiz.
3. `method` varsa → **istek**.
4. `event` varsa → **olay**.
5. `id` varsa ve `result` / `error` alanlarından **tam olarak biri** varsa → `result` ise **başarılı yanıt**, `error` ise **hata yanıtı**.
6. Diğer her durum → geçersiz.

### Alan kuralları

| Alan | Kural |
|---|---|
| `id` | Tam sayı, `0` ile `2^53 − 1` (`9007199254740991`) arası. Ondalıklı, negatif veya üst sınırı aşan değer geçersiz. İsteklerde ve yanıtlarda zorunlu. |
| `method`, `event` | Boş olmayan string. Biçim önerisi: `ad.alani.metot`. |
| `params`, `data` (olay) | JSON nesnesi. |
| `error` | JSON nesnesi; `code` ve `message` alanları zorunlu ve string. |
| Bilinmeyen alanlar | Yok sayılır (ileri sürüm uyumluluğu). |

### Kodlayıcı (kanonik biçim)

Bir uygulama mesaj **gönderirken**:

- İstekte `params` her zaman yazılır (boşsa `{}`).
- Olayda `data` her zaman yazılır (boşsa `{}`).
- Hata nesnesinde `data` yalnızca değeri varsa yazılır.
- Bilinmeyen alanlar yazılmaz.
- Kodlayıcı geçersiz mesajı **kodlamayı reddeder** (tipli hata): `id` aralık dışı, boş `method`/`event`, nesne olmayan `params`/olay `data`'sı, JSON'a çevrilemeyen değer.

## 3. Hata Kodları

| Kod | Anlamı |
|---|---|
| `invalid_message` | Mesaj zarfı bu belgeye uymuyor |
| `unknown_method` | Ajan bu metodu tanımıyor |
| `invalid_params` | Metot tanınıyor ama `params` geçersiz |
| `unauthorized` | Bağlantı eşleşmemiş veya token geçersiz |
| `permission_denied` | Eşleşmiş ama işletim sistemi izni yok (örn. Android Erişilebilirlik kapalı) |
| `unsupported_version` | Protokol sürümleri uyuşmuyor |
| `unavailable` | Yetenek şu an kullanılamıyor (örn. Windows'ta oturum açık değil) |
| `not_found` | İstenen nesne (dosya/klasör yolu) yok |
| `conflict` | Hedef zaten var veya aynı hedefe süren başka bir işlem var |
| `internal` | Ajan tarafında beklenmeyen hata |

## 4. Sürümleme ve `hello`

> Davranış Faz 1'de uygulanır.

Bağlantı kurulunca kumanda ilk mesaj olarak `hello` gönderir:

```json
{ "id": 1, "method": "hello", "params": {
  "protocolVersion": 1,
  "deviceId": "7f3c9a2e-0b1d-4c5e-9f8a-1a2b3c4d5e6f",
  "deviceName": "Çalışma Masası PC",
  "platform": "windows",
  "appVersion": "0.1.0"
} }
```

- `platform`: `"windows"` veya `"android"`.
- `token` (isteğe bağlı): daha önce eşleştirmede alınan token. Verilmezse bağlantı eşleşmemiş sayılır.
- Ajan aynı alanlarla (`protocolVersion`, `deviceId`, `deviceName`, `platform`, `appVersion`) kendi bilgisini döner ve `"paired": true|false` ekler. Token verildiği halde geçersizse (iptal edilmiş veya bilinmeyen) `"tokenRejected": true` da eklenir.
- Bağlantının **ilk mesajı** `hello` olmalıdır; değilse ajan `invalid_message` hatası döner ve bağlantıyı kapatır. 10 sn içinde `hello` gelmezse ajan bağlantıyı kapatır.
- Sürüm uyuşmazsa ajan `unsupported_version` hatası döner ve bağlantıyı kapatır.
- Eşleşmemiş bağlantı yalnız `hello` ve `pairing.*` çağırabilir; diğerleri `unauthorized`.

## 5. Ad Alanları

| Ad alanı | İçerik | Faz |
|---|---|---|
| `hello` | Sürüm ve kimlik takası | 1 |
| `pairing.*` | Eşleştirme: QR sırrı veya kod + SAS, token üretimi | 1 |
| `admin.*` | **Yalnız yerel yönetim kanalı** (eşleştirme başlatma/onay, eşleşmiş cihazlar, iptal) | 1 |
| `device.*` | Cihaz bilgisi, yetenekler (`device.capabilities`) | 1–2 |
| `power.*` | Kapat, yeniden başlat, uyku, hazırda beklet, oturumu kapat, kilitle (Android'de yalnız `power.lock`) | 2, 4 |
| `process.*` | İşlem listesi, sonlandırma (PC) | 2 |
| `system.*` | Sistem bilgisi (`system.info`) | 2 |
| `session.*` | Yalnız servis ↔ yardımcı IPC (§8) | 2 |
| `audio.*` | Ses seviyesi, sessiz, medya tuşları (`audio.mediaKey`); Android'de ses akışları ve zil kipi | 2, 4 |
| `android.*` | Android sistem eylemleri (`android.globalAction`) | 4 |
| `fs.*` | Dosya sistemi gezinme ve işlemleri | 3 |
| `screen.*` | Ekran yayını başlat/durdur, monitör seçimi, WebRTC sinyalleşmesi | 5 |
| `input.*` | Giriş olayları (yedek; asıl kanal WebRTC DataChannel) | 5 |

### 5.1 `pairing.*` (dış kanal, eşleşmemiş bağlantı da çağırabilir)

Ajanda bir **eşleştirme oturumu** vardır (yönetim kanalından `admin.pairing.start` ile açılır): 6 haneli **kod**, 32 baytlık **QR sırrı**, 5 dk geçerlilik, **5** hatalı deneme hakkı. Deneme sayacı oturuma aittir (yeniden bağlanmak sıfırlamaz). Oturum başarıyla bir kez kullanılınca biter.

| Metot | `params` | `result` |
|---|---|---|
| `pairing.claim` | `{secret, clientId, clientName, platform}` | `{token, deviceId, deviceName}` |
| `pairing.begin` | `{code, clientId, clientName, platform}` | `{commitment}` |
| `pairing.reveal` | `{nonce}` | `{nonce}` |
| `pairing.confirm` | `{}` | `{token, deviceId, deviceName}` |

- **QR yolu:** `pairing.claim` yalnız **QR sırrını** kabul eder (kodu değil). Kumanda bağlanırken parmak izini QR'daki `fp` ile sabitlemiştir.
- **Elle yol (SAS, §6):** `pairing.begin` yalnız **6 haneli kodu** kabul eder (QR sırrını değil) → ajan taahhüdü döner. `pairing.reveal` ile kumanda `Nc`'yi gönderir, ajan `Na`'yı açıklar. İki taraf SAS'ı gösterir. Kullanıcı kumandada onaylayınca kumanda `pairing.confirm` gönderir; ajan yanıtı PC'deki onay (`admin.pairing.decide`) gelene kadar en fazla **120 sn** bekletir.
- `clientId`: kumandanın kalıcı UUID'si; `clientName`: kullanıcıya gösterilen ad; `platform`: `windows|android`.
- `commitment`, `nonce`: base64url (dolgusuz), 32 bayt. `token`: 32 rastgele bayt, base64url (dolgusuz, 43 karakter). Ajan token'ın yalnız SHA-256 özetini saklar.
- Başarılı eşleştirmeden sonra **aynı bağlantı** eşleşmiş sayılır.

| Durum | Hata |
|---|---|
| Yanlış sır / yanlış kod | `unauthorized`, `data: {"remainingAttempts": n}` |
| Oturum yok, süresi dolmuş, deneme hakkı bitmiş | `unauthorized` |
| Başka bir SAS akışı sürüyor | `unavailable` |
| Sıra dışı çağrı (`begin` olmadan `reveal`/`confirm`) | `invalid_params` |
| PC'de reddedildi | `unauthorized` (oturum biter) |
| PC 120 sn içinde karar vermedi | `unavailable` (oturum biter) |

### 5.2 `device.*`

| Metot | `params` | `result` |
|---|---|---|
| `device.info` | `{}` | `{deviceId, deviceName, platform, osVersion, appVersion}` |
| `device.capabilities` | `{}` | `{capabilities: {<ad>: durum}, session: {active, user}, permissions?}` |

| Olay | `data` |
|---|---|
| `device.capabilitiesChanged` | `device.capabilities` sonucuyla aynı — oturum açılınca/kapanınca (Android'de bir izin değişince) eşleşmiş bağlantılara gönderilir |

- **Yetenek durumları:** `available` (kullanılabilir), `no_session` (kullanıcı oturumu yok — oturum gerektiren eylem), `no_permission` (Android: gereken izin verilmemiş; telefonda verilebilir), `unsupported` (bu cihazda yok, örn. hazırda bekletme kapalı). Kumanda tanımadığı durumu `unsupported` sayar.
- **Windows ajanı yetenek adları:** `power.shutdown`, `power.restart`, `power.sleep`, `power.hibernate`, `power.logoff`, `power.lock`, `system.info`, `process.list`, `process.kill`, `audio.volume`, `audio.media`, `fs.read`, `fs.write`, `fs.recycle`. Oturum gerektirenler: `power.lock`, `power.logoff`, `audio.volume`, `audio.media`, `fs.recycle`.
- **Android ajanı yetenek adları** ([ADR-0025](../docs/adr/0025-android-control-actions.md)): `power.lock`, `android.globalAction`, `system.info`, `audio.volume`, `audio.media`, `audio.streams`, `audio.ringer`, `fs.read`, `fs.write`, `fs.recycle`. `fs.recycle` her zaman `unsupported`; diğer `power.*` ve `process.*` `unsupported`. `power.lock` ve `android.globalAction` erişilebilirlik hizmetine, `fs.*` "tüm dosyalara erişim"e bağlıdır (yoksa `no_permission`).
- `session.user`: konsol oturumundaki kullanıcı adı, oturum yoksa `null`. Android'de `session` her zaman `{active: true, user: null}`.
- `permissions` (yalnız Android): `{accessibility, allFiles, notificationPolicy, batteryOptimization, notifications}`; her biri `"granted"` | `"denied"`. `batteryOptimization: "granted"` = pil optimizasyonundan muaf. Windows ajanı bu alanı göndermez.
- Bu bölümdeki ve §5.4–5.8'deki metotlar yalnız **eşleşmiş** bağlantıda kullanılabilir; aksi `unauthorized`.

### 5.3 `admin.*` (yalnız `ws://127.0.0.1:47801/admin`)

Bağlantı yükseltmesinde `Authorization: Bearer <admin token>` zorunludur; yoksa/yanlışsa HTTP 401. Admin token `%ProgramData%\RemoteControl\admin.token` dosyasındadır ([ADR-0019](../docs/adr/0019-local-admin-channel.md)). Bu kanalda `hello` gerekmez.

| Metot | `params` | `result` |
|---|---|---|
| `admin.pairing.start` | `{}` | `{code, qrUri, expiresAt}` (`expiresAt` RFC 3339, UTC) |
| `admin.pairing.cancel` | `{}` | `{}` |
| `admin.pairing.decide` | `{approve: bool}` | `{}` |
| `admin.devices.list` | `{}` | `{devices: [{clientId, name, platform, pairedAt, lastSeenAt}]}` |
| `admin.devices.revoke` | `{clientId}` | `{}` — açık bağlantıları da kapatılır |

| Olay | `data` |
|---|---|
| `admin.pairing.sasPending` | `{sas, clientName, platform}` |
| `admin.pairing.completed` | `{clientId, name}` |
| `admin.pairing.failed` | `{reason}` — `expired`, `attempts`, `rejected`, `cancelled`, `timeout` |

### 5.4 `power.*` (Windows; Android'de yalnız `power.lock`)

| Metot | `params` | `result` |
|---|---|---|
| `power.shutdown` | `{delaySeconds: 0..600, force: bool}` | `{scheduledAt}` (RFC 3339, UTC) |
| `power.restart` | `{delaySeconds: 0..600, force: bool}` | `{scheduledAt}` |
| `power.cancel` | `{}` | `{cancelled: bool}` — bekleyen kapatma yoksa `false` |
| `power.state` | `{}` | `{pending: null \| {action: "shutdown"\|"restart", at}}` |
| `power.sleep` | `{}` | `{}` — ajan yanıtı gönderdikten ~1 sn sonra uyur |
| `power.hibernate` | `{}` | `{}` — aynı |
| `power.logoff` | `{force: bool}` | `{}` — konsol oturumu |
| `power.lock` | `{}` | `{}` — oturum yardımcısında |

- `force: true`: açık uygulamalar kaydedilmeden kapatılır. `false`: bir uygulama engellerse kapatma gerçekleşmeyebilir.
- Bekleyen kapatma/yeniden başlatma varken yeni istek öncekinin yerini alır.
- Windows kullanıcıya `Uzaktan Kontrol: <kumanda adı> tarafından kapatma istendi` (veya `yeniden başlatma`) uyarısını gösterir.
- `delaySeconds` aralık dışı → `invalid_params`; oturum gerektiren eylem ve oturum yok → `unavailable`; yetenek `unsupported` → `unavailable`.
- **Android:** yalnız `power.lock` vardır (erişilebilirlik `GLOBAL_ACTION_LOCK_SCREEN`); diğer `power.*` metotları → `unavailable`. Erişilebilirlik izni yoksa → `permission_denied`, `data: {reason: "accessibility"}`.

### 5.5 `system.info`

| Metot | `params` | `result` |
|---|---|---|
| `system.info` | `{}` | aşağıdaki nesne |

```json
{ "hostname": "MASAUSTU", "osVersion": "Windows 11 Pro (26200)", "uptimeSeconds": 5400,
  "cpu": { "model": "AMD Ryzen 7 5800X", "cores": 16, "percent": 12.5 },
  "memory": { "totalBytes": 34359738368, "usedBytes": 12884901888 },
  "disks": [ { "mount": "C:", "label": "Sistem", "totalBytes": 1000202039296, "freeBytes": 402653184000 } ],
  "network": [ { "name": "Wi-Fi", "ipv4": ["192.168.1.20"], "rxBytesPerSec": 1200, "txBytesPerSec": 800 } ],
  "battery": null, "activeWindow": "Belge1 - Word", "model": null }
```

- `percent`: son iki örnek arası toplam CPU kullanımı (0–100). Ağ hızları önceki `system.info` çağrısına göre (ilk çağrıda 0).
- `battery`: pil yoksa `null`, varsa `{percent, charging}`; Android ayrıca `temperatureC` (sayı) ve `health` (`good`|`overheat`|`dead`|`over_voltage`|`cold`|`unknown`) ekler. `activeWindow`: oturum yoksa veya alınamazsa `null` (Android'de her zaman `null`).
- `model`: cihaz modeli (Android: `"<üretici> <model>"`), bilinmiyorsa `null` (Windows ajanı `null` gönderir).
- **Android:** `cpu.percent` `null` olabilir (Android 8+ uygulamalara toplam CPU kullanımını vermez); `cpu.model` boş olabilir. `disks`: dahili depolama ve takılı SD kartlar. Kumanda `null` yüzdeyi "—" gösterir.

### 5.6 `process.*` (Windows)

| Metot | `params` | `result` |
|---|---|---|
| `process.list` | `{}` | `{processes: [{pid, name, cpuPercent, memoryBytes, sessionId}]}` |
| `process.kill` | `{pid, name?}` | `{}` |

- `cpuPercent`: önceki listeye göre, tüm çekirdeklerin toplamına oranla (0–100).
- Sonlandırılamayanlar → `permission_denied`: PID 0 ve 4, Windows'un kritik işaretli işlemleri, ajanın kendi süreçleri, işletim sisteminin erişimi reddettiği işlemler. Bulunamayan PID → `invalid_params`.
- `name` (isteğe bağlı, ≤ 260): kumandanın listede gördüğü ad. Verilirse ve PID'nin şu anki adı farklıysa (büyük/küçük harf duyarsız) ajan sonlandırmaz → `invalid_params` ("İşlem değişti; listeyi yenileyin"). Kumandanın listesi eskiyken PID başka bir işleme geçmiş olabilir; `name` göndermeyen eski kumandalar için davranış aynıdır.

### 5.7 `audio.*`

| Metot | `params` | `result` |
|---|---|---|
| `audio.get` | `{}` | `{volume: 0..100, muted: bool}` |
| `audio.set` | `{volume: 0..100}` | `{volume, muted}` |
| `audio.mute` | `{muted: bool}` | `{volume, muted}` |
| `audio.mediaKey` | `{key: "playPause"\|"next"\|"previous"\|"stop"}` | `{}` |

| `audio.streams` | `{}` | `{streams: [{stream, volume: 0..100}]}` (Android) |
| `audio.setStream` | `{stream, volume: 0..100}` | `{stream, volume}` (Android) |
| `audio.ringerMode` | `{}` | `{mode}` (Android) |
| `audio.setRingerMode` | `{mode: "normal"\|"vibrate"\|"silent"}` | `{mode}` (Android) |

- Windows'ta varsayılan çıkış aygıtının ana ses seviyesi; oturum yardımcısında çalışır (oturum yoksa `unavailable`).
- **Android:** `audio.get`/`set`/`mute` medya akışına (`STREAM_MUSIC`) uygulanır; `audio.mediaKey` medya oturumuna tuş gönderir.
- `stream`: `media` | `ring` | `notification` | `alarm` | `call`. Seviye 0–100'e ölçeklenir; ajan en yakın adıma yuvarlar ve gerçek değeri döner. Bilinmeyen `stream`/`mode` → `invalid_params`.
- `audio.setRingerMode {mode: "silent"}` ve "Rahatsız Etmeyin" izni (`notificationPolicy`) yok → `permission_denied`, `data: {reason: "notification_policy"}`.
- Yetenekler: `audio.streams` (akışlar), `audio.ringer` (zil kipi).

### 5.9 `android.*` (Android)

| Metot | `params` | `result` |
|---|---|---|
| `android.globalAction` | `{action}` | `{}` |

- `action`: `back` | `home` | `recents` | `notifications` | `quickSettings` | `powerDialog` | `lockScreen` (erişilebilirlik `performGlobalAction`). Bilinmeyen değer → `invalid_params`.
- Erişilebilirlik hizmeti etkin değil → `permission_denied`, `data: {reason: "accessibility"}`. Windows ajanında metot yoktur → `unknown_method`.


### 5.8 `fs.*` (dosyalar)

[ADR-0022](../docs/adr/0022-file-transfer-protocol.md), [ADR-0023](../docs/adr/0023-file-system-access-scope.md). Akış (indirme/yükleme) WebSocket'te değil, §9'daki HTTPS uç noktalarındadır.

| Metot | `params` | `result` |
|---|---|---|
| `fs.roots` | `{}` | `{separator, roots: [{path, label, kind, totalBytes?, freeBytes?}]}` |
| `fs.list` | `{path, showHidden?: bool}` | `{path, entries: [Girdi], truncated: bool}` |
| `fs.stat` | `{path}` | `Girdi` + `path` |
| `fs.mkdir` | `{path}` | `{}` |
| `fs.rename` | `{path, newName}` | `{path}` — yeni tam yol |
| `fs.delete` | `{paths: [..], permanent: bool}` | `{results: [{path, ok, code?}]}` |

- **Girdi:** `{name, type: "file"|"dir"|"link", linkTarget: "file"|"dir"|null, size, modified: "<RFC 3339 UTC>", hidden, readOnly}`. `size` klasörde `0`. Sıralama kumandanın işidir.
- **`kind`:** `drive` | `desktop` | `documents` | `downloads` | `pictures`. Sürücülerde `totalBytes`/`freeBytes` vardır. Android kökleri ([ADR-0026](../docs/adr/0026-android-file-access-scope.md)): dahili depolama ve SD kartlar (`drive`), İndirilenler (`downloads`), Belgeler (`documents`), DCIM (`pictures`). Kumanda tanımadığı türü klasör sayar.
- **`separator`:** ajanın yol ayırıcısı (Windows `\`, Android `/`). Kumanda yolu kendisi kurmaz; `fs.roots`/`fs.list`'ten gelen yolu `separator` ve girdinin `name`'i ile birleştirir.
- **Yol kuralları:** mutlak yerel yol, UTF-8, ≤ 32 767 karakter. Göreli yol, `..` bileşeni, `\\?\` / `\\.\` / UNC öneki, akış adı (`dosya:akış`) → `invalid_params`. `newName` ayırıcı, `:` veya sondaki nokta/boşluk içeremez → `invalid_params`.
- **Yasak yollar** (bağlar çözüldükten sonra): ajanın veri klasörü (her işlem) ve kurulum klasörü (yazma) → `permission_denied`. Kişisel kullanım: diğer yollar tam erişimdir.
- **Android yol kuralları:** `/` ayırıcı, mutlak yol; `..`, boş bileşen, NUL → `invalid_params`. Uygulamanın kendi klasörleri (`/data/data/io.rcontrol.mobile`, `/data/user/0/io.rcontrol.mobile`, `<harici>/Android/data/io.rcontrol.mobile`, `<harici>/Android/obb/io.rcontrol.mobile`) bağlar ve takma adlar (`/sdcard`, `/storage/self/primary`) çözüldükten sonra → `permission_denied`. Gizli = adı `.` ile başlayan girdi. "Tüm dosyalara erişim" yoksa tüm `fs.*` → `permission_denied`, `data: {reason: "all_files"}`.
- `fs.list` en fazla 10 000 girdi döner; fazlası kesilir ve `truncated: true`. `showHidden` verilmezse `false` (gizli girdiler dönmez).
- `fs.mkdir` / `fs.rename`: hedef varsa `conflict`; üst klasör veya kaynak yoksa `not_found`.
- **`fs.delete`:** 1–500 yol. `permanent: false` → Windows'ta oturum yardımcısı ile kullanıcının Geri Dönüşüm Kutusu'na; oturum yoksa **istek bütünüyle** `unavailable` (`data: {reason: "no_session"}`) — ajan kendiliğinden kalıcı silmez. `permanent: true` → kalıcı silme; klasörler içeriğiyle, ama bağların **içine inilmez** (yalnız bağ silinir). Yol başına sonuç: `ok: true` veya `ok: false` + `code` (`not_found`, `permission_denied`, `invalid_params`, `unavailable`, `internal`).
- **Android'de Geri Dönüşüm yok:** `permanent: false` → **istek bütünüyle** `unavailable`, `data: {reason: "no_recycle"}`; hiçbir şey silinmez. Kumanda `fs.recycle` yeteneği `unsupported` ise yalnız iki adımlı onaylı kalıcı silmeyi sunar. Silinen/eklenen dosyalar için medya taraması yapılır.

## 6. SAS ve Taahhüt Algoritması

[ADR-0017](../docs/adr/0017-sas-pairing-for-manual-code-entry.md). `‖` bayt birleştirme; dizeler UTF-8 baytlarıdır.

```
commitment = SHA-256( "rcontrol-commit-v1" ‖ Na )
sasBytes   = HMAC-SHA256( key = Na ‖ Nc,
                          msg = "rcontrol-sas-v1" ‖ fingerprint(32 ham bayt) ‖ clientId )
sas        = (ilk 4 bayt, büyük sonlu uint32) mod 1 000 000, 6 haneye sıfırla doldurulmuş
```

- `Na`: ajanın, `Nc`: kumandanın 32 baytlık rastgele sayısı.
- Kumanda `fingerprint` olarak TLS'te **gördüğü** sertifikanınkini, ajan **kendi** sertifikasınınkini kullanır.
- Kumanda, `Na` açıklanınca taahhüdü doğrular; uyuşmazsa eşleştirmeyi iptal eder.
- Test vektörleri: [`vectors/sas/`](vectors/sas/); başvuru uygulaması: [`tools/sas_reference.py`](tools/sas_reference.py).

## 7. QR URI Biçimi

```
rcontrol://pair?v=1&host=<ipv4>&port=<port>&id=<deviceId>&fp=<hex64>&s=<qrSecret>&name=<url-kodlu ad>
```

- `v` = `1`; `fp` 64 küçük harf hex; `s` QR sırrı (base64url, 43 karakter); `name` UTF-8, URL-kodlu.
- Eksik alan, farklı şema/sürüm, geçersiz port veya parmak izi → kumanda URI'yi reddeder.

## 8. Servis ↔ Oturum Yardımcısı IPC (Windows, yalnız yerel)

[ADR-0020](../docs/adr/0020-service-session-helper-ipc.md). Ağa açık değildir; kumandalar kullanmaz.

- **Boru:** `\\.\pipe\rcontrol-session-<32 hex>` — ad her yardımcı başlatmada rastgele; servis boruyu (`FILE_FLAG_FIRST_PIPE_INSTANCE`, tek örnek, uzak istemci reddi, DACL `D:P(A;;GA;;;SY)(A;;0x12008b;;;<kullanıcı SID>)` — kullanıcıya `GENERIC_WRITE` verilmez, çünkü yeni boru örneği açma hakkını içerir) yardımcıyı başlatmadan önce oluşturur ve adı `rc-session --pipe <ad>` ile verir.
- **Doğrulama:** servis istemci PID'ini başlattığı yardımcının PID'iyle karşılaştırır; yardımcı sunucunun Session 0'da olduğunu denetler.
- **Çerçeve:** 4 bayt little-endian uzunluk + §2 mesaj zarfı (aynı kodlayıcı, ≤ 1 048 576 bayt, derinlik ≤ 64).
- **Yön:** istekleri yalnız servis gönderir (zaman aşımı 5 sn); yardımcıdan gelen istekler yok sayılır.

| Metot | `params` | `result` |
|---|---|---|
| `session.info` | `{}` | `{sessionId, user, activeWindow}` |
| `session.lock` | `{}` | `{}` |
| `session.logoff` | `{force: bool}` | `{}` — yanıt gönderildikten ~0,5 sn sonra `ExitWindowsEx` (zorlamasızda uygulamalar kaydetme fırsatı bulur) |
| `audio.get` / `audio.set` / `audio.mute` / `audio.mediaKey` | §5.7 | §5.7 |
| `fs.recycle` | `{paths: [..]}` (1–500 mutlak yol) | `{results: [{path, ok, code?}]}` — kullanıcının Geri Dönüşüm Kutusu'na; yol başına sonuç §5.8 `fs.delete` gibi |

## 9. Dosya Aktarımı (`/files`, HTTPS)

[ADR-0022](../docs/adr/0022-file-transfer-protocol.md). Kontrol kanalıyla **aynı** TLS dinleyicisi ve sertifika (kumanda parmak izini aynı şekilde sabitler).

- **Kimlik:** `Authorization: Bearer <eşleştirme token'ı>`. Yok, geçersiz veya eşleşmesi iptal edilmiş → `401`. Token loglara yazılmaz.
- **Yol:** `path` sorgu parametresi, yüzde kodlu UTF-8; §5.8 yol kuralları ve yasak yollar aynen geçerlidir.
- **Hata gövdesi:** `Content-Type: application/json`, `{code, message}` (§3 kodları). Eşleme: `invalid_params` 400, `unauthorized` 401, `permission_denied` 403, `not_found` 404, `conflict` 409, Range dışı 416, eşzamanlılık sınırı 429, `unavailable` 503, `internal` 500.
- **Eşzamanlılık:** aynı eşleşmiş kumandadan en fazla 4 süren aktarım; fazlası `429`.

### İndirme

`GET /files/download?path=<yol>`

- `200` tam içerik veya `Range: bytes=<başlangıç>-[<son>]` ile `206` (`Content-Range`). Tek aralık desteklenir.
- `ETag`: boyut ve değişiklik zamanından türetilir. Devam eden kumanda `If-Range: <ETag>` gönderir; dosya değişmişse ajan `200` ile **baştan** verir ve kumanda yarım dosyayı atar.
- `Content-Disposition: attachment; filename*=UTF-8''<ad>`. Klasör → `400` (`invalid_params`).

### Yükleme (devam ettirilebilir)

`HEAD /files/upload?path=<hedef>[&overwrite=0|1]` → `200`, `Upload-Offset: <alınan bayt>` (yarım yükleme yoksa `0`). `overwrite` verilirse PUT'un çakışma denetimi önceden yapılır: hedef var ve `overwrite=0` (veya hedef klasör) ya da aynı hedefe başka yükleme sürüyor → `409`. Kumanda bunu göndermelidir: ajan PUT hatalarını gövdeyi okumadan verip bağlantıyı kapatabilir; büyük gövde yazan istemci yanıtı göremez.

`PUT /files/upload?path=<hedef>&size=<toplam>&overwrite=0|1`

- Gövde baştan ise `Content-Range` gerekmez; devamda `Content-Range: bytes <S>-<E>/<toplam>` ve `S` = ajandaki `Upload-Offset` olmalı, aksi `409` + doğru `Upload-Offset` başlığı.
- Ajan hedefin yanında gizli `<ad>.rcpart` dosyasına yazar. Parça alındı, dosya tamamlanmadı → `204` + `Upload-Offset`. Son bayt gelince boyut doğrulanır, `.rcpart` hedefe taşınır → `201`.
- Hedef varsa ve `overwrite=0` → `409` (`conflict`); aynı hedefe süren başka yükleme → `409`. Toplamı aşan gövde → `400`, hedef oluşmaz. Üst klasör yoksa → `404`.
- 24 saattir dokunulmayan `.rcpart` dosyaları ajan tarafından silinir.

**Örnek — kesilen yüklemenin devamı:**

```
PUT  /files/upload?path=C%3A%5CUsers%5Ca%5Cvideo.mp4&size=3000000000&overwrite=0   (bağlantı 1 200 000 000. baytta koptu)
HEAD /files/upload?path=C%3A%5CUsers%5Ca%5Cvideo.mp4             → 200, Upload-Offset: 1200000000
PUT  /files/upload?path=…&size=3000000000&overwrite=0
     Content-Range: bytes 1200000000-2999999999/3000000000         → 201
```
