# ADR-0016: Dokümantasyon yapısı ve İngilizce adlandırma

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-10
- **Karar veren:** Kullanıcı

## Bağlam
Projenin gidişatı `docs/` klasöründen takip edilecek; her projenin kodu özet + detaylı anlatılacak.

## Karar
- Klasör ve dosya adları standart İngilizce; içerik Türkçe.
- Ana `docs/`: `README.md` (durum panosu), `design/`, `phases/`, `prompts/sessions/` (kullanıcı promptları), `prompts/tasks/` (yapay zekâ asistanı görevleri), `reports/`, `adr/`, `development-guidelines.md`.
- Depo kökünde `AGENTS.md` (+ onu içe aktaran `CLAUDE.md`): yeni gelen her asistanı `docs/prompts/tasks/` ve kurallara yönlendirir.
- Her projenin kodu kendi `docs/code-overview.md` dosyasında (Özet / Detaylı / Değişiklik Geçmişi); kodla aynı commit'te güncellenir.
- Branch adları İngilizce: `phase-<N>-<short-name>`.

## Sonuçlar
- Olumlu: Kod açıklaması kodla birlikte yaşar; gidişat tek yerden izlenir.
