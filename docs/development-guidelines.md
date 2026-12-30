# Geliştirme Kuralları

Bu kurallar kullanıcı tarafından belirlenmiştir ve her adımda uygulanır.

## 1. Git

- **Faz başına branch:** Her faz `main`'den açılan kendi branch'inde geliştirilir. Ad biçimi: `phase-<N>-<short-name>` (örn. `phase-1-connection`). Branch adları [README](README.md) faz tablosunda yazılıdır.
- **Adım başına commit:** Faz planındaki her adım bitince bir commit atılır. Yarım kalmış, derlenmeyen veya testleri kırık kod commit edilmez.
- **Commit mesajı biçimi:** Conventional Commits, kapsam olarak proje adı:
  ```
  feat(windows-agent): eşleştirme kodunu üret
  fix(mobile-app): ekran döndürmede çözünürlüğü güncelle
  docs(faz-1): adım 3 tamamlandı olarak işaretle
  test(rc_core): mesaj ayrıştırıcı için test vektörleri
  ```
  Türler: `feat`, `fix`, `refactor`, `test`, `docs`, `chore`, `build`.
- ⚠️ **ÖNEMLİ: Hiçbir commit mesajında Claude / yapay zekâ etiketi (`Co-Authored-By: Claude ...`, "Generated with ..." vb.) yer almaz.**
- **Commit ve push (2026-12-22'den itibaren):** Çalışma dalında (faz ya da özellik dalı) commit ve push için kullanıcı onayı gerekmez.
- ⚠️ **ÖNEMLİ: `test` ve `main` dallarına merge ve push, kullanıcının açık onayı olmadan yapılmaz.** Faz bitince durum "👀 Gözden geçirmede" yapılır, kullanıcıya sunulur; onay gelirse merge edilir.
- **Merge sırası (Faz 5'ten itibaren, 2026-12-17):** faz dalı önce `test` dalına, ardından `test` → `main` merge edilir. `main`'e faz dalından doğrudan merge yapılmaz; yeni faz dalı güncel `main`'den açılır. Her iki merge ve push için de kullanıcı onayı gerekir.

## 2. Çevik Çalışma

- Her faz sonunda **çalışan, kullanıcının deneyebileceği** bir çıktı olur.
- Faz sonunda kullanıcıyla gözden geçirme yapılır; notlar faz dosyasının "Gözden geçirme" bölümüne yazılır. Sonraki fazın önceliği/kapsamı gerekirse burada yeniden belirlenir.
- Her fazın ayrıntılı uygulama planı (görevler, adımlar, testler) o faz başlarken kendi `docs/phases/phase-<N>-*.md` dosyasına yazılır; gidişat bu dosyadaki kutucuklardan izlenir.
- Adımlar küçük tutulur (bir adım ≈ tek bir anlamlı değişiklik, birkaç saatten uzun sürmez).
- Testler adımın parçasıdır; mümkün olan yerde önce test yazılır.
- Kapsam değişirse önce tasarım dokümanı ve [ADR](adr/README.md) kayıtları güncellenir, sonra kod.

## 3. Dokümantasyon (her adımda)

Bir adımın commit'i şunları da içerir:

1. **Faz dosyası** (`docs/phases/phase-<N>-*.md`): adımın kutucuğu işaretlenir, gerekirse not düşülür.
2. **Kod açıklaması** (`<proje>/docs/code-overview.md`): değişen kodun açıklaması güncellenir (aşağıdaki şablon).
3. **README durum tablosu** (`docs/README.md`): faz durumu/aktif branch değiştiyse.
4. **ADR** (`docs/adr/`): yeni bir mimari karar alındıysa şablonla yeni ADR yazılır, `adr/README.md` dizinine eklenir.
5. **Promptlar** (`docs/prompts/sessions/`): kullanıcı yön veren bir prompt yazdıysa, prompt ve sonucu oturum dosyasına eklenir. Görev bir asistan görevi ise (`docs/prompts/tasks/`), görev dosyasının durumu ve "Sonuç" bölümü güncellenir.

### Arayüz yazıları (6.6.7)

- Başlık yetiyorsa açıklama yok. Varsa en çok iki kısa cümle.
- Noktalı virgül, uzun çizgi ve parantez içi ek bilgi yok.
- Nasıl çalıştığı değil, ne olacağı yazılır. Hitap "siz"dir.
- Silme, parola ve izin uyarıları kalır. Bir şey kaybolacaksa açıkça yazılır.
- İngilizcesi aynı anlamda ve aynı sadeliktedir.

## 4. Kod Açıklaması Şablonu (`<proje>/docs/code-overview.md`)

```markdown
# <Proje adı> — Kod Açıklaması

## Özet
- Projenin ne yaptığı (2-3 cümle)
- Nasıl çalıştırılır / derlenir / test edilir
- Klasör yapısı (tek satırlık açıklamalarla)
- Ana akış: bir istek/olay sistemden nasıl geçer (kısa)

## Detaylı
### <Modül / paket / dosya grubu>
- Sorumluluğu
- Önemli tipler ve fonksiyonlar — ne yaptıkları, neden böyle yazıldıkları
- Dışa bağımlılıkları ve kullandığı kütüphaneler (neden seçildi)
- Bilinen sınırlamalar / dikkat edilmesi gerekenler

## Değişiklik Geçmişi
| Tarih | Faz/Adım | Değişiklik |
|---|---|---|
```
