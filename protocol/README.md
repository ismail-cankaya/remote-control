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
| `power.*` | Kapat, yeniden başlat, uyku, kilitle | 2 |
| `process.*` | İşlem listesi, sonlandırma (PC) | 2 |
| `audio.*` | Ses seviyesi, sessiz, medya tuşları | 2 |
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
