# windows-agent — Kod Açıklaması

## Özet

- **Ne yapar:** PC'yi kontrol edilebilir kılan Windows ajanı. İki ikili dosyadan oluşur ([ADR-0005](../../docs/adr/0005-windows-agent-service-and-session-helper.md)):
  - `rc-service.exe` — SYSTEM olarak çalışan Windows servisi; ağa açılan tek kapı (Faz 1+), güç/dosya/işlem işleri.
  - `rc-session.exe` — servis tarafından kullanıcı oturumunda başlatılan yardımcı; ekran, giriş, ses, tepsi simgesi (Faz 2+).
- **Şu anki kapsam (Faz 0):** Go modülü, protokol v1 mesaj zarfı (`internal/protocol`), sürüm bilgisi, `rc-session` taslağı.
- **Dil ve kütüphaneler:** Go ([ADR-0006](../../docs/adr/0006-go-for-windows-agent.md)), yalnızca standart kütüphane.
- **Çalıştırma:**
  ```powershell
  cd windows-agent
  .\scripts\build.ps1          # go vet + go test + go build -o bin/ ./cmd/...
  .\bin\rc-session.exe --version
  ```
- **Klasör yapısı:**
  ```
  cmd/rc-session/      # oturum yardımcısı giriş noktası
  internal/protocol/   # protokol v1 mesaj zarfı (Decode/Encode) + vektör testleri
  internal/version/    # ikili dosyaların sürümü
  scripts/build.ps1    # vet + test + build (UTF-8 BOM'lu: Windows PowerShell 5.1 için)
  bin/                 # derleme çıktısı (git'e girmez)
  ```

## Detaylı

### `internal/protocol`

- **Sorumluluk:** WebSocket'ten gelen JSON metnini tipli bir `Message`'a çevirmek ve geri kodlamak. Sözleşme depo kökündeki `protocol/README.md`; aynı vektörleri Dart tarafı (`packages/rc_core`) da test eder.
- **`Message` yapısı:** Dört mesaj türü tek bir yapıda, hangi alanların anlamlı olduğunu `Kind` (`KindRequest`, `KindResponse`, `KindError`, `KindEvent`) belirler. Dart'taki gibi ayrı tipler yerine tek yapı seçildi: Go'da sealed tip yok, arayüz + tip anahtarı daha fazla kod üretir ve WebSocket işleyicisinde zaten `switch m.Kind` yazılacak.
- **`Params`, `Result`, `Data` → `json.RawMessage`:** Zarf, gövdeleri çözmez; her metot işleyicisi kendi `params` yapısını çözer. Böylece zarf katmanı metotlardan bağımsız kalır.
- **`Decode`:** Önce `map[string]json.RawMessage`'a çözer — alanın *var olup olmadığını* (`result: null` ile `result` yok farkı) ayırt etmenin yolu budur. Sonra `protocol/README.md` §2'deki sırayı uygular.
- **`id` doğrulaması:** `json.Decoder.UseNumber()` + `strconv.ParseInt` — `1.5`, `1e3`, negatif ve 2^53−1 üstü değerleri reddeder; float64'e dönüşüm olmadığı için büyük id'ler kayıpsızdır.
- **Hatalar:** Tüm doğrulama hataları `ErrInvalidMessage`'ı sarmalar (`errors.Is(err, ErrInvalidMessage)`), mesaj kısmı Türkçe açıklama taşır. Hata kodu sabitleri `Code…` adlarıyla `errors.go`'da.
- **`Encode`:** Kanonik biçim — istekte `params`, olayda `data` boşsa `{}`; yanıtta `Result` boşsa `null`; hata `data`'sı `omitempty`.

### `internal/version`

- `Version = "0.1.0"` — iki ikili dosya ortak kullanır.

### `cmd/rc-session`

- Faz 0 taslağı: `--version` → `rc-session 0.1.0`; bayraksız çalıştırmada "henüz uygulanmadı (Faz 2)" yazıp 0 ile çıkar.

## Değişiklik Geçmişi

| Tarih | Faz/Adım | Değişiklik |
|---|---|---|
| 2026-12-11 | Faz 0 / Task 5 | Go modülü, protokol zarfı, sürüm, rc-session taslağı, build.ps1 |
