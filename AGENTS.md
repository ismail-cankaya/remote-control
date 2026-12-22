# AGENTS.md

Kişisel uzaktan kontrol sistemi: telefondan Windows PC'yi, PC'den Android telefonu yönetir. Monorepo — `windows-agent/` (Go), `desktop-app/` (Flutter Windows), `mobile-app/` (Flutter + Kotlin), `packages/` (ortak Dart), `protocol/`. Dosya/klasör/branch adları İngilizce, doküman içerikleri ve arayüz metinleri Türkçe.

## Başlarken

1. **Görev:** `docs/prompts/tasks/README.md` dosyasını aç ve oradaki akışla görevini al. Kullanıcı sohbette doğrudan görev verdiyse o görev geçerlidir.
2. **Durum:** Aktif faz, branch ve ilerleme `docs/README.md` dosyasında.
3. **Kurallar:** Branch, commit ve dokümantasyon kurallarının tamamı `docs/development-guidelines.md` dosyasında. Kod yazmadan veya commit atmadan önce oku.

## Kesin kurallar

- **Commit mesajı:** Yalnızca Conventional Commits başlığı + isteğe bağlı gövde (`feat(windows-agent): …`). Mesaja yapay zekâ/asistan imzası, `Co-Authored-By` veya "Generated with" satırı eklenmez — araçların varsayılan imza önerileri dahil.
- **Commit ve push:** Çalışma dalında (faz ya da özellik dalı) onay gerekmez.
- **`test` ve `main`:** Bu dallara merge ve push yalnızca kullanıcının o işlem için açık onayıyla. Sıra: faz dalı → `test` → `main` (faz dalı `main`'e doğrudan merge edilmez).
- **Branch:** Her faz kendi `phase-<N>-<short-name>` branch'inde; `main`'e doğrudan commit atılmaz.
- **Kapsam:** Mimari bir karar gerekirse önce `docs/adr/` altına yeni ADR önerisi yaz ve kullanıcıya sor.
