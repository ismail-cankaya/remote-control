# ADR-0064: Bilgisayarda SQLite veritabanı

- **Durum:** Kabul (3.0.0)
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (plan); ayrıntılar öneridir

## Bağlam
Günlük, mesaj ve kullanım kayıtları sürekli büyür. JSON dosyaları her değişiklikte baştan yazılır.

## Karar
1. `%ProgramData%\RemoteControl\data.db`; klasör yalnız SYSTEM ve yöneticilere açıktır.
2. Sürücü `modernc.org/sqlite`: saf Go, C derleyicisi gerekmez.
3. **Şema numarası modül başınadır** (`schema_versions`). Modül yalnız kendi tablolarını değiştirir. Kurulu olandan yeni şema görülürse o modül kapalı kalır, veri silinmez.
4. `config.json`, `paired.json` ve `automations.json` yerinde kalır.
5. Veritabanı açılamazsa hizmet çalışır; Yönetici Modu isteyen işler kapalı kalır.

## Değerlendirilen Alternatifler
- **mattn/go-sqlite3:** derlemeye C derleyicisi ekler.
- **JSON satırları:** sorgu, silme ve özet zinciri için elle dizin gerekir.

## Sonuçlar
- Olumlu: işlem bütünlüğü ve hızlı sorgu.
- Olumsuz: hizmet dosyası büyür (ölçüm aşağıda).
- Etkilenen projeler: `windows-agent`.

## Ölçüm
- `rc-service.exe` önce: 15.029.248 bayt. 3.0.0'da 19.010.560 bayt (+3,8 MB).
- Dosya açılışı: ortalama 1,3 ms (geliştirme bilgisayarı, `BenchmarkOpen`).
