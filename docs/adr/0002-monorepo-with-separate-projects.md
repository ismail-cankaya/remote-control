# ADR-0002: Ayrı projeler, tek depo (monorepo)

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-10
- **Karar veren:** Kullanıcı (ayrı projeler) / Öneri (tek depo)

## Bağlam
Kullanıcı servis, masaüstü arayüz ve mobil tarafın ayrı projeler olmasını istedi; ayrıca her faz için bir branch kuralı koydu.

## Karar
Projeler tek git deposunda ayrı klasörlerdir: `windows-agent/`, `desktop-app/`, `mobile-app/`, `packages/rc_core/`, `packages/rc_ui/`, `protocol/`, `installer/`. Her proje kendi bağımlılıkları, derlemesi, testleri ve `docs/code-overview.md` dosyasıyla bağımsızdır.

## Değerlendirilen Alternatifler
- **Her proje ayrı GitHub deposu:** Protokol değişikliği üç depoda eşzamanlı değişiklik gerektirir; faz başına branch üç depoda açılıp birlikte birleştirilmek zorunda kalır. Ayrı ekipler/sürüm takvimleri olmadığı için getirisi yok.

## Sonuçlar
- Olumlu: Protokol + uygulama değişiklikleri tek commit'te tutarlı; tek faz branch'i.
- Olumsuz: CI kurulursa yol filtreleri gerekir.
