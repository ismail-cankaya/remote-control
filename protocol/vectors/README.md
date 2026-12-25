# Test Vektörleri

Protokolü uygulayan her dilin (Go, Dart, Kotlin) testleri bu dosyaları okur. Bir vektörü değiştirmek protokolü değiştirmektir: tüm uygulamaların testleri aynı commit'te geçmelidir.

## `valid/<ad>.json`

```json
{ "description": "…", "kind": "request|response|error|event", "message": { … }, "canonical": { … } }
```

- `message` çözülünce `kind` türünde bir mesaj vermelidir.
- Mesaj yeniden kodlanınca `canonical` ile JSON olarak eşit olmalıdır; `canonical` yoksa `message` ile.
- Kodla → çöz → kodla gidiş-dönüşü aynı kanonik JSON'u üretmelidir.

## `invalid/<ad>.json`

```json
{ "description": "…", "raw": "<ham metin>" }
```

- `raw` çözülmeye çalışıldığında uygulama tipli bir "geçersiz mesaj" hatası vermelidir (çökme değil).

Sayılar: `valid/` = 54, `invalid/` = 21, `sas/` = 3, `input/` = 6, `input/windows/` = 1, `input/invalid/` = 9. Vektör eklenince testlerdeki sayılar da güncellenir.

## `sas/<ad>.json`

```json
{ "description": "…", "na": "<hex>", "nc": "<hex>", "fingerprint": "<hex64>", "clientId": "…", "commitment": "<hex>", "sas": "123456" }
```

- `computeCommitment(na)` = `commitment`, `computeSas(na, nc, fingerprint, clientId)` = `sas` olmalıdır ([§6](../README.md#6-sas-ve-taahhüt-algoritması)).
- Başvuru: `python protocol/tools/sas_reference.py --check`.

## `input/<ad>.json` ve `input/invalid/<ad>.json`

Giriş DataChannel mesajları ([§10](../README.md#10-giriş-datachannelı-input)).

```json
{ "description": "…", "message": { "t": "move", "x": 0.5, "y": 0.5 } }
{ "description": "…", "raw": "<ham metin>" }
```

- `input/` mesajları ayrıştırılabilmeli ve aynı JSON'a yeniden kodlanabilmelidir.
- `input/windows/` mesajları yalnız Windows ajanında geçerlidir (Go ve Dart testleri okur); Android ajanı yok sayar.
- `input/invalid/` metinleri yok sayılmalıdır (hata ya da çökme değil).

## `scan_codes.json`

W3C `KeyboardEvent.code` → set 1 scancode (E0 önekliyse `+ 256`). Ajanın tuş tablosu (`windows-agent/internal/screen/input/keys.go`) ile kumandanın klavye yakalama tablosu (`rc_ui` `kScanCodes`) bununla birebir aynı olmalıdır.

## `gamepad.json`

Oyun kolu DataChannel'ının ikili mesajları ([§11](../README.md#11-oyun-kolu-datachannelı-gamepad)), onaltılık yazımla. Go (`internal/gamepad`) ve Dart (`rc_core`) testleri okur: `reports` alanlarıyla aynı çözülür/kodlanır, `invalid` yok sayılır, `rumble` titreşim mesajıdır.

## `update/`

İmzalı sürüm bildirimi ([ADR-0094](../../docs/adr/0094-in-app-update.md)). `update.json` = `{ "manifest": "<JSON metni>", "signature": "<base64>" }`; imza, `manifest` metninin UTF-8 baytlarının SHA256withRSA imzasıdır. `public_key.txt` base64 SPKI'dır. Yalnız bu örnek için üretilmiş, sonra silinmiş bir anahtarla `installer/ReleaseTool.java` yazdı; Go ve Kotlin okur.
