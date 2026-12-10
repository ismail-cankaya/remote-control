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

Sayılar: `valid/` = 9, `invalid/` = 13. Vektör eklenince testlerdeki sayılar da güncellenir.
