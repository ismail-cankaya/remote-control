# Faz 10 — Uygulamalar Menüsü

| | |
|---|---|
| **Branch** | `phase-10-apps-menu` (temel: `release/1.0.0` = `9e06b73`) |
| **Durum** | 👀 Gözden geçirmede (gerçek PC denemesi ve demo açık) — plan ve [ADR-0037](../adr/0037-apps-menu.md) onaylandı (2026-12-22) |
| **Projeler** | `windows-agent`, `protocol`, `packages/rc_core`, `packages/rc_ui` |

## Amaç
Telefondan ya da başka PC'den, Windows PC'deki açık pencereler arasında geçmek ve yüklü uygulama ile oyunları açmak.

## Kabul Ölçütleri (faz sonu demo)
- [ ] Uygulamalar bölümü telefonda ve PC'de kutu ve menü satırı olarak görünüyor; Android hedefinde görünmüyor.
- [ ] Üstte açık pencereler var; dokununca PC'de o pencere öne geliyor (simge durumunda küçültülmüşse de).
- [ ] Altta Başlat menüsü ve Store uygulamaları ile Steam ve Epic oyunları simgeleriyle listeleniyor; Türkçe harflerle aranabiliyor.
- [ ] Listeden seçilen uygulama ve oyun PC'de açılıyor ve Açık bölümünde beliriyor.
- [ ] Kapatma, kaydedilmemiş belgede uygulamanın kendi sorusunu çıkarıyor; iş kaybolmuyor.
- [ ] Yıldızlanan uygulamalar başta ve Genel bakış kutusunda; uygulama yeniden açılınca korunuyor.
- [ ] Oturum kapalıyken, yönetici penceresinde ve eski ajanda anlaşılır davranış var.

## Kapsam Dışı
Android'de uygulama açma, tarayıcı sekmeleri, pencere önizleme resmi, pencereyi taşıma ve boyutlandırma, komut veya argümanla çalıştırma, zorla kapatma (İşlemler'de var).

## Faz Başında Karara Bağlanacaklar
| Konu | Kaynak | Durum |
|---|---|---|
| Üstte açık pencereler ve geçiş, altta yüklü uygulama ve oyunlar | Kullanıcı, 2026-12-22 | ✅ Kullanıcının isteği |
| "Sekmeler arası geçiş" = uygulama pencereleri arasında geçiş | Yorum | ✅ Kabul |
| Önce yalnız Windows; normal kapatma; elle sabitleme | ADR-0037 §1, §7, §9 | ✅ Kabul |
| Kaynaklar, protokol, güvenlik | [ADR-0037](../adr/0037-apps-menu.md) | ✅ Kabul |

# Uygulama Planı

**Global Constraints**
- **Sıra değişikliği (kullanıcı, 2026-12-22):** Faz 9'un `main`'e alınması beklenmez; iş ayrı dalda ilerler ve `release/1.0.0`'a girmez. Task 1 (gerçek PC'de deneme) sona kalır.
- Gerçek Windows'ta doğrulanmamış davranışlar **denenmedi** diye işaretlenir ve tek yerde toplanır ki sonradan kolay değişsin.
- Yeni paket yok. Ağdan gelen değer hiçbir zaman yol, komut ya da argüman olarak kullanılmaz.
- Metinler Türkçe ve ARB'de; renkler `RcColors`'tan; dokunma alanı ≥ 44 px, PC sık listesinde 32 px; durum yalnız renkle anlatılmaz.
- Her görevin commit'i bu dosyadaki kutucuğu ve değişen projenin `docs/code-overview.md`'sini içerir. Push ve merge ayrıca onay ister.
- "Tam doğrulama": dört Dart projesinde `flutter analyze` ve `flutter test`; `windows-agent`'ta `go vet ./...` ve `go test ./...`.

**Review Focus**
1. Kumanda listede olmayan ya da bozuk bir kimlik gönderirse hiçbir şey çalışmaz.
2. Liste eskiyken pencere kapanıp tutamacı başka pencereye verilmişse yanlış pencere kapanmaz.
3. Yavaş tarama veya yanıtsız uygulama yardımcıyı kilitlemez; ses, kilitleme ve ekran onayı çalışmayı sürdürür.
4. Bozuk Steam ya da Epic dosyası yalnız o kaynağı düşürür.
5. Kaldırılan uygulamanın sabitlemesi hata üretmez.

## Protokol taslağı

| Metot | `params` | `result` |
|---|---|---|
| `app.list` | `{refresh?: bool}` | `{ready: bool, apps: [{id, name, source}]}` — `source`: `start` \| `steam` \| `epic`; ilk tarama sürüyorsa `ready: false` ve boş liste, kumanda 1 sn sonra yeniden sorar |
| `app.icons` | `{ids: [..]}` (1–24) | `{icons: {<id>: <PNG, base64>}}` — 48 px; simgesi olmayan yazılmaz, yanıt 512 KiB'ı aşacaksa kalanlar yazılmaz |
| `app.launch` | `{id}` | `{}` — açma isteği Windows'a verildi |
| `window.list` | `{}` | `{windows: [{id, title, app, appId?, active, minimized}]}` |
| `window.activate` | `{id}` | `{}` ya da `permission_denied` |
| `window.close` | `{id}` | `{}` — kapatma istendi; pencere açık kalabilir |

Sınırlar: en çok 2000 uygulama ve 200 pencere; ad ve başlık en çok 260 karakter; kimlik en çok 512. Bilinmeyen kimlik → `invalid_params`. Oturum yok → `unavailable`.

---

### Task 0: Hazırlık
- [x] **Step 1:** ADR-0037 ve plan onayı kaydedilir; dal açılır; başlangıç doğrulaması kaydedilir. Commit `docs(phase-10): faz başladı`

### Task 1: Gerçek PC'de deneme (kullanıcının bilgisayarı gerekir) — kodlamadan sonraya kaldı
Bulut ortamı (Linux ve Wine) bu davranışları göstermez; sonuç tasarımı değiştirebilir. **Denenmedi.**
- [ ] **Step 1:** Küçük deneme programı `windows-agent/cmd/rc-appspike`: `shell:AppsFolder` listesi ve süresi, simge alma, Steam ve Epic listesi, bir uygulamayı açma, bir pencereyi öne getirme ve kapatma. Kullanıcı oturumunda, konsol önde değilken çalıştırılır.
- [ ] **Step 2:** Ölçülür: liste süresi, eksik ve gereksiz kayıtlar, öne getirme başarısı (normal, küçültülmüş, tam ekran oyun, yönetici penceresi).
- [ ] **Step 3:** Sonuçlar buraya ve ADR'ye yazılır. Öne getirme çalışmıyorsa çözüm kullanıcıya sorulur. Deneme programı silinir. Commit `docs(phase-10): uygulama listesi ve pencere geçişi denemesi`

### Task 2: Protokol ve ortak istemci
**Files:** Modify `protocol/README.md`, `packages/rc_core/lib/src/client/` (`pc_models`, `pc_client`, `Cap`); Test `rc_core/test/client/`
- [x] **Step 1:** Kırmızı testler: modeller eksik, fazla ve hatalı alanlarda; `ready: false`; bozuk base64 yalnız o simgeyi düşürür.
- [x] **Step 2:** Uygulama ve şartname (§5.11 `app.*`, §5.12 `window.*`, §8 yardımcı metotları). Commit `feat(rc_core): uygulama ve pencere istemcisi`

### Task 3: Uygulama kaynakları (Go)
**Files:** Create `windows-agent/internal/apps/` (`apps.go`, `steam.go`, `epic.go`, `start_windows.go`) ve testleri
**Produces:** `type App struct { ID, Name, Source string }`; `type Source interface { List(ctx) ([]App, error); Launch(id string) error }`; `func Merge(lists ...[]App) []App`
- [x] **Step 1:** Kırmızı testler (örnek dosyalarla): Steam birden çok kütüphane, yarım kalmış kurulum, bozuk dosya, sayısal olmayan kimlik; Epic oyun ve eklenti ayrımı, eksik alan; birleştirmede yineleme, eleme kuralları, Türkçe sıralama; sınırlar.
- [x] **Step 2:** Uygulama. Kabuk çağrıları kendi COM iş parçacığında çalışır; dosyalar boyut sınırıyla okunur. Commit `feat(windows-agent): yüklü uygulama ve oyun listesi`

### Task 4: Pencereler (Go)
**Files:** Create `windows-agent/internal/winlist/` (`filter.go`, `winlist_windows.go`) ve testleri
- [x] **Step 1:** Kırmızı testler: süzme kuralı (gizli, araç penceresi, sahipli, başka masaüstünde gizlenmiş, başlıksız); kimlik biçimi; tutamaç aynı ama işlem farklıysa ret; yanıtsız pencerede beklenmez.
- [x] **Step 2:** Uygulama: listeleme, öne getirme (Task 1'de seçilen yöntem), `WM_CLOSE`. Commit `feat(windows-agent): açık pencereler, geçiş ve kapatma`

### Task 5: Yardımcı ve servis
**Files:** Modify `internal/helper/helper.go`, `cmd/rc-session`, `internal/server/pc.go` ve testleri
- [x] **Step 1:** Kırmızı testler: eşleşmemiş bağlantı `unauthorized`; oturum yok `unavailable`; yetenekler; parametre sınırları; yavaş tarama sürerken `session.lock` yanıtlanır; aynı anda iki tarama başlamaz; günlükte pencere başlığı yok.
- [x] **Step 2:** Uygulama: tarama arka planda bir kez yapılır, sonuç bellekte tutulur, `refresh` ile yenilenir. Commit `feat(windows-agent): app ve window metotları`

### Task 6: Uygulamalar sayfası
**Files:** Create `rc_ui/lib/src/screens/device/apps_page.dart`, `state/apps_providers.dart`; Modify `nav/device_sections.dart`, `state/agent_session.dart`, `test/fakes.dart`, ARB; Test `test/apps_page_test.dart`
- [x] **Step 1:** Kırmızı testler: Açık bölümü sayfa görünürken 3 sn'de bir yenilenir, görünmezken durur; dokununca geçiş; açma sonrası liste yenilenir; art arda dokunma iki kez açmaz; arama ("ı/i" ve "İ" dahil); tarama sürerken durum yazısı; hata ve oturumsuz durum; simge yalnız görünen satırlar için istenir.
- [x] **Step 2:** Uygulama. Telefonda geçişten sonra bildirimde **Ekranı aç** düğmesi çıkar. Commit `feat(rc_ui): Uygulamalar sayfası`

### Task 7: Kapatma, sabitleme ve kutular
**Files:** Modify `apps_page.dart`, `state/app_prefs.dart`, `phone_overview.dart`, `pc_overview.dart`; Test ilgili test dosyaları
- [x] **Step 1:** Kırmızı testler: kapatma sonrası pencere durursa "PC'de yanıt bekliyor olabilir" yazısı; sabitleme cihaz başına, en çok 24; kaldırılmış uygulama sessizce atlanır; cihaz silinince kaydı da silinir; telefon kutusu "n açık", PC kutusu sabitlenenler ve açık pencereler.
- [x] **Step 2:** Uygulama. Commit `feat(rc_ui): uygulama sabitleme, kapatma ve Genel bakış kutusu`

### Task 8: Erişilebilirlik, kılavuz ve doğrulama
- [x] **Step 1:** Yeni sayfa a11y, büyük yazı ve görsel testlere eklenir; PC'de Tab, ok ve Enter ile kullanılır.
- [ ] **Step 2:** `docs/user-guide.md` ✅, tam doğrulama ✅ (aşağıda). Açık: sürüm numarası (`0.10.0` geçersiz; 1.0.0 yayımlandıktan sonra verilir), `flutter build windows`, `flutter build apk --release` (imza anahtarı yalnız kullanıcıda).
- [x] **Step 3:** Bağımsız inceleme; bulgular testle düzeltilir. Commit `docs(phase-10): kılavuz, sürüm 0.10.0 ve doğrulama`

### Task 9: Demo (kullanıcıyla)
- [ ] **Step 1:** Kabul ölçütleri telefonda ve ikinci PC'de denenir; Steam, Epic ve Store'dan birer uygulama, yönetici penceresi, kilitli ekran, 0.9.0 ajan.
- [ ] **Step 2:** Kapanış belgeleri; merge ve push yalnız kullanıcı onayıyla.

---

## İlerleme Notları
- **2026-12-22 — Plan yazıldı.** Kod yazılmadı; ADR-0037 ve plan kullanıcı onayını bekliyor.
- **2026-12-22 — Plan onaylandı ve faz başladı.** Kullanıcı: "İkisi de onaylı", sonra "Evet, Faz 10'a başla".
- **2026-12-22 — Task 2–8 kodlandı (bulut).** Doğrulama: rc_core 196, rc_ui 393, mobile-app 24, desktop-app 18 test geçti (1 bilinen Linux hatası: `download_sink_windows_test`). Go `vet` temiz; yeni paketlerin testleri Linux'ta ve Wine'da geçti, `internal/server`'da yalnız Faz 10 öncesinden bilinen Wine hatası var (`TestProcessListReturnsProcesses`). Hata ayıklama APK'sı derlendi.
- **2026-12-22 — Bağımsız inceleme:** 11 bulgu düzeltildi: eskimiş pencerede yanlış "güncelleyin" iletisi, takılı kalan tarama yazısı, geçici hatada kaybolan simgeler, soru gösteren pencereye ikinci kapatma, okunamayan kaynağın listeyi silmesi, kabuk pencereleri ve küçük dayanıklılık düzeltmeleri.
- **Denenmedi (gerçek Windows, Task 1):**
  - Başlat menüsü/Store listesi, süresi ve eleme kuralları; simgeler
  - Steam ve Epic oyunlarının listesi ve açılması; uygulamanın önde açılması
  - Pencereyi öne getirme (normal, küçültülmüş, tam ekran oyun, açık soru). Yöntemler tek yerde: `internal/winlist/winlist_windows.go` `foregroundMethods` ve `shellcom.AllowForeground`
  - Yönetici penceresi ve kilitli ekran; `flutter build windows`
  - Wine'da Not Defteri ile açma, listeleme, öne getirme ve kapatma çalıştı.

## Gözden Geçirme
