# Uzaktan Kontrol Protokolü — v1

Ajanlar (`windows-agent`, `mobile-app` içindeki Android ajanı) ile kumandalar (`desktop-app`, `mobile-app`) arasındaki sözleşme. Go, Kotlin ve Dart uygulamaları bu belgeye ve [`vectors/`](vectors/) altındaki test vektörlerine uymak zorundadır.

- **Protokol sürümü:** `1`
- **Karar kayıtları:** [ADR-0009](../docs/adr/0009-tls-websocket-json-control-protocol.md) (kontrol kanalı), [ADR-0010](../docs/adr/0010-webrtc-for-screen-and-input.md) (ekran/giriş), [ADR-0012](../docs/adr/0012-pairing-and-certificate-pinning.md) (eşleştirme)

## 1. Taşıma

> Faz 1'de uygulanır.

- Ajan tek bir TCP portunda **TLS** dinler. Varsayılan port: **`47800`** (ayarlanabilir).
- `wss://<host>:47800/ws` — kontrol kanalı. Her WebSocket **metin çerçevesi** tek bir UTF-8 JSON nesnesi taşır.
- `https://<host>:47800/files/…` — dosya indirme/yükleme akışı (Range desteği). Kimlik: `Authorization: Bearer <token>`.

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

- `code` ve `message` zorunlu string; `data` isteğe bağlı, herhangi bir JSON değeri.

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
- Ajan aynı alanlarla kendi bilgisini döner ve `"paired": true|false` ekler.
- Sürüm uyuşmazsa ajan `unsupported_version` hatası döner ve bağlantıyı kapatır.

## 5. Ad Alanları

| Ad alanı | İçerik | Faz |
|---|---|---|
| `hello` | Sürüm ve kimlik takası | 1 |
| `pairing.*` | Eşleştirme kodu, token üretimi, iptal | 1 |
| `device.*` | Cihaz bilgisi, yetenekler (`device.capabilities`) | 1–2 |
| `power.*` | Kapat, yeniden başlat, uyku, kilitle | 2 |
| `process.*` | İşlem listesi, sonlandırma (PC) | 2 |
| `audio.*` | Ses seviyesi, sessiz, medya tuşları | 2 |
| `fs.*` | Dosya sistemi gezinme ve işlemleri | 3 |
| `screen.*` | Ekran yayını başlat/durdur, monitör seçimi, WebRTC sinyalleşmesi | 5 |
| `input.*` | Giriş olayları (yedek; asıl kanal WebRTC DataChannel) | 5 |
