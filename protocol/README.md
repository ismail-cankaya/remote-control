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

### Bluetooth (1.15.1, [ADR-0042](../docs/adr/0042-bluetooth-transport.md))

Ağ yokken telefon Windows ajanına, bilgisayar Android ajanına (1.15.2) klasik Bluetooth'un RFCOMM kanalından bağlanır. Hizmet kimliği: **`da425e63-2f63-460e-965d-7000eee4bd2f`**. Kanalın içinden aynı TLS, aynı sertifika ve yalnız `/ws` ve Windows ajanında `/alerts` (1.15.2) geçer; öteki yollar `403` döner. Bluetooth eşlemesi güven sayılmaz: `hello`, token ve eşleştirme kuralları aynıdır.

- Tek mesaj en çok 256 KiB; daha büyük yanıt yerine `too_large` hatası gelir. Aynı anda en çok 3 bağlantı. Kumandada ping 30 sn, istek süresi 60 sn.
- `fs.*`, `screen.*`, `camera.*`, `gamepad.*`, `support.*` (4.0.0), `clipboard.image`, `clipboard.setImage` ve `media.art` (2.2.0) → `transport_unsupported` (1.15.1'de `process.watch` da).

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
| `transport_unsupported` | Özellik bu yoldan (Bluetooth) kullanılamaz (1.15.1) |
| `too_large` | Yanıt Bluetooth sınırını aşıyor (1.15.1) |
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
- Ajan aynı alanlarla (`protocolVersion`, `deviceId`, `deviceName`, `platform`, `appVersion`) kendi bilgisini döner ve `"paired": true|false` ekler. Token verildiği halde geçersizse (iptal edilmiş veya bilinmeyen) `"tokenRejected": true` da eklenir. Bağlanan misafirse (6.3.0, §5.1) `"guestUntil"` (RFC 3339) eklenir.
- Bağlantının **ilk mesajı** `hello` olmalıdır; değilse ajan `invalid_message` hatası döner ve bağlantıyı kapatır. 10 sn içinde `hello` gelmezse ajan bağlantıyı kapatır.
- Sürüm uyuşmazsa ajan `unsupported_version` hatası döner ve bağlantıyı kapatır.
- Eşleşmemiş bağlantı yalnız `hello` ve `pairing.*` çağırabilir; diğerleri `unauthorized`.

## 5. Ad Alanları

| Ad alanı | İçerik | Faz |
|---|---|---|
| `hello` | Sürüm ve kimlik takası | 1 |
| `pairing.*` | Eşleştirme: QR sırrı veya kod + SAS, token üretimi | 1 |
| `admin.*` | Yerel yönetim kanalı (eşleştirme başlatma/onay, eşleşmiş cihazlar, iptal). 3.2.0'dan başlayarak bir bölümü dış kanalda da vardır (§5.20) | 1 |
| `device.*` | Cihaz bilgisi, yetenekler (`device.capabilities`) | 1–2 |
| `elevation.*` | Yönetici Modu (§5.18), iki kanalda | 3.0.0 |
| `audit.*` | Denetim günlüğü (§5.19), iki kanalda | 3.1.0 |
| `message.*` | Mesajlaşma (§5.21), iki kanalda | 3.5.0 |
| `balance.*` | Dijital denge (§5.23), iki kanalda | 5.0.0 |
| `netguard.*` | Güvenlik ağı köprüsü (§5.24), iki kanalda | 5.7.1 |
| `power.*` | Kapat, yeniden başlat, uyku, hazırda beklet, oturumu kapat, kilitle (Android'de yalnız `power.lock`) | 2, 4 |
| `process.*` | İşlem listesi, sonlandırma (PC) | 2 |
| `system.*` | Sistem bilgisi (`system.info`) | 2 |
| `session.*` | Yalnız servis ↔ yardımcı IPC (§8) | 2 |
| `audio.*` | Ses seviyesi, sessiz, medya tuşları (`audio.mediaKey`); Android'de ses akışları ve zil kipi | 2, 4 |
| `android.*` | Android sistem eylemleri (`android.globalAction`) | 4 |
| `app.*` | Yüklü uygulama ve oyunlar: liste, simge, açma (PC, §5.11) | 10 |
| `window.*` | Açık pencereler: liste, öne getirme, kapatma (PC, §5.12) | 10 |
| `clipboard.*` | Pano metnini okuma ve yazma (§5.13) | 11 |
| `gamepad.*` | Telefonu PC'de oyun kolu olarak kullanma (§5.15) | 13 |
| `fs.*` | Dosya sistemi gezinme ve işlemleri | 3 |
| `screen.*` | Ekran yayını başlat/durdur, monitör ve kalite, WebRTC sinyalleşmesi, yönetici kontrolü onayı (§5.10) | 5 |
| `camera.*` | Telefonun kamerası: yayını açma, ayar, durdurma (Android, §5.16) | 2.4 |
| (DataChannel `input`) | Fare, klavye ve metin girişi — WebSocket metodu değil, §10 | 5 |
| (DataChannel `gamepad`) | Kol durumu ve titreşim (ikili) — §11 | 13 |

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
- **Misafir (6.3.0, [ADR-0097](../docs/adr/0097-guest-access.md)):** oturum `guestMinutes` ile açıldıysa `claim` ve `confirm` yanıtında `guestUntil` (RFC 3339) da vardır; süre o an başlar. Misafir yalnız `device.info`, `device.capabilities`, `screen.monitors`, `screen.start`, `screen.answer`, `screen.configure`, `screen.stop` çağırabilir; ötekiler `permission_denied`, `data: {reason: "guest"}`. `input` olayları işlenmez, `hideIndicator` kabul edilmez, `/files`, `/audio` ve `/alerts` token'ı tanımaz. Süre dolunca yayın `screen.stopped {reason: "guest_expired"}` ile biter, kayıt silinir, bağlantı kapanır.

| Durum | Hata |
|---|---|
| Yanlış sır / yanlış kod | `unauthorized`, `data: {"remainingAttempts": n}` |
| Tam eşleşmiş cihaz misafir kodunu kullandı (6.3.0) | `invalid_params`, `data: {reason: "already_paired"}` |
| Oturum yok, süresi dolmuş, deneme hakkı bitmiş | `unauthorized` |
| Başka bir SAS akışı sürüyor | `unavailable` |
| Sıra dışı çağrı (`begin` olmadan `reveal`/`confirm`) | `invalid_params` |
| PC'de reddedildi | `unauthorized` (oturum biter) |
| PC 120 sn içinde karar vermedi | `unavailable` (oturum biter) |

### 5.2 `device.*`

| Metot | `params` | `result` |
|---|---|---|
| `device.info` | `{}` | `{deviceId, deviceName, platform, osVersion, appVersion, bluetoothAddress?, lanAddress?: {host, port}}` — son ikisi Windows, 1.15.1: ajanın öteki yoldaki adresleri |
| `device.capabilities` | `{}` | `{capabilities: {<ad>: durum}, session: {active, user}, permissions?, transport?: "lan"\|"bluetooth"}` |

| Olay | `data` |
|---|---|
| `device.capabilitiesChanged` | `device.capabilities` sonucuyla aynı — oturum açılınca/kapanınca (Android'de bir izin değişince) eşleşmiş bağlantılara gönderilir |

- **Yetenek durumları:** `available` (kullanılabilir), `no_session` (kullanıcı oturumu yok — oturum gerektiren eylem), `no_permission` (gereken izin yönetilen cihazda verilmemiş: Android izni ya da kapalı "Pano paylaşımı" / "Bildirim paylaşımı"; cihazda verilebilir), `transport_unsupported` (Bluetooth bağlantısında kapalı, Wi-Fi gerekir; 1.15.1), `unsupported` (bu cihazda yok, örn. hazırda bekletme kapalı). Kumanda tanımadığı durumu `unsupported` sayar.
- **Windows ajanı yetenek adları:** `admin.elevation` (3.0.0, §5.18), `admin.audit` (3.1.0, §5.19), `admin.remote` (3.2.0, §5.20), `message.chat` (3.5.0, §5.21), `support.call` (4.0.0, §5.22), `support.video` (4.1.0, §5.22), `support.add` (4.2.0, §5.22), `power.shutdown`, `power.restart`, `power.sleep`, `power.hibernate`, `power.logoff`, `power.lock`, `system.info`, `process.list`, `process.kill`, `audio.volume`, `audio.media`, `audio.stream` (1.6.0), `media.nowPlaying` (2.2.0), `fs.read`, `fs.search` (2.0.0), `fs.write`, `fs.recycle`, `screen.view`, `screen.control`, `screen.record` (6.2.0, §5.10), `input.keys` (1.5.1), `pointer.show` (1.7.1), `app.launch`, `window.control`, `clipboard.read`, `clipboard.write`, `notification.read` (her zaman `unsupported`), `gamepad.control` (Faz 13; sürücünün durumu `gamepad.status`'ta). Oturum gerektirenler: `power.lock`, `power.logoff`, `audio.volume`, `audio.media`, `audio.stream`, `media.nowPlaying` (`media.*`), `input.keys`, `pointer.show` (`pointer.*`), `fs.recycle`, `app.launch` (`app.*`), `window.control` (`window.*`), `clipboard.read`, `clipboard.write`, `support.call`, `support.video`, `support.add`. `app.launch` ve `window.control`'ü Faz 10 öncesi ajan ve Android, `clipboard.*`'ı Faz 11 öncesi ajan bildirmez; kumanda bildirilmeyen adı `unsupported` sayar.
- **`screen.view` / `screen.control`** ([ADR-0027](../docs/adr/0027-pc-screen-capture-and-encoding.md)): ajanın yanında `ffmpeg.exe` varsa `available`, yoksa `unsupported`. Kullanıcı oturumu gerekmez (oturum açma ekranı da yayınlanır; güvenli masaüstü kuralı §5.10). Android ajanı ikisini de `unsupported` bildirir.
- **Android ajanı yetenek adları** ([ADR-0025](../docs/adr/0025-android-control-actions.md)): `power.lock`, `android.globalAction`, `system.info`, `audio.volume`, `audio.media`, `audio.streams`, `audio.ringer`, `fs.read`, `fs.write`, `fs.recycle`, `screen.view`, `screen.record` (6.2.0, §5.10), `screen.control` (Faz 6, [ADR-0030](../docs/adr/0030-android-screen-streaming-and-control.md)), `clipboard.read` (her zaman `unsupported`), `clipboard.write` (Faz 11), `notification.read` (Faz 12), `call.incoming` (2.3.0, §5.17), `camera.stream` (2.4.0, §5.16), `netguard` ve `alerts.watch` (5.7.3, §5.24 ve §13; Güvenlik ağı motoru kuruluysa). `gamepad.control` bildirilmez. `fs.recycle` her zaman `unsupported`; `screen.view` her zaman `available` (onay yayın anında istenir); `screen.control` erişilebilirlik hizmetine bağlıdır; diğer `power.*` ve `process.*` `unsupported`. `power.lock` ve `android.globalAction` erişilebilirlik hizmetine, `fs.*` "tüm dosyalara erişim"e bağlıdır (yoksa `no_permission`).
- **Misafir bağlantısında** (6.3.0) sonuçta `guest: true` vardır, `screen.view` dışındaki her yetenek `unsupported`, `session.user` `null`.
- `session.user`: konsol oturumundaki kullanıcı adı, oturum yoksa `null`. Android'de `session` her zaman `{active: true, user: null}`.
- `permissions` (yalnız Android): `{accessibility, allFiles, notificationPolicy, batteryOptimization, notifications}`; her biri `"granted"` | `"denied"`. `batteryOptimization: "granted"` = pil optimizasyonundan muaf. Windows ajanı bu alanı göndermez.
- Bu bölümdeki ve §5.4–5.8'deki metotlar yalnız **eşleşmiş** bağlantıda kullanılabilir; aksi `unauthorized`.

### 5.3 `admin.*` (yalnız `ws://127.0.0.1:47801/admin`)

Bağlantı yükseltmesinde `Authorization: Bearer <admin token>` zorunludur; yoksa/yanlışsa HTTP 401. Admin token `%ProgramData%\RemoteControl\admin.token` dosyasındadır ([ADR-0019](../docs/adr/0019-local-admin-channel.md)). Bu kanalda `hello` gerekmez.

3.0.0'dan başlayarak `admin.pairing.start`, `admin.settings.set`, `admin.devices.revoke`, `admin.automations.save` ve `admin.automations.remove` **o bağlantıda** Yönetici Modu ister (§5.18); yoksa `permission_denied`, `data: {reason: "admin_required"}`.

| Metot | `params` | `result` |
|---|---|---|
| `admin.pairing.start` | `{guestMinutes?: 5–1440}` | `{code, qrUri, expiresAt}` (`expiresAt` RFC 3339, UTC). `guestMinutes` (6.3.0): kod misafir içindir; sıkı modda `unavailable`, `data: {reason: "strict"}` |
| `admin.pairing.cancel` | `{}` | `{}` |
| `admin.pairing.decide` | `{approve: bool}` | `{}` |
| `admin.devices.list` | `{}` | `{devices: [{clientId, name, platform, pairedAt, lastSeenAt, guestUntil?}]}` |
| `admin.devices.revoke` | `{clientId}` | `{}` — açık bağlantıları da kapatılır |
| `admin.settings.get` | `{}` | `{elevationMethod, allowHiddenIndicator, allowSas, allowClipboard, allowAudio, allowBluetooth, elevationIdleMinutes, language, deviceId, port, appVersion}` — `deviceId` bu ajanın kimliği, `port` dinlenen dış kanal portu, `appVersion` ajanın sürümüdür (üçü de salt okunur; `port` ve `appVersion` 0.9.0 öncesinde yoktur) |
| `admin.settings.set` | `{elevationMethod?: "password"\|"prompt", allowHiddenIndicator?: bool, allowSas?: bool, allowClipboard?: bool, allowAudio?: bool, allowBluetooth?: bool, strictMode?: bool, elevationIdleMinutes?: 5\|10\|15\|30\|60}` (en az biri) | `admin.settings.get` ile aynı — `config.json`'a kaydedilir; geçersiz değer ya da boş istek → `invalid_params`. `allowHiddenIndicator` varsayılan `false` (ADR-0029); `allowAudio` varsayılan `false` (ADR-0047); `allowBluetooth` varsayılan `true` (ADR-0042), kapatınca Bluetooth bağlantıları kesilir; `allowClipboard` varsayılan `true` (ADR-0038), değişince eşleşmiş bağlantılara `device.capabilitiesChanged` gider |
| `admin.language.set` | `{language: "tr"\|"en"}` | `admin.settings.get` ile aynı (5.12.0, [ADR-0093](../docs/adr/0093-english-interface.md)) — ajanın bu bilgisayarda gösterdiği yazıların dili; Yönetici Modu istemez, uzaktan yoktur. Bilinmeyen dil → `invalid_params` |

| `admin.automations.list` | `{}` | `{rules: [kural], presence: {<clientId>: "present"\|"away"\|"seen"\|"unknown"}, battery, shutdownAt?}` (1.14.0, [ADR-0055](../docs/adr/0055-automations.md)) |
| `admin.power.cancel` | `{}` | `{cancelled}` — bekleyen kapatma ya da yeniden başlatma (1.14.1) |
| `admin.automations.save` | `{rule: kural}` | `admin.automations.list` ile aynı — `id` boşsa ekler, doluysa değiştirir; geçersiz kural ya da 20 sınırı → `invalid_params` |
| `admin.automations.history` | `{}` | `{entries: [{at, trigger, action, error?}]}` — son 100 çalışma, en yenisi başta; `error`: `no_session` \| `failed` (1.14.2) |
| `admin.automations.remove` | `{id}` | `admin.automations.list` ile aynı |

- **Kural:** `{id, enabled, trigger: {kind, …}, action}`. `kind: "left"` `{clientId, minutes: 2–120}` → `lock` \| `sleep` \| `mute`; `kind: "arrived"` `{clientId}` → `unmute` \| `mute`; `kind: "time"` `{time: "SS:DD", days: [1–7]}` (1 pazartesi, PC'nin yerel saati) → `lock` \| `sleep` \| `shutdown` \| `mute` \| `unmute`; `kind: "battery"` `{percent: 5–50}` → `sleep` \| `shutdown` (son ikisi 1.14.1). Kumanda tanımadığı kuralı göstermez.

| Olay | `data` |
|---|---|
| `admin.clipboard.changed` | `{kind: "text"\|"image"}` — bu PC'de metin ya da görsel kopyalandı; masaüstü uygulaması kendi panosunu okuyup cihazlara yollar (ADR-0043) |
| `admin.pairing.sasPending` | `{sas, clientName, platform, guest: bool}` (`guest` 6.3.0) |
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
| `process.watch` | `{pid?, name?, on?: bool}` | `{pids: [..]}` — bu kumandanın izledikleri (1.9.1) |

- `cpuPercent`: önceki listeye göre, tüm çekirdeklerin toplamına oranla (0–100).
- Sonlandırılamayanlar → `permission_denied`: PID 0 ve 4, Windows'un kritik işaretli işlemleri, ajanın kendi süreçleri, işletim sisteminin erişimi reddettiği işlemler. Bulunamayan PID → `invalid_params`.
- `name` (isteğe bağlı, ≤ 260): kumandanın listede gördüğü ad. Verilirse ve PID'nin şu anki adı farklıysa (büyük/küçük harf duyarsız) ajan sonlandırmaz → `invalid_params` ("İşlem değişti; listeyi yenileyin"). Kumandanın listesi eskiyken PID başka bir işleme geçmiş olabilir; `name` göndermeyen eski kumandalar için davranış aynıdır.

- `process.watch`: `pid` verilirse `on` ile bitişinin izlenmesi açılır/kapanır, verilmezse yalnız liste döner. İşlem bitince izleyen kumandaya `/alerts` üzerinden `job` uyarısı gider (§13). Kumanda başına en çok 20 (fazlası `unavailable`); ajan yeniden başlayınca izleme düşer. Yetenek `process.watch`.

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

### 5.7a `input.keys` (Windows, 1.5.1)

| Metot | `params` | `result` |
|---|---|---|
| `input.keys` | `{keys: [<W3C KeyboardEvent.code>]}` | `{}` |

- 1–4 farklı tuş; sırayla basılır, ters sırayla bırakılır (`["ControlLeft","KeyC"]`). Tanınmayan, yinelenen ya da fazla tuş → `invalid_params`. Metin gönderilemez.
- Oturum yardımcısında çalışır (oturum yoksa `unavailable`), öndeki pencereye gider. Yönetici olarak çalışan pencereye Windows iletmez ve bunu bildirmez; Ctrl+Alt+Delete gönderilemez.
- Ajan günlüğüne yalnız gönderildiği yazılır, hangi tuşlar olduğu yazılmaz.

### 5.7d `media.*` (çalan medya, Windows, 2.2.0)

[ADR-0059](../docs/adr/0059-now-playing-card.md). `media.nowPlaying` yeteneği; açık oturum gerekir. Windows'un etkin medya oturumudur; olay yoktur, kumanda kart görünürken 2 saniyede bir sorar.

| Metot | `params` | `result` |
|---|---|---|
| `media.get` | `{}` | `{active: false}` ya da `{active: true, title?, artist?, album?, status, positionMs, durationMs, controls, art?}` |
| `media.control` | `{action: "play"\|"pause"\|"next"\|"previous"\|"seek", positionMs?}` | `{}` |
| `media.art` | `{id}` | `{id, data: "<base64 JPEG>"}` |

- `status`: `playing` | `paused` | `stopped`. `controls`: `{play, pause, next, previous, seek}`, oynatıcının o an kabul ettikleri. Metin alanları en çok 300 karakter.
- `positionMs` yanıt anındaki konumdur. `durationMs: 0` süre bilinmiyor demektir; sarma da kapalıdır.
- `art`: kapağın içeriğinden türeyen kimlik; kapak yoksa alan yoktur. `media.art` en çok 400 piksel ve 256 KiB; kimlik eskidiyse `not_found`. Bluetooth'ta `media.art` → `transport_unsupported`.
- `media.control`: medya yoksa `not_found`, oynatıcı reddederse `unavailable`, `seek` için `positionMs` yoksa ya da eksiyse `invalid_params`.
- Parça bilgisi günlüğe yazılmaz ve diske kaydedilmez.

### 5.7c `input.send` (fare ve klavye, Windows, 1.15.0)

[ADR-0056](../docs/adr/0056-remote-mouse-and-keyboard.md). `input.send` yeteneği; açık oturum gerekir.

| Metot | Parametre | Sonuç |
|---|---|---|
| `input.send` | `{events: [<§10 olayı>]}`, en çok 64 | `{}` |

- §10'daki `button`, `wheel`, `key`, `text`, `releaseAll` ve göreli `{t: "moveBy", dx, dy}` (tamsayı piksel; Windows fare hızı uygulanır). `move` kabul edilmez. Bir olay geçersizse hiçbiri uygulanmaz → `invalid_params`.
- Kumanda bir istek bitmeden ötekini göndermez; sıra böyle korunur.
- Basılı tuş ya da düğme varken 3 sn istek gelmezse ya da bağlantı kapanırsa hepsi bırakılır. Boş `events` haber vermeye yeter.
- Windows girişi reddederse (kilit ekranı, yönetici onayı) → `unavailable`, `data: {reason: "input_blocked"}`. Yönetici olarak çalışan pencere girişi sessizce atar.
- Ajan günlüğüne bağlantı başına bir kez kullanıldığı yazılır; olaylar yazılmaz.

### 5.7b `pointer.*` (sunum işaretçisi, Windows, 1.7.1)

[ADR-0048](../docs/adr/0048-presentation-remote.md). `pointer.show` yeteneği; açık oturum gerekir.

| Metot | Parametre | Sonuç |
|---|---|---|
| `pointer.move` | `{x, y}` 0–1 (dışı sıkıştırılır) | `{}` — kırmızı nokta sunumun göründüğü ekranda o yerde görünür: PowerPoint gösteri penceresi varsa onun, yoksa öndeki pencerenin ekranı. Fare imleci oynamaz |
| `pointer.hide` | `{}` | `{}` |

2 saniye hareket gelmezse nokta kendiliğinden gizlenir.

### 5.9 `android.*` (Android)

| Metot | `params` | `result` |
|---|---|---|
| `android.globalAction` | `{action}` | `{}` |
| `android.ring` | `{on?}` | `{ringing}` |

- `action`: `back` | `home` | `recents` | `notifications` | `quickSettings` | `powerDialog` | `lockScreen` (erişilebilirlik `performGlobalAction`). Bilinmeyen değer → `invalid_params`.
- Erişilebilirlik hizmeti etkin değil → `permission_denied`, `data: {reason: "accessibility"}`.
- `android.ring` (1.13.0, [ADR-0054](../docs/adr/0054-find-my-phone.md)): "Telefonumu bul". `on` yoksa yalnız durum. Telefondaki anahtar kapalıysa `permission_denied`, `data: {reason: "find_not_allowed"}`; yetenek `android.ring`.
- Windows ajanında bu metotlar yoktur → `unknown_method`.


### 5.8 `fs.*` (dosyalar)

[ADR-0022](../docs/adr/0022-file-transfer-protocol.md), [ADR-0023](../docs/adr/0023-file-system-access-scope.md). Akış (indirme/yükleme) WebSocket'te değil, §9'daki HTTPS uç noktalarındadır.

| Metot | `params` | `result` |
|---|---|---|
| `fs.roots` | `{}` | `{separator, roots: [{path, label, kind, totalBytes?, freeBytes?}]}` |
| `fs.list` | `{path, showHidden?: bool}` | `{path, entries: [Girdi], truncated: bool}` |
| `fs.search` | `{path?, query, showHidden?: bool}` | `{entries: [Girdi + path], truncated: bool}` — 2.0, yalnız Windows |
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
- **`fs.search`** (2.0.0, [ADR-0057](../docs/adr/0057-file-search-and-folder-download.md); yetenek `fs.search`): `path` altındaki öğeleri **adıyla** arar; `path` yoksa önce kullanıcının klasörü, sonra bütün yerel diskler. `query` 1–200 karakter; boşluk ve `*` ile ayrılan parçaların hepsi adda geçmelidir, büyük/küçük harf ve `İ/I/ı/i` ayrımı yoktur; parça kalmıyorsa `invalid_params`. Bağların içine girilmez, okunamayan ve yasak klasörler atlanır. En çok 500 sonuç ve 20 sn; sınır dolunca bulunanlar `truncated: true` ile döner (kumanda en az 30 sn bekler). Aynı bağlantıdan yeni arama süren aramayı `unavailable` ile bitirir.
- `fs.mkdir` / `fs.rename`: hedef varsa `conflict`; üst klasör veya kaynak yoksa `not_found`.
- **`fs.delete`:** 1–500 yol. `permanent: false` → Windows'ta oturum yardımcısı ile kullanıcının Geri Dönüşüm Kutusu'na; oturum yoksa **istek bütünüyle** `unavailable` (`data: {reason: "no_session"}`) — ajan kendiliğinden kalıcı silmez. `permanent: true` → kalıcı silme; klasörler içeriğiyle, ama bağların **içine inilmez** (yalnız bağ silinir). Yol başına sonuç: `ok: true` veya `ok: false` + `code` (`not_found`, `permission_denied`, `invalid_params`, `unavailable`, `internal`).
- **Android'de Geri Dönüşüm yok:** `permanent: false` → **istek bütünüyle** `unavailable`, `data: {reason: "no_recycle"}`; hiçbir şey silinmez. Kumanda `fs.recycle` yeteneği `unsupported` ise yalnız iki adımlı onaylı kalıcı silmeyi sunar. Silinen/eklenen dosyalar için medya taraması yapılır.

### 5.10 `screen.*` (ekran yayını: Windows ve Android)

[ADR-0010](../docs/adr/0010-webrtc-for-screen-and-input.md), [ADR-0027](../docs/adr/0027-pc-screen-capture-and-encoding.md), [ADR-0028](../docs/adr/0028-secure-desktop-and-uipi.md). Yalnız **eşleşmiş** bağlantı; aksi `unauthorized`. Görüntü ve giriş WebRTC ile akar; WebSocket yalnız sinyalleşmeyi taşır.

| Metot | `params` | `result` |
|---|---|---|
| `screen.monitors` | `{}` | `{monitors: [{index, name, x, y, width, height, primary}]}` |
| `screen.start` | `{monitor: int, quality: "low"\|"medium"\|"high", hideIndicator?: bool}` | `{sdp, encoder, width, height, fps}` |
| `screen.answer` | `{sdp}` | `{}` |
| `screen.configure` | `{monitor?, quality?}` | `{encoder, width, height}` |
| `screen.elevate` | `{password?: string}` | `{}` |
| `screen.sendSas` | `{}` | `{}` — yalnız Windows: PC'ye Ctrl+Alt+Del gönderir (aşağıda) |
| `screen.record` | `{active: bool}` | `{}` — izleyen yayını kaydeder (6.2.0, aşağıda) |
| `screen.stop` | `{}` | `{}` |

| Olay | `data` |
|---|---|
| `screen.stopped` | `{reason}` — `client` (kumanda durdurdu), `connection` (kontrol bağlantısı kapandı), `ice` (WebRTC koptu), `session_change` (konsol oturumu değişti), `helper_exit` (ekran yardımcısı çıktı), `projection_revoked` (Android: ekran paylaşımı telefonda ya da sistemce durduruldu), `guest_expired` (6.3.0: misafirin süresi doldu), `error` |
| `screen.desktopChanged` | `{secure: bool}` — giriş masaüstü değişti (UAC sorusu, kilit ekranı, Ctrl+Alt+Del) |
| `screen.elevationRequired` | `{reason: "secure_desktop"\|"elevated_window"\|"admin_session", method: "password"\|"prompt"}` |
| `screen.elevated` | `{}` — yönetici kontrolü onaylandı |
| `screen.consentPending` | `{auto: bool}` — Android: telefonda ekran kaydı onayı bekleniyor; `auto` otomatik onay deneniyor (ADR-0031) |
| `screen.resized` | `{width, height}` — Android: telefon döndü, yayın boyutu değişti |

- **Monitörler:** `index` FFmpeg `ddagrab` `output_idx` ile aynıdır (ilk ekran kartının çıkışları). `x, y, width, height` sanal masaüstü pikseli; birincilin solundaki monitörde `x` negatiftir.
- **Başlatma:** ajan WebRTC teklifini (offer) verir. Trickle yoktur: aday toplama bitince (en çok 2 sn) SDP adaylarla birlikte tek seferde gönderilir; kumanda da cevabını (answer) toplama bitince `screen.answer` ile gönderir. Yalnız UDP4 yerel adaylar; STUN/TURN yok. Video tek H.264 izi (`profile-level-id=42e01f`, `packetization-mode=1`), 30 fps, her saniye bir anahtar kare, B-kare yok. Giriş için `input` adlı sıralı, güvenilir DataChannel (§10).
- **Kalite:** `low` 2, `medium` 4, `high` 8 Mbit/sn (varsayılan `medium`). Çözünürlük monitörün kendisi. `encoder`: seçilen FFmpeg kodlayıcısı (`h264_nvenc`, `h264_qsv`, `h264_amf`, `h264_mf`). Yakalama henüz başlamadıysa (PC kilitli / UAC / oturum açma ekranı onaysız, ekran kapalı) `encoder` boş dizedir: yayın kurulur, görüntü onaydan ya da ekran açılınca gelir. Hiçbir kodlayıcı açılamazsa `internal`.
- **Tek yayın:** aynı anda en fazla bir yayın; ikinci `screen.start` → `unavailable`, `data: {reason: "busy"}`. FFmpeg yoksa `unavailable`, `data: {reason: "unsupported"}`. Hiçbir kodlayıcı açılmazsa `internal`.
- **`screen.answer`:** çözülemeyen SDP → `invalid_params`. Yayın yoksa `screen.answer`, `screen.configure`, `screen.stop` → `unavailable`, `data: {reason: "not_streaming"}`.
- **Bitiş:** ICE `disconnected` 10 sn sürerse ya da `failed`/`closed` olursa, yayını açan bağlantı kapanırsa, konsol oturumu değişirse yayın durur ve sahibine (bağlantı açıksa) `screen.stopped` gönderilir. Yayın biterken basılı tuş ve düğmeler PC'de bırakılır.
- **Android ([ADR-0030](../docs/adr/0030-android-screen-streaming-and-control.md), [ADR-0031](../docs/adr/0031-android-auto-consent.md)):** metotlar ve WebRTC kuralları aynıdır; farklar:
  - `screen.monitors` tek ekran döner: `{index: 0, name: "Telefon ekranı", x: 0, y: 0, width, height, primary: true}` (o anki yönde). `screen.start.monitor` ya da `screen.configure.monitor` 0 değilse `invalid_params`.
  - **Onay:** projeksiyon yoksa `screen.start` önce telefonda ekran kaydı onayı ister ve sahibine `screen.consentPending {auto}` gönderir. Onay en çok 60 sn beklenir; reddedilirse `permission_denied`, `data: {reason: "consent_denied"}`, süre dolarsa `{reason: "consent_timeout"}`. Projeksiyon "Ekran paylaşımını açık tut" ile sürüyorsa onay istenmez. Otomatik onay yalnız telefonda izin açık, erişilebilirlik bağlı ve ajanın isteğinden sonraki 10 sn içinde.
  - **"Açık tut" ([ADR-0013](../docs/adr/0013-android-screen-sharing-consent-mode.md)):** açıksa yayın bitince WebRTC kapanır ama projeksiyon sürer; kapalıysa projeksiyon da durur. Projeksiyon telefonda ya da sistemce durdurulursa yayın `screen.stopped {reason: "projection_revoked"}` ile biter; sonraki yayın yeniden onay ister.
  - **Uyandırma:** `screen.start` başında ekran uyandırılır ve yayın boyunca açık tutulur; yayın bitince bırakılır. Kilit ekranı yayında görünür; ajan PIN saklamaz, girmez.
  - **Kalite:** uzun kenar `low` 1280, `medium` 1920, `high` doğal piksel (büyütme yok, çift sayıya yuvarlanır); bit hızı PC ile aynı. 30 fps. `encoder`: `h264_hw` (donanım H.264) ya da `vp8_sw` (donanım H.264 yoksa; video izi VP8).
  - **Döndürme:** telefon dönünce yayın boyutu değişir ve sahibine `screen.resized {width, height}` gönderilir.
  - `screen.start {hideIndicator: true}` → `permission_denied`, `data: {reason: "indicator_not_allowed"}`. `screen.elevate` → `unknown_method`.
- **Yönetici olarak bağlanma (ADR-0029):** `screen.start {hideIndicator: true}`. PC'de `allowHiddenIndicator` kapalıysa → `permission_denied`, `data: {reason: "indicator_not_allowed"}` (yayın kurulmaz). Açıksa yayın normal kurulur, "ekran izleniyor" göstergesi açılır ve ajan hemen `screen.elevationRequired {reason: "admin_session"}` gönderir. `screen.elevate` başarılı olunca gösterge kapanır (ajan günlüğüne yazılır); onay yoksa ya da reddedilirse gösterge açık kalır.
- **Yönetici kontrolü (ADR-0028):** onay yalnız gerektiğinde istenir — güvenli masaüstü (UAC sorusu, kilit ekranı) ya da yükseltilmiş (yönetici) ön plan penceresi. Onaysızken güvenli masaüstü görüntüsü gönderilmez ve yükseltilmiş pencereye giriş uygulanmaz; ajan `screen.elevationRequired` gönderir. 3.0.0'dan başlayarak onay kumandanın Yönetici Modu'dur (§5.18): önceden açıksa sorulmaz ve hemen `screen.elevated` gider; süresi dolunca yayın sürer, yönetici denetimi kapanır, gizlenen gösterge geri gelir ve gerekince `screen.elevationRequired` yeniden gelir. Önceki ajanda onay o yayın boyunca geçerlidir.
  - Yöntem PC'de önceden seçilir (`admin.settings`, varsayılan `password`) ve olayda `method` olarak bildirilir.
  - `password`: `screen.elevate {password}` — etkin oturum kullanıcısının Windows parolası. Parola saklanmaz ve günlüğe yazılmaz. 5 hatalı denemede cihaz 5 dakika kilitlenir (3.0.0 öncesi: o yayın).
  - `prompt`: `screen.elevate {}` — PC ekranında 60 sn'lik "İzin ver / Reddet" sorusu; yanıt kullanıcı karar verene kadar bekletilir.
- **Kayıt (6.2.0, [ADR-0096](../docs/adr/0096-screen-recording.md)):** `screen.record {active: true}` yalnız yayının sahibinden. Ajan önce izlenen ekranda "kaydediliyor" yazar; yazamazsa `unavailable`, `data: {reason: "no_indicator"}` ve kayıt açılmaz. Kayıt sürerken gösterge `hideIndicator` ile de gizlenmez. Telefonda donanım H.264 yoksa `{reason: "unsupported"}`. Sonra ajan sıralı, güvenilir `record` DataChannel'ını açar; `active: false` ya da yayının bitmesi onu kapatır.
  - Kanal mesajı (ikili): 1 bayt bayrak (`1` karenin ilk parçası, `2` son parçası, `4` anahtar kare), 4 bayt büyük uçlu milisaniye (ilk kareden beri), ardından en çok 32 KiB Annex-B baytı. İlk kare anahtar karedir ve SPS/PPS taşır.
  - İzleyen yetişemezse ajan kare atlar ve sonraki anahtar kareden sürer; zaman damgası gerçek süreyi gösterir.
- **Ctrl+Alt+Del ([ADR-0035](../docs/adr/0035-pc-to-pc-keyboard-capture-and-pointer.md)):** `screen.sendSas` yalnız yayını açan kumandadan ve PC'de `allowSas` açıkken çalışır (varsayılan kapalı; yalnız `admin.settings` ile değişir). Güvenli masaüstü açıldığı için ardından yönetici kontrolü kuralları geçerlidir. 0.8.0 öncesi ajan ve Android → `unknown_method`.

| Durum | Hata |
|---|---|
| PC'de Ctrl+Alt+Del izni kapalı | `permission_denied`, `data: {reason: "sas_not_allowed"}` |
| Yanlış parola | `permission_denied`, `data: {reason: "bad_password", remainingAttempts: n}` |
| PC'de reddedildi / 60 sn'de yanıt yok | `permission_denied`, `data: {reason: "rejected"}` / `{reason: "timeout"}` |
| Android: telefonda onay reddedildi / 60 sn'de verilmedi | `permission_denied`, `data: {reason: "consent_denied"}` / `{reason: "consent_timeout"}` |
| Kilitli | `unavailable`, `data: {reason: "locked_out", retryAfter: <sn>}` |
| `prompt` yönteminde kullanıcı oturumu yok | `unavailable`, `data: {reason: "no_session"}` |
| Yayın yok | `unavailable`, `data: {reason: "not_streaming"}` |
| `password` yönteminde parola yok | `invalid_params` |

### 5.11 `app.*` (yüklü uygulama ve oyunlar, Windows)

[ADR-0037](../docs/adr/0037-apps-menu.md). Oturum gerekir; yoksa `unavailable`.

| Metot | `params` | `result` |
|---|---|---|
| `app.list` | `{refresh?: bool}` | `{ready: bool, apps: [{id, name, source}]}` — `source`: `start` (Başlat menüsü, Store), `steam`, `epic` |
| `app.icons` | `{ids: [..]}` (1–24) | `{icons: {<id>: <PNG, base64> \| null}}` |
| `app.launch` | `{id}` | `{}` — açma isteği Windows'a verildi; uygulamanın açıldığı anlamına gelmez |

- **Liste:** ajan arka planda tarar. `ready: false`: tarama sürüyor, `apps` varsa önceki listedir; kumanda ~1 sn sonra yeniden sorar. `refresh: true` ya da liste 5 dakikadan eskiyse yeni tarama başlar. En çok 2000 uygulama; yanıt ~900 KiB'ı aşacaksa kalanlar yazılmaz. Sıra ada göredir ve dile özgü değildir; kumanda kendisi sıralar.
- **`id`** opaktır (en çok 512 karakter) ve yalnız listeden alınır. Kumanda yol, komut ya da argüman gönderemez: listede olmayan `id` → `invalid_params`.
- **Simgeler:** 48×48 PNG. `null`: simge yok. Yanıtta hiç olmayan `id`: süre ya da boyut (512 KiB) yetmedi, sonra yeniden istenebilir.
- **`app.launch`:** uygulama oturumdaki kullanıcının normal hakkıyla açılır. Yönetici onayı gerekiyorsa soru PC'de çıkar. Windows açmayı reddederse `permission_denied`, başka hatada `unavailable`. Liste henüz hazır değilse `unavailable`.

### 5.12 `window.*` (açık pencereler, Windows)

| Metot | `params` | `result` |
|---|---|---|
| `window.list` | `{}` | `{windows: [{id, title, app, appId?, active, minimized}]}` — en son kullanılan başta, en çok 200 |
| `window.activate` | `{id}` | `{}` — pencere öne geldi |
| `window.close` | `{id}` | `{}` — kapatma istendi; pencere açık kalabilir (ör. "kaydedilsin mi?") |

- Görev çubuğunda görünecek pencereler listelenir; başka sanal masaüstündekiler yazılmaz. `app`: programın adı; `appId`: varsa `app.list`'teki `id` (simge için). `title` ve `app` en çok 260 karakter.
- **`id`** pencereye ve onu açan işleme bağlıdır. Pencere kapanmış ya da tutamacı başka pencereye geçmişse → `invalid_params`.
- Pencere açık bir soru gösteriyorsa (ör. "kaydedilsin mi?") `window.activate` soruyu öne getirir; `window.close` ikinci kez kapatma istemez, yalnız soruyu öne getirir.
- Yönetici olarak çalışan pencere listelenir; Windows işlemi reddederse `permission_denied`, `data: {reason: "elevated_window"}`. Windows pencereyi başka nedenle öne getirmediyse `unavailable`, `data: {reason: "not_foreground"}`.

### 5.13 `clipboard.*` (pano metni)

[ADR-0038](../docs/adr/0038-clipboard-sharing.md), [ADR-0043](../docs/adr/0043-automatic-clipboard-sync.md). Yalnız düz metin; kumanda panoları kendiliğinden eşitler. Android ajanı yalnız `clipboard.set` destekler (sistem arka planda pano okutmaz); `clipboard.get` → `unavailable`, `data: {reason: "unsupported"}`.

| Metot | `params` | `result` |
|---|---|---|
| `clipboard.get` | `{allowSensitive?: bool}` | `{text, sensitive: bool}` · panoda metin yoksa `{empty: true}` · içerik hassas işaretliyse ve `allowSensitive` `true` değilse `{sensitive: true}` (metinsiz) |
| `clipboard.set` | `{text, sensitive?: bool}` | `{}` |
| `clipboard.watch` | `{}` | `{id, ageMs}` — bu cihazda en son kopyalanan metnin kimliği ve yaşı; bilinmiyorsa `{}`. Bu bağlantıya `clipboard.changed` olaylarını açar. Yalnız Windows ajanı; önceki sürümler ve Android `unknown_method` verir |

- **Görsel** ([ADR-0053](../docs/adr/0053-clipboard-images.md), 1.12.0): `clipboard.image` `{offset, id?}` → `{id, size, data}`; `data` base64, en çok 512 KiB. İlk istek `offset: 0`, sonrakiler dönen `id` ve alınan bayt sayısıyla. Görsel yoksa `{empty: true}`, gizli işaretliyse `{sensitive: true}`; araya yeni kopyalama girdiyse `conflict`, `data: {reason: "changed"}`. Biçim PNG, en çok 16 MiB. Yetenek `clipboard.imageRead` (Windows).
- `clipboard.setImage` `{id, offset, size, data}` → `{}`: PNG ya da JPEG parçaları sırayla; son parçada panoya yazılır. `id` aktarım başına rastgeledir; sıra bozulursa `invalid_params`. Türü tanınmayan görsel `unavailable`, `data: {reason: "unsupported"}`. Yetenek `clipboard.imageWrite` (Android; Windows 1.12.1).
- **`text`:** 1–131 072 bayt UTF-8; satır sonu `\n`; NUL içeremez. Aykırıysa `invalid_params`. Windows ajanı panoya `\r\n` ile yazar, okurken `\n`'e çevirir.
- **`sensitive`:** kaynak uygulama içeriği parola gibi işaretlemiş. Yazarken hedefte de işaretlenir (Windows pano geçmişi ve bulut panosu, Android önizlemesi).
- **Olay `clipboard.changed` `{id, kind}`:** cihazda metin (`"text"`) ya da görsel (`"image"`, 1.12.0) kopyalandı; `kind` yoksa metindir. `clipboard.watch` yanıtı da `kind` taşır. Metni taşımaz; kumanda `clipboard.get` ile ister. Uzaktan yazılan metin (Windows'ta `RemoteControlClipboard` biçimi) olay üretmez. "Pano paylaşımı" kapalıyken gönderilmez.
- Pano metni hiçbir günlüğe ve hata iletisine yazılmaz.

| Durum | Hata |
|---|---|
| Yönetilen cihazda "Pano paylaşımı" kapalı | `permission_denied`, `data: {reason: "clipboard_not_allowed"}` |
| PC panosundaki metin sınırı aşıyor | `unavailable`, `data: {reason: "too_large"}` |
| Pano ~1 sn boyunca başka programda açık | `unavailable`, `data: {reason: "busy"}` |
| Kullanıcı oturumu yok | `unavailable` |
| İşletim sistemi panoya erişimi reddetti | `unavailable` (`data` yok) |

### 5.14 `notification.*` (telefon bildirimleri, Android)

[ADR-0039](../docs/adr/0039-notification-mirroring.md). Yalnız Android ajanı; Windows ajanı `unknown_method` döner. Yetenek `notification.read`: telefonda **Bildirim paylaşımı** açık ve Android bildirim erişimi verilmişse `available`, değilse `no_permission`.

| Metot | `params` | `result` |
|---|---|---|
| `notification.subscribe` | `{on: bool}` | `{}` — olaylar bu bağlantıya açılır/kapanır |
| `notification.list` | `{}` | `{items: [Bildirim]}` — yeniden eskiye, en çok 100; yanıt 900 KiB'ı aşarsa eskiler düşer |
| `notification.dismiss` | `{key}` | `{}` — telefonda da kapatır; bildirim artık yoksa da `{}` |
| `notification.action` | `{key, title, index, label, text?}` | `{}` — bildirimin düğmesine basar, `text` yanıttır (1.10.0) |
| `notification.icons` | `{packages: [..]}` (1–24) | `{icons: {<paket>: base64 PNG \| null}}` — yalnız listedeki bildirimlerin uygulamaları; diğerleri `null` |

| Olay (yalnız abone bağlantıya) | `data` |
|---|---|
| `notification.posted` | `Bildirim` — aynı `key` güncellemedir |
| `notification.removed` | `{key}` |

- **`Bildirim`:** `{key, package, app, title, text, time, silent, clearable}`. `app` ≤ 256, `title` ≤ 1024, `text` ≤ 4096 bayt UTF-8 (aşan "…" ile kesilir; `title` ve `text` boş olabilir). `time` RFC 3339 UTC. `silent: true` → kumanda uyarı çıkarmaz.
- **Düğmeler** ([ADR-0051](../docs/adr/0051-notification-reply.md)): telefonda **Bilgisayardan yanıt** açıksa `Bildirim` ayrıca `actions: [{index, label, reply: bool}]` (en çok 5) taşır. `notification.action`'da `title`, `index` ve `label` kumandanın gördüğü değerlerdir; `text` (1–4000 karakter) yalnız ve mutlaka `reply: true` düğmesinde verilir.
- **Gönderilmeyenler:** gizli (`VISIBILITY_SECRET`), süren (ön plan servisi, müzik, ilerleme), grup özeti, ajanın kendi bildirimi ve telefonda kapatılmış uygulamalarınki.
- **Abonelik** bağlantı kapanınca, eşleştirme iptal edilince ve paylaşım kapatılınca biter; paylaşım kapanınca açık bildirimler için `notification.removed` gelir. Kumanda `device.capabilitiesChanged` ile `available` görünce yeniden abone olur.
- Aynı `key` için bekleyen olayın yerini yenisi alır; 256'dan çok olay birikirse ajan bağlantıyı kapatır.
- Kumanda önce abone olur, sonra listeyi ister; liste beklenirken gelen olay listedekinden günceldir.
- Bildirim içeriği hiçbir günlüğe, hata iletisine ve diske yazılmaz.

| Durum | Hata |
|---|---|
| Telefonda "Bildirim paylaşımı" kapalı | `permission_denied`, `data: {reason: "notifications_not_allowed"}` |
| Android bildirim erişimi verilmemiş | `permission_denied`, `data: {reason: "notification_access"}` |
| Bilgisayardan yanıt kapalı | `permission_denied`, `data: {reason: "actions_not_allowed"}` |
| Bildirim ya da düğme değişmiş/kapanmış | `conflict`, `data: {reason: "changed"}` |
| Düğme telefon kilitliyken çalışmaz | `unavailable`, `data: {reason: "locked"}` |
| Bildirim kapatılamaz (`clearable: false`) | `unavailable`, `data: {reason: "not_clearable"}` |

### 5.15 `gamepad.*` (oyun kolu, Windows)

[ADR-0040](../docs/adr/0040-gamepad.md). Yalnız **eşleşmiş** bağlantı. PC'ye sanal bir Xbox 360 kolu takılır; kol durumu ve titreşim görüntüsüz bir WebRTC bağlantısının `gamepad` DataChannel'ından akar (§11).

| Metot | `params` | `result` |
|---|---|---|
| `gamepad.status` | `{}` | `{driver: "ready"\|"missing"\|"error", backend: "viiper"\|"vigem"\|null, problem: "exposed"\|"no_session"\|"failed"\|null, inUse, max}` |
| `gamepad.start` | `{}` | `{gamepadId, player: 1–4 \| null, sdp}`; sürücü oyuncu numarasını söylemiyorsa `player` `null` |
| `gamepad.answer` | `{gamepadId, sdp}` | `{}` |
| `gamepad.stop` | `{gamepadId}` | `{}` |

| Olay | `data` |
|---|---|
| `gamepad.stopped` | `{gamepadId, reason}` — `client`, `replaced` (aynı kumanda yeni kol açtı), `ice` (WebRTC koptu ya da 15 sn'de kurulmadı), `driver` (sürücü yanıt vermedi), `error` (ajan duruyor). Yalnız kolu açan bağlantıya gider |

- **Sinyalleşme** `screen.*` ile aynıdır: teklifi ajan verir, trickle yoktur, yalnız UDP4 yerel adaylar. `gamepad.start` kolun Windows'a takılmasını bekler; kumanda en az 60 sn bekler.
- **Sayı:** kumanda (`clientId`) başına bir kol, toplam dört. `inUse` soranın kendi kolunu saymaz. Aynı kumandanın yeni `gamepad.start` isteği önceki kolunu kapatır.
- **Bitiş:** `gamepad.stop`, bağlantının kapanması, eşleştirmenin iptali ya da WebRTC kopması kolu PC'den çıkarır.
- **`problem`:** `exposed` VIIPER sunucusu ağdan ulaşılabiliyor (kullanılmaz), `no_session` PC'de oturum açık değil (VIIPER kullanıcı oturumunda çalışır), `failed` sürücü çalışmıyor.

| Durum | Hata |
|---|---|
| Sürücü kurulu değil | `unavailable`, `data: {reason: "driver_missing"}` |
| Sürücü çalışmadı / ağa açık / oturum yok | `unavailable`, `data: {reason: "driver_error"}` / `{reason: "exposed"}` / `{reason: "no_session"}` |
| Dört kol dolu | `unavailable`, `data: {reason: "limit"}` |
| Bu bağlantının böyle bir kolu yok | `unavailable`, `data: {reason: "not_active"}` |
| Çözülemeyen SDP, eksik alan | `invalid_params` |

### 5.16 `camera.*` (telefonun kamerası, Android, 2.4.0)

[ADR-0061](../docs/adr/0061-phone-as-webcam.md). Yalnız **eşleşmiş** bağlantı; Bluetooth'ta `transport_unsupported`. Ajan telefondur, izleyen bilgisayardır. **Kamerayı yalnız telefondaki kullanıcı başlatır** ve görecek tek bilgisayarı seçer. Bilgisayarın telefonda izin sorduran bir isteği yoktur.

| Metot | `params` | `result` |
|---|---|---|
| `camera.start` | `{}` | `{sdp, encoder, width, height, fps, facing, resolution, rotation}` |
| `camera.answer` | `{sdp}` | `{}` |
| `camera.configure` | `{facing?, resolution?, rotation?}` | `{width, height, fps, facing, resolution, rotation}` |
| `camera.stop` | `{}` | `{}` |

| Olay | `data` |
|---|---|
| `camera.stopped` | `{reason}`: `phone` (telefonda durduruldu), `ice` (WebRTC koptu), `camera_lost` (kamerayı başka uygulama aldı ya da kamera hata verdi), `connection` (eşleşme kaldırıldı), `error` (15 sn'de bağlanamadı) |
| `camera.changed` | `camera.configure` sonucuyla aynı; ayar telefonda değişince |

- **Alanlar:** `facing` `front` \| `back`; `resolution` `720p` \| `1080p`; `rotation` `0`, `90`, `180`, `270`: telefonun duruşuna eklenen, saat yönünde elle döndürme. `width` × `height` yatay çekim boyutudur; telefon dik tutulurken kareler dik gelir (720 × 1280). Kareler her zaman düzeltilmiş gönderilir, alıcı döndürmez.
- **Yetenek `camera.stream`:** telefonda kamera yoksa `unsupported`; kamera başlatılmamışsa ya da başka bilgisayar için başlatılmışsa `no_permission`; bu bilgisayar için başlatılmışsa `available`. Değişince `device.capabilitiesChanged` gider.
- **Sinyalleşme** `screen.*` ile aynıdır: teklifi ajan verir, trickle ve STUN/TURN yoktur, yalnız UDP. Tek video izi (H.264, donanım yoksa VP8), ses ve DataChannel yoktur. Üst bit hızı 720p'de 4, 1080p'de 8 Mbit/sn; 30 kare.
- **Bitiş:** `camera.stop`, telefondaki **Durdur**, bağlantının ya da WebRTC'nin kopması (10 sn) kamerayı **tümüyle** kapatır; yeniden açmak için telefonda yine başlatmak gerekir. Başlatılıp 5 dakika kullanılmayan kamera da kapanır.

| Durum | Hata |
|---|---|
| Telefonda başlatılmadı ya da başka bilgisayar için başlatıldı | `permission_denied`, `data: {reason: "camera_not_started"}` |
| Bu bilgisayarın başka bağlantısı izliyor | `unavailable`, `data: {reason: "busy"}` |
| Kamera başka uygulamada | `unavailable`, `data: {reason: "camera_in_use"}` |
| Android kamera izni yok | `permission_denied`, `data: {reason: "camera_permission"}` |
| Kamera açılamadı ya da istenen kamera yok | `unavailable`, `data: {reason: "camera_failed"}` |
| Bu bağlantının yayını yok | `unavailable`, `data: {reason: "not_streaming"}` |
| Telefonda kamera yok | `unavailable`, `data: {reason: "unsupported"}` |
| Geçersiz alan ya da SDP | `invalid_params` |

### 5.17 `call.*` (gelen arama, Android, 2.3.0)

[ADR-0060](../docs/adr/0060-incoming-calls.md). Yalnız Android ajanı; Windows ajanı `unknown_method` döner. Bluetooth'ta da çalışır. Yetenek `call.incoming`: telefonda **Gelen aramaları paylaş** açık ve Android bildirim erişimi verilmişse `available`, değilse `no_permission`. Eski ajan bildirmez; kumanda `unsupported` sayar.

| Metot | `params` | `result` |
|---|---|---|
| `call.subscribe` | `{on: bool}` | `{calls: [Arama]}` — olaylar bu bağlantıya açılır/kapanır; `on: true` o an çalanları, `on: false` boş liste döner |
| `call.silence` | `{id}` | `{}` — telefonun zilini arama bitene kadar susturur; zaten susturulduysa da `{}` |
| `call.answer`, `call.decline` (5.10.0) | `{id}` | `{}` — istek telefona iletildi; sonucu `call.ended` bildirir ([ADR-0091](../docs/adr/0091-answer-calls-from-pc.md)) |

| Olay (yalnız abone bağlantıya) | `data` |
|---|---|
| `call.incoming` | `Arama` — aynı `id` güncellemedir (ad sonradan geldi, zil susturuldu) |
| `call.ended` | `{id}` — yanıtlandı, reddedildi ya da çalmayı bıraktı; hangisi olduğu bildirilmez |

- **`Arama`:** `{id, app, caller, time, silenced, actions?}`. `actions` (5.10.0): `"answer"` ve `"decline"`den yapılabilenler; telefonda **Bilgisayardan yanıtlama** kapalıysa ya da hiçbiri yapılamıyorsa alan yoktur. Tanınmayan değer yok sayılır. `app` ve `caller` ≤ 256 bayt UTF-8 (aşan "…" ile kesilir). `caller` telefonun gösterdiği ad ya da numaradır, boş olabilir. `time` RFC 3339 UTC. `id` ajanın ürettiği rastgele değerdir.
- **Gönderilmeyenler:** süren görüşme, giden arama, gizli (`VISIBILITY_SECRET`) bildirim ve bildirimi telefonda kapatılmış uygulamaların araması.
- **Abonelik** bağlantı kapanınca, eşleştirme iptal edilince ve paylaşım kapatılınca biter; paylaşım kapanınca çalan aramalar için `call.ended` gelir. Kumanda `device.capabilitiesChanged` ile `available` görünce yeniden abone olur.
- Yanıt beklenirken gelen olay yanıttakinden günceldir. Bağlantı kopunca kumanda aramaları kaldırır.
- 64'ten çok olay birikirse ajan bağlantıyı kapatır.
- Arayan hiçbir günlüğe, hata iletisine ve diske yazılmaz.

| Durum | Hata |
|---|---|
| Telefonda "Gelen aramaları paylaş" kapalı | `permission_denied`, `data: {reason: "calls_not_allowed"}` |
| Android bildirim erişimi verilmemiş | `permission_denied`, `data: {reason: "notification_access"}` |
| Arama artık çalmıyor | `conflict`, `data: {reason: "ended"}` |
| Telefon zili susturmaya izin vermedi | `unavailable`, `data: {reason: "not_silenced"}` |
| Telefonda "Bilgisayardan yanıtlama" kapalı | `permission_denied`, `data: {reason: "call_actions_not_allowed"}` |
| Telefon yanıtlayamadı ya da reddedemedi | `unavailable`, `data: {reason: "not_done"}` |

### 5.18 `elevation.*` (Yönetici Modu, Windows, 3.0.0)

[ADR-0063](../docs/adr/0063-admin-elevation-and-audit.md). Dış kanalda eşleşmiş bağlantı, yerel yönetim kanalında her bağlantı çağırabilir. Destek `admin.elevation` yeteneğiyle bildirilir; Android ajanı `unknown_method` döner.

| Metot | `params` | `result` |
|---|---|---|
| `elevation.status` | `{}` | durum |
| `elevation.begin` | `{password?: string, account?: string, idleMinutes?: 1–60}` | durum |
| `elevation.touch` | `{}` | durum; süre baştan başlar |
| `elevation.end` | `{}` | durum |

- **Durum:** `{active, method: "password"|"prompt", strict, accountRequired?, parentPassword?, idleSeconds?, remainingSeconds?}`; son ikisi yalnız açıkken. `strict` (3.2.0): sıkı mod açık (§5.20).
- `accountRequired` (5.0.0): bilgisayarda süre sınırı var ve oturumdaki kişi sınırsız bir Windows yöneticisi değil. `method` ne olursa olsun `account` (Windows yönetici hesabının adı) ve `password` gerekir (ADR-0068).
- `parentPassword` (5.6.1): `accountRequired` iken ebeveyn parolası da geçer; `account` gönderilmezse `password` odur (ADR-0070). Hesabın parolası yoksa `permission_denied` (`blank_password`).
- **Olay:** `elevation.changed` → durum ve `reason`: `begun`, `idle` (süre doldu), `ended`, `disconnected`, `revoked`, `user_changed`, `limited` (süre sınırı kondu). Yalnız yetkinin sahibine gider. Sıkı mod değişince her kumandaya `strict` nedeniyle kendi durumu gider.
- `idleMinutes` bilgisayardaki süreyi yalnız kısaltır.
- Süreyi yalnız `elevation.touch` ve ekran yayınındaki giriş uzatır. Kumanda `elevation.touch`'ı yalnız kullanıcı dokununca gönderir.
- Dış kanalda yetki kumandaya aittir ve bağlantı koptuktan sonra 60 sn bekler. Yerel kanalda o bağlantıya aittir ve onunla biter.
- `prompt` yönteminde bilgisayarda soru açıkken `input.send`, `input.keys` ve ekran yayınındaki giriş uygulanmaz; ilk ikisi `unavailable`, `data: {reason: "prompting"}` döner.
- Yönetici isteyen işlem çalışmadan önce denetim günlüğüne yazılır.

| Durum | Hata |
|---|---|
| Yönetici Modu kapalı | `permission_denied`, `{reason: "admin_required"}` |
| Yanlış parola | `permission_denied`, `{reason: "bad_password", remainingAttempts}` |
| Süre sınırı var, hesap verilmedi (5.0.0) | `permission_denied`, `{reason: "account_required"}` |
| Hesap yönetici değil ya da sınırlı (5.0.0) | `permission_denied`, `{reason: "not_admin"}` |
| Hesabın Windows parolası yok (5.6.1) | `permission_denied`, `{reason: "blank_password"}` |
| 5 yanlıştan sonra | `unavailable`, `{reason: "locked_out", retryAfter}` |
| Soru reddedildi / yanıtsız kaldı | `permission_denied`, `{reason: "rejected"}` / `{reason: "timeout"}` |
| Oturum açık değil | `unavailable`, `{reason: "no_session"}` |
| Onay zaten sürüyor | `unavailable`, `{reason: "busy"}` |
| Günlük yazılamadı | `unavailable`, `{reason: "audit_unavailable"}` |

### 5.19 `audit.*` (denetim günlüğü, Windows, 3.1.0)

[ADR-0063](../docs/adr/0063-admin-elevation-and-audit.md). İki kanalda da Yönetici Modu ister. Destek `admin.audit` yeteneğiyle bildirilir.

| Metot | `params` | `result` |
|---|---|---|
| `audit.list` | `{from?, to?, clientId?, result?, before?, limit?: 1–100}` | `{entries: [{id, at, clientId, clientName, action, result, detail?}], more, clients?: [{id, name}]}` |
| `audit.verify` | `{known?: {id, at, hash}}` | `{ok, checked, problems: [{kind, from, to}], last?: {id, at, hash}}` |

- `entries` en yeniden eskiye sıralıdır. Sonraki sayfa için `before` son satırın `id`'sidir. `limit` varsayılan 50. `to` dahil değildir. `clients` yalnız ilk sayfada gelir.
- `result`: `allowed` (işlemden önce yazılır), `denied`, `failed`. `clientId` kumandada `c:<clientId>`, bilgisayarın kendisinde `local`.
- Okumanın ilk sayfası günlüğe yazılır, sonraki sayfaları yazılmaz.
- `problems[].kind`: `changed` (satır değişmiş), `missing` (satırlar silinmiş), `rewritten` (`known` günlükte yok ya da farklı). En çok 20 sorun döner. Süresi dolan kayıtların silinmesi sorun sayılmaz.
- Kumanda, `ok` olan her doğrulamadan sonra `last`'ı saklar ve sonrakinde `known` olarak gönderir.

### 5.20 Uzaktan ayarlar ve sıkı mod (Windows, 3.2.0)

[ADR-0065](../docs/adr/0065-remote-settings-and-strict-mode.md). Destek `admin.remote` yeteneğiyle bildirilir. Metotların biçimi §5.3'teki gibidir.

| Metot (dış kanal) | Yetki |
|---|---|
| `admin.settings.get` | eşleşmiş |
| `admin.settings.set` | Yönetici Modu; yalnız `allowClipboard`, `allowBluetooth`, `elevationIdleMinutes` |
| `admin.devices.list`, `admin.devices.revoke` | Yönetici Modu |
| `admin.automations.list` / `history` / `save` / `remove` | Yönetici Modu |

- Öteki ayarlar uzaktan `permission_denied`, `data: {reason: "pc_only"}` döner; istekte izinli bir ayar da varsa hiçbiri değişmez. `admin.pairing.*` ve `admin.power.cancel` dış kanalda yoktur.
- Kumanda kendi eşleşmesini kaldırırsa önce yanıt gelir, sonra bağlantı kapanır.
- **Olaylar (iki kanal):** `admin.settings.changed` → `admin.settings.get` sonucu; `admin.devices.changed`, `admin.automations.changed` → `{}`, liste yeniden okunur.

**Sıkı mod** (`strictMode`, varsayılan kapalı, yalnız bilgisayardan değişir): açıkken dış kanaldaki her metot Yönetici Modu ister; yoksa `admin_required`. Serbest olanlar: `device.info`, `device.capabilities`, `system.info`, `power.state`, `gamepad.status`, `admin.settings.get`, `elevation.*`, `screen.stop`, `gamepad.stop`, `balance.password` (5.6.1; kendi parolasını ister).

- `/files/*` ve `/audio/*` 403 ve `{code: "permission_denied", data: {reason: "admin_required"}}` döner. `/alerts` serbesttir.
- Yönetici Modu kapanınca süren yayın ve oyun kolu `admin_required` nedeniyle biter, dosya ve ses aktarımı kesilir. `clipboard.changed` gönderilmez.

### 5.21 `message.*` (mesajlaşma, Windows, 3.5.0)

[ADR-0066](../docs/adr/0066-messaging.md). Destek `message.chat` yeteneğiyle bildirilir; Bluetooth'ta da açıktır. Yetki: eşleşmiş; sıkı modda Yönetici Modu.

**Mesaj:** `{id, key, from: "pc"|"client", text, at, read}`. `id` artan tam sayıdır ve konuşmanın sırasıdır; olayların varış sırası değil. `read`: karşı taraf okudu.

| Metot | `params` | `result` |
|---|---|---|
| `message.send` | `{key, text}` | `{message}` |
| `message.list` | `{before?, limit?}` | `{messages, more, unread}` |
| `message.read` | `{upTo}` | `{unread}` |

- `key`: gönderenin seçtiği rastgele metin, 1 – 64 bayt. Aynı `key` ve aynı metin ikinci kez kaydedilmez, ilk mesaj döner; metin farklıysa `invalid_params`. Yanıtı alınamayan gönderim aynı `key` ile yinelenir.
- `text`: 1 – 4000 Unicode karakteri; yalnız boşluk olamaz.
- `list` en yeni sayfayı, `before` verilirse ondan eskileri döner; sıra eskiden yeniyedir. `limit` 1 – 100, varsayılan 50. Sayfa Bluetooth sınırına sığacak kadar kısalabilir; `more` daha eskisi olduğunu söyler.
- `read`, karşı taraftan gelen `upTo` numarasına kadarki mesajları okundu yapar.
- Mesajlar 30 gün saklanır; eşleşme kaldırılınca silinir.

| Olay | `data` |
|---|---|
| `message.received` | `{message}` — konuşmanın iki tarafına, gönderenin kendisine de |
| `message.read` | `{by: "pc"\|"client", upTo}` |

Sıkı modda Yönetici Modu kapalı kumandaya olay `{}` ile gider.

**Yerel kanal:** aynı metotlar `clientId` de alır, olaylar `clientId` taşır. `message.conversations` → `{conversations: [{clientId, name, platform, unread, last?}]}`; dış kanalda yoktur.

**Bildirim (3.6.0):** 1,5 saniye sonra hâlâ okunmamış mesaj bilgisayarda oturum yardımcısıyla (§8), kumandada `/alerts` ile (§13, `kind: "message"`) bildirilir ve okununca kalkar.

### 5.22 `support.*` (görüşme, Windows, 4.0.0)

[ADR-0067](../docs/adr/0067-transparent-calls.md). Destek `support.call` yeteneğiyle bildirilir; oturum gerektirir, Bluetooth'ta kapalıdır. Ses, kumanda ile bilgisayardaki masaüstü uygulaması arasında doğrudan gider (WebRTC, Opus, STUN yok, trickle yok); servis yalnız sinyali taşır.

**Ortamlar:** `pcMic` (bilgisayarın mikrofonu), `adminMic` (kumandanın mikrofonu), `pcCam` ve `adminCam` (kameraları, 4.1.0; destek `support.video` yeteneğiyle bildirilir).

| Metot (dış kanal) | `params` | `result` | Yetki |
|---|---|---|---|
| `support.request` | `{media}` | `{callId, timeoutSeconds}` — soru arka planda sorulur | Yönetici Modu |
| `support.add` | `{callId, media}` | `{timeoutSeconds}` — süren görüşmeye ortam ekler, bilgisayarda yeniden sorulur (4.2.0; `support.add` yeteneği) | Yönetici Modu |
| `support.answer` | `{callId, sdp}` | `{}` | eşleşmiş |
| `support.close` | `{callId, medium, failed?}` | `{}` — ortamı kapatır; sonuncusu görüşmeyi bitirir. `failed: true`: ortam açılamadı (4.1.0) | eşleşmiş |
| `support.end` | `{callId}` | `{}` | eşleşmiş |

Görüşmeyi yalnız isteyen bağlantı yönetir; başkasına `no_call` döner. Bağlantı kopunca görüşme biter.

| Metot (yerel kanal) | `params` | `result` |
|---|---|---|
| `support.join` | `{ticket}` | `{callId, name, media}` — bilet bir kez geçerlidir. Mikrofon yalnız bu listeye göre açılır |
| `support.offer` | `{callId, sdp}` | `{}` |
| `support.connected` | `{callId}` | `{}` |
| `support.close` | `{callId, medium, failed?}` | `{}` |
| `support.end` | `{callId, reason?}` | `{}` |
| `support.left` | `{callId}` | `{}` — bütün ortamlar bırakıldı; gösterge bundan sonra kalkar |

| Olay | `data` |
|---|---|
| `support.state` | `{callId, state: "asking"\|"opening"\|"connecting"\|"active", media}` |
| `support.offer` | `{callId, sdp}` — kumandaya |
| `support.answer` | `{callId, sdp}` — bilgisayara |
| `support.media` | `{callId, media, failed?, added?}` — açık ortamlar değişti; `failed`: açılamadığı için kapanan, `added`: yeni kabul edilenler (4.2.0) |
| `support.addDeclined` | `{callId, media, reason}` — kumandaya: eklenmek istenenlerin hiçbiri kabul edilmedi; görüşme sürer (4.2.0) |
| `support.ended` | `{callId, reason}` |

- Kabul edilen ortamlar istenenden az olabilir; `asking`'den sonraki `support.state` olayının `media`'sı geçerlidir (4.1.0).
- **Sıra:** `request` → kabul sorusu → gösterge → bilet → `join` → `offer` → `answer` → `connected`.
- **Ekleme (4.2.0):** yalnız `active` durumunda, aynı anda tek istek (`busy`); açık ortam istenirse `invalid_params`. Kabul ve göstergeden sonra `support.media` gelir, bilgisayar aynı bağlantı için yeni `offer` gönderir. Kapatılan ortam da ancak böyle açılır.
- **Ekran yayınıyla birlikte (4.2.0):** ikisi bağımsızdır, biri biterken öteki sürer. Görüşme boyunca `hideIndicator` yayının göstergesini gizlemez. 4.2 öncesi ajan yayında `support.request`'i `screen_active`, görüşmede `screen.start`'ı `call_active` ile reddeder.
- Kabul sorusu açıkken `input.*` ve ekran yayınının girişi iletilmez, oyun kolu boşta görünür.
- SDP'nin yönü açık ortamlardan fazlasını isterse `permission_denied` (`media_not_allowed`).
- **İstek hataları** (`unavailable`, `data.reason`): `busy`, `no_session`, `cooldown` (+`retryAfter`), `unsupported`.
- **Bitiş nedenleri:** `rejected`, `timeout`, `locked`, `user_ended`, `admin_ended`, `indicator_failed`, `indicator_lost`, `no_app`, `app_closed`, `media_failed`, `connect_failed`, `connection`, `admin_required` (sıkı modda süre doldu), `stopped`. Tanınmayan neden "bitti" sayılır.
- Görüşme sürerken `/audio/stream` susar.

### 5.23 `balance.*` (dijital denge, Windows, 5.0.0)

[ADR-0068](../docs/adr/0068-digital-balance.md). Destek `balance.limit` yeteneğiyle bildirilir; Bluetooth'ta da açıktır. `balance.get`, `balance.apps`, `balance.childOn` ve `balance.quick` eşleşmiş olmayı (sıkı modda Yönetici Modu'nu), ötekiler Yönetici Modu'nu ister. İki kanalda aynıdır.

| Metot | `params` |
|---|---|
| `balance.get` | `{}` |
| `balance.apps` | `{}` — sınır konabilecek uygulamalar; yanıtı `app.list` (§5.11) biçimindedir (5.1.0) |
| `balance.save` | `{sid, app?, minutes: 1–1440, action: "warn"\|"lock"\|"dim"\|"sleep"}` — günlük sınırı koyar ya da değiştirir. `dim` (ekranı karart) ve `sleep` (uyut) `balance.dim` yeteneği ister (5.2.0). `app` (5.1.0): `apps` ya da `balance.apps` listesindeki kimlik; yoksa sınır bilgisayarın tamamınadır. `offDays?: [1–7]` (5.4.0): sınırın uygulanmadığı günler, 1 pazartesi; gelmezse değişmez. `dayMinutes?` (5.6.3): pazartesiden başlayarak günlerin süresi, 7 sayı, 0 ise `minutes` geçer; gelmezse değişmez |
| `balance.holidays` | `{holidays: [{first: "YYYY-AA-GG", last}]}` — tatilleri değiştirir (5.6.3); bütün hesaplara ortaktır, `last` dahildir. En çok 20 tatil, biri en çok 120 gün; çakışma `invalid_params` |
| `balance.remove` | `{sid, id}` |
| `balance.skip` | `{sid, id, skip: bool}` — "Bugün uygulama" |
| `balance.ask` | `{id}` — kural için ek süre ister (5.3.0). Yalnız yerel kanalda; Yönetici Modu istemez, kuralın hesabı ekranda olmalıdır |
| `balance.answer` | `{sid, id, request, minutes: 0\|15\|30\|60}` — ek süre isteğini yanıtlar (5.3.0). 0 reddeder |
| `balance.hours` | `{sid, windows: [{days: [1–7], from: "HH:MM", to: "HH:MM"}], action}` — bilgisayarın kullanım saatlerini koyar ya da değiştirir (5.4.0); en çok 20 aralık. `to` `from`'dan küçükse ertesi gündür. `balance.remove` ile kalkar |
| `balance.exempt` | `{sid, app, exempt: bool}` — uygulamayı sınıra sayılmayanlara ekler ya da çıkarır (5.4.0) |
| `balance.share` | `{sid, shared: bool, account?, password?}` — hesap ortak: ebeveyn de kullanıyor (5.6.1, `balance.shared` yeteneği). Açarken parola bir kez doğrulanır: ebeveyn parolası konmuşsa `password` odur, yoksa `account` Windows yönetici hesabının adı, `password` onun parolasıdır |
| `balance.childOnly` | `{sid, on: bool}` — ortak hesapta süre yalnız çocuk kullanırken işlesin (5.6.2). Açınca `child` `off` olur |
| `balance.childOn`, `balance.childOff` | `{sid?, profile?}` / `{sid}` — "Şimdi çocuk kullanıyor" (5.6.2). `childOn` Yönetici Modu istemez, `sid` yoksa ekrandaki hesaptır ve bilgisayarda açık Yönetici Modu'nu kapatır. `childOnly` açık değilse `unavailable` (`no_child_mode`). `profile` (5.6.4) kullanan çocuktur, yoksa son seçilen; açıkken başka çocuğa geçmek Yönetici Modu ister (`admin_required`) |
| `balance.kidSave` | `{sid?, name, age?}` — çocuk profili ekler ya da adını ve yaşını değiştirir (5.6.4). `name` 1-40 karakter, `age` `2-4` \| `5-7` \| `8-12` \| `13-17` ya da boş. Aynı ad `conflict` (`name_taken`), en çok 10 profil |
| `balance.kidRemove` | `{sid}` — profili, sınırlarını ve kullanım kaydını siler |
| `balance.profile` | `{sid, profile}` — Windows hesabını profile bağlar; boş `profile` ayırır. Başka yönetici kalmıyorsa hata `balance.save` ile aynıdır |
| `balance.password` | `{password?, current?, account?, windowsPassword?, resetRemote?: bool}` — ebeveyn parolasını koyar, değiştirir, `""` ile kaldırır (5.6.1). Yönetici Modu yerine kanıtını taşır; sıkı modda da serbesttir: `current` bugünkü ebeveyn parolası; ilk kez koyarken ya da unutulunca `account` ve `windowsPassword` |
| `balance.align` | `{sid}` — sayılan günü ve saat dilimini bilgisayarınkine getirir |
| `balance.gate` | `{sid, mode: "open"\|"allow"\|"approve"}` — listede olmayan uygulama açılsın mı (5.6.8). `allow`: yalnız izinliler. `approve` (5.6.9): yalnız seçildiği anda bilgisayarda olanlar; uygulama listesi hazır değilse hata |
| `balance.gateApp` | `{sid, app, rule: "allow"\|"block"\|""}` — uygulamayı izinlilere ya da engellilere koyar, `""` listeden çıkarır (5.6.8). `app` `balance.save`'deki gibidir; en çok 200 uygulama |
| `balance.appAnswer` | `{sid, request, allow}` — uygulama izni isteğini yanıtlar (5.6.9); uygulama izinlilere ya da engellilere girer. İstek kalmadıysa `reason: "answered"` |
| `balance.category` | `{app, category: "game"\|"video"\|"chat"\|"study"\|"none"\|""}` — uygulamanın kategorisi, bütün hesaplar için (5.6.10). `none`: hiçbiri; `""`: yeniden tahmin edilsin |
| `balance.homework` | `{sid, windows: [{days, from, to}]}` — ödev saatleri (5.6.11), `balance.hours` biçiminde; boş liste kaldırır. `{sid, skip: true\|false}`: yalnız bugün uygulanmasın ya da yeniden uygulansın |
| `balance.week` | `{sid, back}` → haftalık özet (5.6.12), aşağıda. Yönetici Modu istemez; bilgisayarın başındaki yalnız kendi hesabını sorabilir (`admin_required`) |
| `balance.breaks` | `{sid, breaks: {eyes, every, length, force}}` — mola ayarı (5.6.13). `eyes`: 20 dakikada bir göz dinlendirme; `every` 0 (mola yok) ya da 15–240, `length` 1–60 dakika; `force`: ekran kararır |
| `balance.taskSave` | `{sid, id?, name, minutes, daily, app?}` — görev ekler (`id` yok) ya da değiştirir (5.6.14). `minutes` 5–120; `app` sürenin eklendiği uygulama ya da kategori, yoksa günlük süre. Sınır yoksa `unavailable`, `reason: "no_limit"` |
| `balance.taskRemove` | `{sid, id}` — görevi siler (5.6.14) |
| `balance.taskAnswer` | `{sid, id, allow}` — görevi onaylar (süre bugüne eklenir) ya da reddeder (5.6.14); bugün onaylanmışsa `conflict` |
| `balance.taskDone` | `{id}` — ekrandaki hesap görevi bitirdiğini bildirir (5.6.14); yalnız yerel kanal, Yönetici Modu istemez |
| `balance.quickNonce` | `{}` → `{nonce}` — `balance.quick` imzasına girecek sayı; 2 dakika geçerli, bir kez kullanılır (5.6.7) |
| `balance.quickKey` | `{key}` — kumandanın onay anahtarı: P-256 açık anahtarı, SPKI, base64; `""` kaldırır (5.6.7). Yönetici Modu ister |
| `balance.quick` | `{op: "pause"\|"resume"\|"give", sid, rule?, minutes?, signature?, account?, password?}` — hızlı işlem (5.6.7). `minutes` 15, 30 ya da 60, yalnız `give`; `rule` yoksa bilgisayarın süresi. Açık Yönetici Modu yetmez: kanıt ya `password` (ebeveyn parolası, konmamışsa `account` hesabının Windows parolası) ya da `signature` |

`balance.apps` dışında hepsi güncel listeyi döner: `{accounts: [{sid, name, admin, current, day, usedSeconds, zone?, clockBehind?, rules: [{id, minutes, action, skipped, over, remainingSeconds, app?: {id, name}, extraSeconds?, request?: {id, at, state, minutes}, offDays?, off?, exempt?, todayMinutes, dayMinutes?}], apps?: [{id, name, usedSeconds}], hours?, exempt?: [{id, name}], now?, shared?, child?}], parent?: {set, account?, resetRemote}, holidays?: [{first, last}]}`.

- `name`: `BILGISAYAR\ad`. `current`: şu an ekranda oturumu olan hesap. `zone` ve `clockBehind` yalnız sınırı olan hesapta gelir.
- `apps` (5.1.0, `balance.app` yeteneği): bugün önde duran uygulamalar, çoktan aza en çok 50. Sınıra sayılmayan uygulama yoksa toplamları `usedSeconds`'i aşmaz. Kuralda `app` yoksa sınır bilgisayarın tamamınadır; uygulama başına tek kural vardır, hesap başına en çok 50.
- `todayMinutes` (5.6.3): bugünün sınırı, ek süresiz. `dayMinutes` yalnız günlere ayrı süre varsa gelir. `holidays` alanı varsa bilgisayar `dayMinutes` kabul eder. Tatilde `days` ve `offDays` cumartesiye, tatilin okuldan önceki son gününde pazara, tatilden önceki okul gününde cumaya göre uygulanır.
- `child` (5.6.2, yalnız ortak hesapta): süre ne zaman işler: `always` \| `off` (ebeveyn kullanıyor, sınır uygulanmaz; `now.reason` `parent`) \| `on` (çocuk kullanıyor).
- Çocuk profili (5.6.4) listede `kid: true`, `age` ve `sid: "child:<n>"` ile bir hesaptır; öteki `balance.*` istekleri onda da geçerlidir (`action` yalnız `warn` ve `dim`). Windows hesabında `profile` bağlı olduğu profildir, boş: yok; alan yoksa bilgisayar profil bilmez. Süre profile işlerken ikisi de `current` olur, kurallar profilin kurallarıdır.
- `private: true` (5.6.5, yalnız yerel kanalda ve Yönetici Modu kapalıyken): başkasının hesabı. Yalnız `sid`, `name`, `admin`, `current`, `kid`, `profile`, `shared`, `child` ve `limited` (sınırı var mı) gelir.
- `doors: [{kind, account?}]` (5.6.6): sınırın aşılabileceği açık kapılar: `admin` (sınırlı hesap yönetici, ortak değil), `uac` (Windows izni şifre sormuyor), `unlimited` (sınırsız standart hesap). Hiçbir hesapta sınır yoksa boştur; yerel kanalda Yönetici Modu kapalıyken gelmez. Tanınmayan `kind` gösterilmez.
- `quick: {key: bool}` (5.6.7): bu kumandanın onay anahtarı kayıtlı mı; alan yoksa hızlı işlem yok. `balance.quick*` yalnız uzak kanaldadır, `quickKey` dışındakiler sıkı modda da serbesttir. `signature`: `rc-balance-quick\n<deviceId>\n<nonce>\n<op>\n<sid>\n<rule>\n<minutes>` metninin (olmayan sayı `0`) ECDSA-SHA256 imzası, DER, base64. Tutmazsa `permission_denied`, `{reason: "bad_signature"}`; sayı yine harcanır.
- `paused: true` (5.6.7): telefondan ara verildi; ekran kararık, süre işlemiyor. `now.reason` `paused` olur.
- `gate: {mode, apps: [{id, name, rule}]}` (5.6.8): izinli ve engelli uygulamalar; alan yoksa bilgisayar bilmez. Kapalı uygulama öndeyken `now` `{reason: "blocked", app}` olur ve ekran kararır. `requests: [{id, at, app: {id, name}}]` (5.6.9): bekleyen izin istekleri; alan yoksa bilgisayar `approve` bilmez.
- Kategoriler (5.6.10): `balance.save` `app: "cat:game"` (`video`, `chat`, `study`) ile kategoriye ortak süre koyar; kural `category` taşır. Uygulama ve kategori kurallarında `usedSeconds` bugün sayılan süredir. `apps` öğelerinde `category` (yoksa kategorisiz). Yanıtın üst düzeyinde `categories: [{id, name, category}]` elle seçilenlerdir; alan yoksa bilgisayar kategori bilmez.
- `homework: {windows, on, until, skipped}` (5.6.11): ödev saatleri; `on` ise şu an sürüyor ve `until` bitişi (bilgisayarın saatiyle). Alan yoksa bilgisayar bilmez. Ders olmayan uygulama öndeyken `now` `{reason: "homework", app}`.
- Haftalık özet (5.6.12): `balance.get` yanıtında `week: true` varsa `balance.week` sorulabilir. `back` 0–`weeksBack` hafta önce. Yanıt `{sid, back, weeksBack, days: [{day, usedSeconds, extraSeconds, offSeconds}], apps, categories: {game: saniye}, previousSeconds}`; `days` yedi gündür, `offSeconds` hizmetin kapalı kaldığı (kaydı eksik) süredir, `previousSeconds` önceki yedi günün toplamıdır.
- `breaks` (5.6.13): mola ayarı, `balance.breaks` biçiminde; kapalı olanlar yazılmaz, alan yoksa bilgisayar bilmez. Zorunlu mola sürerken `now` `{reason: "rest"}`.
- `tasks` (5.6.14): `[{id, name, minutes, daily, app?, state?}]`; `state` `waiting`\|`done`\|`denied` bugünkü durumdur. Alan yoksa bilgisayar bilmez. `waiting` olunca uyarı akışına `ask` düşer: `what: "task"`, `name` görevin adı.
- `extraSeconds` (5.3.0, `balance.extra` yeteneği): yalnız bugün için eklenen süre; `remainingSeconds` onu içerir. `request`: bugünkü son istek, `state` `pending` \| `granted` \| `denied`. İkinci yanıt ve gününden sonraki yanıt `conflict` (`answered`); yanıttan sonraki 5 dakikada yeni istek `conflict` (`too_soon`). Bekleyen istek varken `balance.ask` yenisini açmaz, güncel listeyi döner.
- `day`: sayılan gün (`YYYY-MM-DD`). `clockBehind`: bilgisayarın saati geri alınmış, gün bekliyor.
- `hours` (5.4.0, `balance.hours` yeteneği): `{id, windows, action, skipped, over, remainingSeconds?, until?, extraSeconds?, request?}`. `rules` içinde değildir: 5.3 ve öncesi onu günlük sınır sanardı. `until`: bitiş, `over` ise yeniden başlama; hesabın dilimindeki saattir, dilim yazılmaz (`2026-12-24T21:00:00`). Ne `until` ne `remainingSeconds` varsa bitiş yoktur. `skip`, `remove`, `ask` ve `answer` onun `id`'siyle de çalışır.
- `shared` (5.6.1): ortak hesap. Tek yönetici de olsa sınır konabilir; eylem yalnız `warn` ya da `dim` olur (`conflict`, `shared_action`) ve kararan ekran parola sorar. `parent.set`: ebeveyn parolası konmuş; konmamışsa ekranı `parent.account` hesabının Windows parolası açar.
- Parola hataları §5.18'dekilerdir ve o kumandanın Yönetici Modu'yla aynı sayaçta sayılır. `parent.resetRemote` iken bilgisayardan sıfırlama `unavailable` (`reset_remote`); eşleşmiş cihaz yokken açılamaz (`no_phone`), son cihaz da silinirse kendiliğinden `false` olur. Bugünkü parola bilinmeden değişen parola telefonlara `parent` uyarısıyla bildirilir (§13).
- `off`: bugün uygulanmayan gün. Kuraldaki `exempt`: uygulaması sınıra sayılmadığı için uygulanmaz.
- `now` (5.4.0): bilgisayarda şu an geçerli olan, `{reason: "none"\|"exempt"\|"dayOff"\|"skipped"\|"parent"\|"paused"\|"blocked"\|"homework"\|"rest"\|"hours"\|"limit", rule?, app?, over?, remainingSeconds?, until?}`. Uygulanan eylem `rule` kuralınındır.
- Yalnız dosya adından tanınan uygulama istisna olamaz: `unavailable` (`weak_app`).
- **Olay:** `balance.changed` → `{}`; kural değişince, süre dolunca ve gün dönünce. Kullanılan süre olayla gelmez, `balance.get` ile okunur.
- **Hatalar:** sayaç kullanılamıyor `unavailable`, `{reason: "unsupported"}`; başka yönetici hesabı yok `unavailable`, `{reason: "no_other_admin"}`; bilinmeyen hesap ya da kural `invalid_params`; uygulama bulunamadı ya da oturum açık değil `unavailable`, `{reason: "no_app"}`.

### 5.24 `netguard.*` (Güvenlik ağı, 5.7.1)

[ADR-0085](../docs/adr/0085-network-guard-bridge.md). Ayrı kurulan [Güvenlik ağı](https://github.com/ismail-cankaya/network-guard) motoruna köprüdür. Kuralları motor saklar, denetler ve uygular; ajan kimliği, parolayı ve denetim günlüğünü üstlenir. Yetenek `netguard` (motor kuruluysa `available`); Bluetooth'ta da açıktır.

| Metot | `params` | Kanal |
|---|---|---|
| `netguard.status` | `{}` | ikisi |
| `netguard.nonce` | `{}` → `{nonce}`; 2 dakika, bir kez | dış |
| `netguard.unlock` | `{password, account?}` ya da `{signature}` → durum | ikisi (imza yalnız dış) |
| `netguard.lock` | `{}` | ikisi |
| `netguard.password` | `{password}` (4-128 karakter) → durum. Yalnız Android: ebeveyn parolasını koyar; parola varsa `unlock` ister | yerel |
| `netguard.audit` | `{}` → `{entries: [{at, name, action, result, detail}]}`, en yenisi başta. Yalnız Android; yönetici ya da cihazın başı, `unlock` ister | ikisi |
| `netguard.key` | `{key}` — onay anahtarı (`balance.quickKey` ile aynı anahtar); `unlock` ister | dış |
| `netguard.rules.get`, `netguard.rules.put`, `netguard.check`, `netguard.log.get`, `netguard.log.clear` | motorun sözleşmesindeki gibi | dış |
| `netguard.managers.get`, `netguard.managers.set` (`{id, role?}`), `netguard.managers.remove` (`{id}`) | `id` eşleşmiş kumanda; adını ajan yazar | ikisi |

`params` ve yanıtlar motora olduğu gibi iletilir; biçimleri: [`netguard/README.md`](netguard/README.md).

- **Kanıt:** `status`, `nonce`, `unlock` ve `lock` dışındakiler `unlock` ister, yoksa `permission_denied` (`proof_required`). Yönetici Modu yerine geçmez. Kanıt bağlantıya aittir; 10 dakika kullanılmayınca biter. Parola, konmuşsa ebeveyn parolasıdır, yoksa `account` Windows yöneticisininki. Yanlış deneme ve bekleme Yönetici Modu ile ortaktır (§5.18).
- **İmza:** kayıtlı anahtarla `rc-netguard-unlock\n<deviceId>\n<nonce>` metninin ECDSA P-256/SHA-256 imzası (DER, base64). Yanlışsa `bad_signature`.
- **Durum:** `{state, update?, engine?, unlocked, auth: {parentPassword, key, setPassword?, audit?}, manager?, status?}`. `state`: `absent` kurulu değil · `stopped` çalışmıyor · `update` sürümler uyuşmuyor (`update`: güncellenecek olan, `engine` ya da `app`; motorun eski kuralları çalışır) · `ready`. `status` motorun yanıtıdır; yönetici olmayana kurallardan söz etmez. `manager` yalnız motor çalışmazken gelir. Android'de `setPassword` ve `audit` `true`'dur: Windows yöneticisi yoktur, parola cihazın başında konur ve günlük `netguard.audit` ile okunur; parola yokken `unlock` `unavailable` (`no_password`) döner.
- **Hatalar:** `permission_denied` `not_manager`; `conflict` `stale` (`data.seq` cihazdaki sıra); `unavailable` `guard_stopped` ya da `update_required`; `invalid_params`.
- **Olay:** `netguard.changed` `{}` — yalnız yöneticilere, görevi yeni bitene ve cihazın başındaki uygulamaya.
- **Günlük:** `unlock`, `password`, `rules.put`, `log.clear`, `managers.set` ve `managers.remove` denetim günlüğüne yazılır. Günlüğü yönetici olmayan da okuyabildiği için site adı yazılmaz, yalnız sıra, kip ve site sayısı.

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
| `pointer.move` / `pointer.hide` | §5.7b | §5.7b |
| `media.get` / `media.control` / `media.art` | §5.7d | §5.7d |
| `audio.read` | `{after: <konum>}` (0: şimdiden) | `{data: <base64 PCM>, next: <konum>}` — 48 kHz s16le iki kanal; ses yoksa en çok 1 sn bekler ve boş döner. 3 sn okunmazsa yakalama durur |
| `audio.confirm` | `{viewer}` | `{approved, reason?: "rejected"\|"timeout"}` |
| `audio.indicator` | `{active, viewer}` | `{}` |
| `fs.recycle` | `{paths: [..]}` (1–500 mutlak yol) | `{results: [{path, ok, code?}]}` — kullanıcının Geri Dönüşüm Kutusu'na; yol başına sonuç §5.8 `fs.delete` gibi |
| `screen.indicator` | `{active: bool, viewer}` | `{}` — "Ekran izleniyor · <viewer>" göstergesi açılır/kapanır |
| `screen.confirm` | `{viewer}` | `{approved: bool, reason?: "rejected"\|"timeout"}` — PC'de yönetici kontrolü sorusu (Evet/Hayır, varsayılan Hayır); 60 sn'de yanıt yoksa `{approved: false, reason: "timeout"}` |
| `message.notify` | `{clientId, name, text, count}` | `{}` — okunmamış mesaj bildirimi; kumanda başına tek. Oturum kilitliyken metin gösterilmez (3.6.0) |
| `message.clear` | `{clientId}` | `{}` |
| `support.confirm` | `{name, media, timeoutMs}` | `{approved, media?, reason?: "rejected"\|"timeout"\|"locked"}` (4.0.0) — `media`: kabul edilenler; ses ve görüntü ayrı sorulur (4.1.0) |
| `support.dismiss` | `{}` | `{}` — açık soruyu kapatır |
| `support.indicator` | `{active, name, media}` | `{}` — gösterge görünür olunca döner |
| `support.watch` | `{}` | `{reason}` — `""`: gösterge duruyor; dolu ise görüşme biter: `user_ended`, `locked`, `indicator_lost` |
| `support.notify` | `{name, started}` | `{}` — başlama ve bitme bildirimi |
| `support.open` | `{ticket}` | `{}` — masaüstü uygulamasını `--call=<bilet>` ile açar ya da çalışana iletir |
| `support.kill` | `{}` | `{}` — mikrofonu bırakmayan masaüstü uygulamasını kapatır |
| `balance.activity` | `{}` | `{idleSeconds, sound, app?: {keys, name}}` — `shade: true` (5.6.1): öndeki karartma penceresi, parola yazılıyor; son klavye ve fare dokunuşu, ses çalıyor mu (5.0.0), öndeki uygulama (5.1.0; başlık okunmaz), `ask?`: uyarıdaki **Ek süre iste** düğmesine basılan kural, bir kez (5.3.0) |
| `balance.resolve` | `{id}` | `{keys, name}` — `app.list` kimliğinin süre sınırı karşılığı (5.1.0) |
| `balance.notice` | `{kind: "soon"\|"over"\|"granted"\|"denied", leftSeconds, action, inSeconds, app, ask, hours}` (`ask` 0 değilse düğme görünür; `hours`: kullanım saati uyarısı, 5.4.0) | `{}` — odağı almayan süre uyarısı |
| `app.*` / `window.*` / `clipboard.*` | §5.11–5.13 | §5.11–5.13 (pano iznini servis denetler) |
| `clipboard.wait` | `{after}` | `{id, local}` — pano sırası `after`'dan ilerleyince ya da 30 sn sonra; `local`: metni bu PC'de biri kopyaladı |
| `gamepad.viiper` | `{}` | `{installed: false}` ya da `{installed: true, api, usb}` — VIIPER sunucusunu gerekirse başlatır (yalnız `127.0.0.1`); ≤ 8 sn |

### 8.0 Karartma süreci (`rc-session --shade`, 5.2.0)

Servis süresi dolan oturumda **SYSTEM belirteciyle** başlatır ([ADR-0069](../docs/adr/0069-dim-and-sleep-actions.md)): `rc-session --shade --pipe <boru>`. Boru yalnız SYSTEM'e açıktır; PID ve Session 0 doğrulaması yukarıdaki gibidir. Boru kapanınca süreç çıkar ve ekran açılır.

| Metot | params | result |
|---|---|---|
| `shade.show` | `{app, minutes, ask, hours, until, password, account}` — `password` boş değilse ekran parola sorar: `parent` ya da `windows` (`account` hesabı) (5.6.1); `app` boşsa bilgisayarın tamamı; `ask` isteğin durumu ya da boş; `hours` ise `minutes` 0'dır, `until` yeniden açılacağı zamanın metnidir (5.4.0) | `{asked}` — düğmeye basıldı, bir kez; ekran karartılamadıysa `unavailable` |
| `shade.hide` | `{}` | `{}` |
| `shade.wait` | `{state: ""\|"keep"\|"choose"\|"done"\|"wrong"\|"wait"\|"blank"\|"error", left, seconds}` — önceki girdinin yanıtı | `{password?, choice?: "30"\|"60"\|"free"\|"parent"}` — yazılınca ya da seçilince; 20 saniyede boş (5.6.1) |
| `shade.front` | `{}` | `{app?: {keys, name}, shade?}` — öndeki uygulama; oturum yardımcısı yanıt vermezken sorulur |

### 8.1 Ekran yardımcısı (`rc-session --screen`)

Yayın süresince servis, kullanıcı oturumunda **SYSTEM belirteciyle** ayrı bir ekran yardımcısı başlatır ([ADR-0028](../docs/adr/0028-secure-desktop-and-uipi.md)): `rc-session --screen --pipe <kontrol> --media <medya>`. İki boru da servisin oluşturduğu, yalnız SYSTEM'e açık (`D:P(A;;GA;;;SY)`), tek örnekli borulardır; PID ve Session 0 doğrulaması yukarıdaki gibidir.

- **Kontrol borusu** `\\.\pipe\rcontrol-screen-<32 hex>` — çerçeve ve zarf yukarıdakiyle aynı. İstekleri servis gönderir. **Bildirim** olay zarfıdır (`{event, data}`, `id`'siz): yanıtlanmaz ve geliş sırasıyla işlenir.

| Metot | `params` | `result` |
|---|---|---|
| `screen.monitors` | `{}` | §5.10 ile aynı |
| `screen.configure` | `{monitor, quality}` | `{encoder, width, height, noEncoder?}` — yakalama (yeniden) başlar; `encoder` boşsa yakalama bekliyor, `noEncoder: true` hiçbir kodlayıcı açılamadı |
| `screen.setApproved` | `{approved: bool}` | `{}` |
| `screen.input` (bildirim) | §10 olayı | — |

- **Medya borusu** `\\.\pipe\rcontrol-screen-media-<32 hex>` — yalnız yardımcıdan servise. Çerçeve: 1 bayt tür + 4 bayt little-endian uzunluk + yük (≤ 1 048 576 bayt).
  - `0x01`: H.264 Annex-B baytları (sıralı akış; NAL sınırı gözetilmez).
  - `0x02`: yardımcı olayı, JSON `{event, data}`: `desktopChanged {secure}`, `elevationRequired {reason}`, `encoderFailed {encoder, message}`.
- Kontrol borusu kapanınca yardımcı basılı tuşları bırakır, yakalamayı durdurur ve çıkar.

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
- Hedef varsa ve `overwrite=0` → `409` (`conflict`); aynı hedefe **başka kumandanın** süren yüklemesi → hemen `409`. Aynı kumandanın süren (ör. duraklatılıp kesilmiş ama ajanda henüz kapanmamış) yüklemesi varsa ajan, yeni `HEAD`/`PUT`'u o bitene kadar en çok 3 sn bekletir; sonra ofset doğru okunur. 3 sn'de bitmezse `409`. Toplamı aşan gövde → `400`, hedef oluşmaz. Üst klasör yoksa → `404`.
- **Yedekleme ekleri** (Windows, 1.8.0; yetenek `backup.photos`, ADR-0049): `parents=1` → PUT eksik üst klasörleri oluşturur (en çok 4; fazlası `404`), HEAD klasör oluşturmadan `Upload-Offset: 0` döner. `modified=<epoch ms>` → biten dosyanın değişiklik zamanı; geçersizse `400`. HEAD'de hedef dosya zaten varsa `409` yanıtı `Existing-Size` ve `Existing-Modified` (epoch ms) taşır. HEAD'de `size=<toplam>` verilirse (1.8.2) kalan baytlar diske sığmıyorsa `507`, sürücü yoksa `404` döner.
- **Klasör eşitleme** (Windows, 6.1.0; yetenek `sync.folder`, [ADR-0095](../docs/adr/0095-folder-sync.md)): yürüten kumandadır. `root` eşitlenen klasör (var olmalı, sürücü kökü olamaz), `rel` köke göre `/` ile ayrılmış yoldur. Kökteki `Silinenler (Remote Control)` klasörü çöptür: listelenmez, `rel` olarak verilemez.
  - `GET /files/sync?root=` → `200` `{files: [{path, size, modified}]}` (`modified` epoch ms). Bağlar ve `.rcpart` dosyaları yoktur. Okunamayan alt klasör listeyi bütünüyle hata yapar; 50 000'den çok dosya `413`. Çöpte 30 günü geçen günler silinir.
  - `GET /files/sync/hash?root=&rel=` → `200` `{sha256}`.
  - `DELETE /files/sync?root=&rel=&size=&modified=` → dosyayı çöpe taşır, boşalan klasörleri siler, `204`. Boyu ya da zamanı farklıysa `409`, yoksa `404`.
  - `HEAD`/`PUT /files/upload?root=&rel=&size=&modified=[&oldSize=&oldModified=]` → eksik klasörler açılır. Hedefte dosya varsa `oldSize`/`oldModified` ile aynı olmalıdır (yoksa `409`) ve çöpe taşınır. `201` yanıtı dosyanın diskteki `Existing-Size` ve `Existing-Modified` değerlerini taşır. Yarım yükleme yalnız `size` ve `modified` aynıysa sürdürülür.
- 24 saattir dokunulmayan `.rcpart` dosyaları ajan tarafından silinir.

**Örnek — kesilen yüklemenin devamı:**

```
PUT  /files/upload?path=C%3A%5CUsers%5Ca%5Cvideo.mp4&size=3000000000&overwrite=0   (bağlantı 1 200 000 000. baytta koptu)
HEAD /files/upload?path=C%3A%5CUsers%5Ca%5Cvideo.mp4             → 200, Upload-Offset: 1200000000
PUT  /files/upload?path=…&size=3000000000&overwrite=0
     Content-Range: bytes 1200000000-2999999999/3000000000         → 201
```

## 10. Giriş DataChannel'ı (`input`)

`screen.start` ile kurulan WebRTC bağlantısındaki `input` DataChannel'ı (sıralı, güvenilir). Her mesaj tek bir JSON nesnesi içeren **metin** mesajıdır, ≤ 4096 bayt. Yanıt yoktur.

| `t` | Alanlar | Anlam |
|---|---|---|
| `move` | `x`, `y`: 0–1 | Seçili monitör içinde normalize imleç konumu (sol üst 0,0) |
| `button` | `b`: `left`\|`right`\|`middle`\|`back`\|`forward`, `down`: bool | Fare düğmesi; `back`/`forward` yan düğmelerdir (yalnız Windows; Android ve 0.8.0 öncesi ajan yok sayar) |
| `wheel` | `dx`, `dy`: tamsayı | Kaydırma; 120 = bir çentik, pozitif `dy` yukarı, pozitif `dx` sağa |
| `key` | `code`: W3C `KeyboardEvent.code`, `down`: bool | Fiziksel tuş (ör. `KeyA`, `ControlLeft`, `ArrowUp`, `F12`, `Numpad0`) |
| `text` | `s`: ≤ 64 karakter | Unicode metin olarak yazılır (klavye düzeninden bağımsız) |
| `releaseAll` | — | Basılı tüm tuş ve düğmeleri bırak |

- Aralık dışı `x`/`y` 0–1'e sıkıştırılır.
- Bozuk JSON, nesne olmayan mesaj, tanınmayan `t`/`b`/`code`, eksik ya da yanlış türde alan ve sınır aşımı **sessizce yok sayılır**; bağlantı kapanmaz.
- Ajan basılı tuşları izler; yayın biterken hepsini ters sırayla bırakır.
- Onaysızken yükseltilmiş ön plan penceresine giriş uygulanmaz (§5.10).
- **Android'de** (ajanda çevrilir, ADR-0030 §7):
  - Sol düğme bas-bırak, kayma kısa kenarın %2'sinden azsa: 500 ms'den kısa → dokunma, uzun → uzun basma (basılı süre kadar, en çok 3000 ms). Kayma eşiği aşarsa canlı vuruş (sürükleme/kaydırma): başlangıç basma anından bugüne, ara parçalar en az 30 ms arayla, bırakınca biter.
  - `wheel`: 120 birim = ekran yüksekliğinin %10'u kadar, imleç konumunda 100 ms kaydırma; pozitif `dy` (tekerlek yukarı) içeriği aşağı kaydırır.
  - Sağ düğme = Geri, orta düğme = Ana ekran; `Escape` = Geri.
  - `text` ve `Backspace`, `Delete`, `Enter`, `NumpadEnter`, `ArrowLeft`, `ArrowRight`, `Home`, `End` odaktaki düzenlenebilir alana uygulanır; diğer tuşlar yok sayılır. Odakta alan yoksa yok sayılır.
  - `releaseAll` ve döndürme süren vuruşu bitirir.
- Vektörler: `vectors/input/*.json` (`{description, message}`, geçerli) ve `vectors/input/invalid/*.json` (`{description, raw}`, yok sayılmalı).

## 11. Oyun kolu DataChannel'ı (`gamepad`)

`gamepad.start` ile kurulan bağlantının tek kanalıdır; **sırasız ve yeniden göndermesizdir** (`maxRetransmits: 0`). Mesajlar ikili ve küçük uçludur. Uzunluğu, sürümü ya da türü uymayan mesaj sessizce yok sayılır.

**Kol durumu** (telefon → PC, tam 18 bayt):

| Konum | Tür | Alan |
|---|---|---|
| 0 | `u8` | sürüm = 1 |
| 1 | `u8` | tür = 1 |
| 2 | `u32` | sıra numarası; her mesajda bir artar, başa dönebilir |
| 6 | `u16` | düğmeler |
| 8, 9 | `u8` | LT, RT (0–255) |
| 10, 12, 14, 16 | `i16` | LX, LY, RX, RY (−32768…32767; sağ ve yukarı artı) |

Düğme bitleri: `0x0001` yukarı, `0x0002` aşağı, `0x0004` sol, `0x0008` sağ, `0x0010` Start, `0x0020` Back, `0x0040` L3, `0x0080` R3, `0x0100` LB, `0x0200` RB, `0x0400` Guide, `0x1000` A, `0x2000` B, `0x4000` X, `0x8000` Y. `0x0800` yok sayılır.

- Her mesaj kolun **tam** durumudur. Ajan, son işlediğinden eski sıra numaralı mesajı atar.
- Kumanda durum değişince hemen, değişmese de en çok 100 ms'de bir gönderir. Ajan 500 ms mesaj almazsa bütün düğmeleri bırakır; kol takılı kalır.

**Titreşim** (PC → telefon, 4 bayt): sürüm = 1, tür = 2, büyük motor `u8`, küçük motor `u8`. Ajan süren titreşimi 150 ms'de bir yineler; telefon 500 ms mesaj almazsa titreşimi durdurur.

Vektörler: `vectors/gamepad.json`.

## 12. Bilgisayarın Sesi (`/audio/stream`, HTTPS, Windows, 1.6.0)

[ADR-0047](../docs/adr/0047-pc-audio-streaming.md). Dış kanalla aynı TLS dinleyicisi, sertifika ve `Authorization: Bearer` kimliği (§9).

`GET /audio/stream?quality=high|low` → `200`, `Audio-Format: s16le;rate=48000;channels=2` (`low`: `rate=24000;channels=1`), gövde bağlantı kapanana dek süren ham PCM. Bilgisayar sessizken saniyede yaklaşık bir 20 ms'lik sessizlik gelir; 6 saniye hiç veri gelmezse kumanda bağlantıyı kopmuş sayar.

- PC'de izin sorulursa yanıt en çok 65 saniye bekler. Reddedildi ya da süre doldu → `403` (`permission_denied`); aynı cihaz 30 saniye sormadan `403` alır.
- Açık oturum yok → `503`; üç cihaz dinliyor → `429`; bilinmeyen `quality` → `400`.
- Aynı kumandanın yeni isteği eskisinin yerine geçer.

## 13. Uyarılar (`/alerts`, HTTPS, Windows 1.9.0, Android 5.7.3)

[ADR-0050](../docs/adr/0050-pc-alerts.md). Yetenek `alerts.watch`. Android ajanı yalnız `guard` türünü verir ([ADR-0087](../docs/adr/0087-android-network-guard-bridge.md)). Kimlik `/files` ile aynıdır (`Authorization: Bearer <token>`).

`GET /alerts?epoch=<e>&after=<n>&kinds=disk,battery&wait=<saniye>` → uyarı varsa hemen, yoksa çıkınca ya da `wait` (en çok 240) dolunca:

```json
{ "epoch": "9f3c…", "last": 12, "alerts": [
  { "id": 12, "kind": "disk", "at": "2026-12-23T10:00:00Z", "mount": "C:", "label": "Windows", "freeBytes": 5000000000 },
  { "id": 11, "kind": "battery", "at": "2026-12-23T09:50:00Z", "percent": 19 } ] }
```

- `kind: "job"` (1.9.1): `process.watch` ile izlenen işlem bitti; `name` ve 0 değilse `exitCode` taşır, yalnız izleyen kumandaya gider.
- `kind: "rule"` (1.14.2): otomasyon çalıştı; `action` (§5.3) ve yapılamadıysa `failed: true`.
- `kind: "ask"` (5.3.0): bilgisayardaki kişi ek süre istiyor; `account` hesabın kısa adı, `name` uygulama (yoksa bilgisayarın tamamı), `request` isteğin numarası. Yanıtlanana ya da gün dönene kadar durur, eskimez. 5.6.9: `what: "app"` ise süre değil, `name` uygulaması için izin isteniyor. 5.6.14: `what: "task"` ise `name` görevi bitti, onay bekliyor.
- `kind: "clock"` (5.0.0): süre sınırı olan bilgisayarın saati beklenmedik biçimde değişti; ileri alındıysa `forward: true`.
- `kind: "parent"` (5.6.1): `what: "reset"` ebeveyn parolası bugünkü bilinmeden değişti; `what: "closed"` `account` hesabında karartma ekranı dışarıdan kapatıldı (ekran birkaç saniyede yeniden kararır). 5.6.6: `what: "off"` hizmet `minutes` dakika kapalı kaldı (bilgisayar açıkken); `what: "account"` sınırı olmayan yeni `account` hesabı.
- `kind: "guard"` (5.7.1): Güvenlik ağı (§5.24); `what: "stopped"` motor 90 saniyedir çalışmıyor, `"removed"` kaldırıldı, başka bir değer motorun kendi uyarısıdır. Yalnız yöneticilere gider.
- `kind: "message"` (3.6.0): kumandanın okumadığı mesaj var; `messageId` (en yenisi), `count` (okunmamış sayısı) ve `text` (tek satır, en çok 200 karakter; sıkı modda yok). Yalnız o kumandaya gider, konuşma başına sonuncusu durur, okununca kalkar ve 24 saat sınırına girmez. Ajan yeniden başlayınca aynı mesaj yeni `id` ile gelebilir: kumanda `messageId`'ye göre bir kez bildirir.
- Kumanda bir sonraki istekte `epoch` ve `after=last` gönderir. `epoch` ajan her başladığında değişir; uymuyorsa `after` yok sayılır.
- Ajan son 24 saatin en çok 50 uyarısını tutar. Kumanda bilmediği `kind`'ı yok sayar.
- Kumanda başına tek istek bekler; yenisi eskisini boş yanıtla bitirir.
- `401`: eşleşme yok. `404`: ajan uyarı vermiyor.
