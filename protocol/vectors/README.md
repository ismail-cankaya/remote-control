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

Sayılar: `valid/` = 12, `invalid/` = 21, `sas/` = 3. Vektör eklenince testlerdeki sayılar da güncellenir.

## `sas/<ad>.json`

```json
{ "description": "…", "na": "<hex>", "nc": "<hex>", "fingerprint": "<hex64>", "clientId": "…", "commitment": "<hex>", "sas": "123456" }
```

- `computeCommitment(na)` = `commitment`, `computeSas(na, nc, fingerprint, clientId)` = `sas` olmalıdır ([§6](../README.md#6-sas-ve-taahhüt-algoritması)).
- Başvuru: `python protocol/tools/sas_reference.py --check`.
