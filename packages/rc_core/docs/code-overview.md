# rc_core — Kod Açıklaması

## Özet

- **Ne yapar:** Kumanda uygulamalarının (`desktop-app`, `mobile-app`) ajanlarla konuşmak için kullandığı ortak Dart katmanı. Arayüz içermez; Flutter'a bağımlı değildir (saf Dart).
- **Şu anki kapsam (Faz 1):** Protokol v1 mesaj zarfı (çözme/kodlama, derinlik ve boyut sınırları), SAS/taahhüt hesapları.
- **Çalıştırma:**
  ```powershell
  cd packages/rc_core
  dart pub get
  dart test        # protocol/vectors altındaki tüm vektörleri çalıştırır
  dart analyze
  ```
- **Klasör yapısı:**
  ```
  lib/rc_core.dart                 # dışa açık API (yalnız buradan import edilir)
  lib/src/protocol/message.dart    # mesaj tipleri, kProtocolVersion, RcProtocolException
  lib/src/protocol/codec.dart      # decodeMessage / encodeMessage
  lib/src/protocol/error_codes.dart# RcErrorCode sabitleri
  test/protocol/vectors_test.dart  # ../../protocol/vectors ile sözleşme testleri
  ```
- **Ana akış:** WebSocket'ten gelen metin → `decodeMessage` → `RcRequest | RcResponse | RcErrorResponse | RcEvent` (sealed; `switch` ile eksiksiz işlenir). Gönderirken mesaj nesnesi → `encodeMessage` → metin.

## Detaylı

### `src/protocol/message.dart`

- **Sorumluluk:** Protokolün dört mesaj türünü değer nesneleri olarak tanımlar.
- `const int kProtocolVersion = 1` — `hello` takasında kullanılacak (Faz 1).
- `sealed class RcMessage` ve alt sınıfları: `RcRequest(id, method, params)`, `RcResponse(id, result)`, `RcErrorResponse(id, RcError)`, `RcEvent(event, data)`. `sealed` seçildi çünkü Dart derleyicisi `switch` ifadelerinde tüm türlerin ele alındığını denetler; yeni bir mesaj türü eklenirse eksik kalan her yer derleme hatası verir.
- **Değer eşitliği:** `==`/`hashCode`, iç içe map/list'leri `package:collection` `DeepCollectionEquality` ile karşılaştırır. Testlerdeki "çöz → kodla → çöz aynı mesajı verir" kontrolü buna dayanır.
- `RcProtocolException` — geçersiz girdi için tek hata tipi; çağıran taraf bunu yakalayıp karşıya `invalid_message` döner.

### `src/protocol/codec.dart`

- **`decodeMessage(String raw)`** — `protocol/README.md` §2'deki sınıflandırma sırasını birebir uygular: kök nesne mi → `method`+`event` çakışması → istek → olay → yanıt (`result`/`error`'dan tam biri). Alan doğrulamaları küçük yardımcılarda: `_id` (tam sayı, 0…2^53−1), `_name` (boş olmayan string), `_object` (yoksa `{}`), `_error` (`code`/`message` string).
- `jsonDecode`, `1.5` için `double`, tam sayılar için `int` döndürür; bu yüzden `id is int` kontrolü ondalıklı id'leri ayıklar. Dart VM'de `int` 64 bit olduğundan 2^53−1 kayıpsızdır.
- **`encodeMessage(RcMessage)`** — kanonik biçim: istekte `params`, olayda `data` her zaman yazılır; hata `data`'sı yalnız varsa yazılır (`null` ise yazılmaz); bilinmeyen alanlar zaten modelde tutulmadığı için yazılmaz. Geçersiz mesaj (id aralık dışı, boş `method`/`event`/hata kodu) ve JSON'a çevrilemeyen değer (`DateTime`, `Object`) → `RcProtocolException`.
- **Değiştirilemez gövdeler:** Çözülen `params`/`data` her zaman `Map.unmodifiable` (alan eksik olsa da) — eskiden eksikse `const {}`, varsa değiştirilebilir map dönüyordu (Faz 0 küçük bulgusu).

### `src/protocol/limits.dart`

- `kMaxMessageBytes` (1 MiB), `kMaxDepth` (64). `checkDepth` ham metinde dize dışındaki `{`/`[` sayar ve `jsonDecode`'dan **önce** çalışır; Go'daki `checkDepth` ile aynı algoritma. Böylece 5000 derinlikli bir mesaj `==`/`hashCode`/`encodeMessage` içinde `StackOverflowError` (yakalanamayan `Error`) yerine tipli `RcProtocolException` üretir.

### `src/pairing/sas.dart`

- `computeCommitment(na)`, `computeSas(na:, nc:, fingerprint:, clientId:)` — `protocol/README.md` §6; `package:crypto` (`sha256`, `Hmac`). `test/pairing/sas_test.dart` Go ve Python başvurusuyla aynı vektörleri kullanır.
- **Bilinen sınırlama:** Web hedefinde (JavaScript) `int` 2^53 üstünde hassasiyet kaybeder; proje web hedeflemiyor.

### `src/protocol/error_codes.dart`

- `RcErrorCode` — protokoldeki 8 hata kodu `static const String` olarak. Kod içinde string yerine bu sabitler kullanılır.

### Testler — `test/protocol/vectors_test.dart`

- Depo kökündeki `protocol/vectors/valid` ve `invalid` dosyalarını okur (test çalışma dizini paket köküdür, yol `../../protocol/vectors`).
- Her geçerli vektör: tür doğru mu, kanonik kodlama doğru mu, gidiş-dönüş aynı mı. Her geçersiz vektör: `RcProtocolException` fırlatılıyor mu. Vektör sayıları (12/21, SAS 3) da kontrol edilir; yeni vektör eklenince sayı güncellenir.
- Aynı vektörleri Go tarafı (`windows-agent/internal/protocol`) da çalıştırır — iki dilin protokolden sapması böylece yakalanır.

## Değişiklik Geçmişi

| Tarih | Faz/Adım | Değişiklik |
|---|---|---|
| 2026-12-11 | Faz 0 / Task 4 | Paket oluşturuldu; protokol v1 mesaj zarfı ve vektör testleri |
| 2026-12-11 | Faz 1 / Task 3 | Derinlik/boyut sınırları, kodlayıcı doğrulaması, değiştirilemez gövdeler, SAS/taahhüt |
