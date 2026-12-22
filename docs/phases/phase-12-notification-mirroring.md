# Faz 12 — Bildirim Yansıtma

| | |
|---|---|
| **Branch** | `phase-12-notification-mirroring` (temel: `phase-11-clipboard-sharing` = `0f00139`) |
| **Durum** | 👀 Gözden geçirmede — kod bitti, görev 8–9 açık; plan ve [ADR-0039](../adr/0039-notification-mirroring.md) onaylandı (2026-12-22) |
| **Projeler** | `mobile-app`, `desktop-app`, `windows-agent` (yalnız yetenek), `protocol`, `packages/rc_core`, `packages/rc_ui` |

## Amaç
Telefona gelen bildirimi Windows PC'de görmek ve oradan kapatmak.

## Kabul Ölçütleri (faz sonu demo)
- [ ] Telefona gelen mesajın bildirimi, uygulama penceresi kapalıyken (saat yanında) PC'de çıkıyor.
- [ ] Uyarıya tıklayınca telefonun **Bildirimler** bölümü açılıyor.
- [ ] PC'den **Kapat** telefonda da kapatıyor; telefonda kapatılan PC listesinden düşüyor.
- [ ] Müzik ve indirme bildirimi PC'yi rahatsız etmiyor.
- [ ] Telefonda bir uygulama kapatılınca onun bildirimleri gelmiyor.
- [ ] İki anahtardan biri kapalıysa hiçbir bildirim gelmiyor.
- [ ] Wi-Fi kesilip gelince yansıtma kendiliğinden sürüyor; eski bildirimler yeniden uyarı çıkarmıyor.
- [ ] Günlüklerde bildirim içeriği yok.

## Kapsam Dışı
PC'den yanıtlama, bildirim düğmeleri ve resimleri, geçmiş, PC → telefon ve telefon → telefon yansıtma, arama yanıtlama, uygulama kapalıyken (Çıkış) bildirim alma.

## Kararlar
| Konu | Öneri | Durum |
|---|---|---|
| Pencere kapatılınca | Yansıtma açıksa saat yanına iner, bağlantı sürer (ADR §3) | ✅ |
| PC'den ne yapılabilir | Yalnız kapatma; yanıtlama sonra (ADR §6) | ✅ |
| Hangi uygulamalar | Hepsi gelir, telefonda tek tek kapatılır (ADR §5) | ✅ |
| İlk hâl | İki anahtar da kapalı (ADR §2) | ✅ |

# Uygulama Planı

**Global Constraints**
- Kod, ADR-0039 ve bu plan onaylanınca başlar. Yeni paket yok.
- Bildirim içeriği günlükte, hata metninde, `toString` ve test çıktısında yer almaz, diske yazılmaz.
- Gerçek telefonda ya da Windows'ta doğrulanmamış davranış **denenmedi** diye işaretlenir.
- Metinler Türkçe ve ARB'de; renkler `RcColors`'tan; dokunma alanı ≥ 44 px; durum yalnız renkle anlatılmaz.
- Her görevin commit'i bu dosyadaki kutucuğu ve değişen projenin `docs/code-overview.md`'sini içerir. Push ve merge ayrıca onay ister. İş `release/1.0.0`'a girmez.
- "Tam doğrulama" Faz 11 ile aynıdır.

**Review Focus**
1. Anahtarlardan biri kapalıyken hiçbir içerik telefondan çıkmaz (denetim ajandadır).
2. Gizli, süren, özet ve kapatılmış uygulamanın bildirimi gönderilmez.
3. Eşleştirmesi iptal edilen kumandanın aboneliği hemen biter.
4. Yavaş ya da kopuk kumanda ajanı durdurmaz; bekleyen olaylar sınırlıdır.
5. Yeniden bağlanınca eski bildirimler yeniden uyarı çıkarmaz.
6. Yansıtma kapalıyken uygulamanın kapanışı bugünkü gibidir; arkada işlem kalmaz.

## Protokol taslağı

Kesin hâli: `protocol/README.md` §5.14.

| Metot | `params` | `result` |
|---|---|---|
| `notification.subscribe` | `{on: bool}` | `{}` |
| `notification.list` | `{}` | `{items: [Bildirim]}` (en çok 100, yeniden eskiye) |
| `notification.dismiss` | `{key}` | `{}`; bildirim artık yoksa da `{}` |
| `notification.icons` | `{packages: [..]}` (en çok 24) | `{icons: {paket: base64 PNG \| null}}` |

- `Bildirim`: `{key, package, app, title, text, time, silent, clearable}`. `title` ve `text` boş olabilir; `text` en çok 4 KiB. Liste 1 MiB'ı aşarsa eskiler düşer.
- Olaylar: `notification.posted` (`Bildirim`; aynı `key` güncellemedir), `notification.removed` `{key}`.
- Telefonda anahtar kapalıysa `permission_denied` `{reason: "notifications_not_allowed"}`; Android erişimi yoksa `{reason: "notification_access"}`.
- Yetenek `notification.read`: `available`, `no_permission`, `unsupported` (Windows ajanı).

---

### Task 0: Hazırlık
- [x] **Step 1:** Onay kaydedilir (ADR "Kabul", `docs/README.md`, oturum günlüğü). Commit `docs(phase-12): faz başladı`

### Task 1: Protokol ve ortak istemci
**Files:** Modify `protocol/README.md`, `protocol/vectors/`, `packages/rc_core/lib/src/client/`, `windows-agent/internal/server/pc.go` (yetenek)
- [x] **Step 1:** Kırmızı testler: model, eksik alan, sınırlar, olaylar, `toString`'de içerik yok.
- [x] **Step 2:** Uygulama ve şartname. Commit `feat(rc_core): bildirim istemcisi`

### Task 2: Android ajanı — süzme ve abonelik
**Files:** Create `agent-core/…/notify/` (`NotificationHub`, `NotificationRouter`); Test `agent-core`
- [x] **Step 1:** Kırmızı testler: süzme kuralları; uygulama kapatma; güncelleme ve kaldırma; abone olmayana olay yok; iptal ve kopma; yavaş kumanda; liste sınırı; içerik günlükte yok.
- [x] **Step 2:** Uygulama. Commit `feat(mobile-app): bildirim süzme ve abonelik`

### Task 3: Android dinleyici ve izin
**Files:** Create `app/…/agent/RcNotificationListener.kt`; Modify manifest, `AgentPrefs`, `PermissionWatcher`, `AgentChannel`, `permissions_screen.dart`, `agent_header.dart`
- [x] **Step 1:** Dinleyici yalnız anahtar açıkken veri tutar; erişim geri alınınca liste silinir ve yetenek yayılır.
- [x] **Step 2:** Erişim ayarlarında **Bildirim paylaşımı** anahtarı ve uygulama listesi; testler. Commit `feat(mobile-app): bildirim erişimi ve paylaşım ayarı`

### Task 4: PC'de arka plan bağlantısı
**Files:** Create `rc_ui/lib/src/state/notification_mirror.dart`; Modify `app_prefs.dart`, `panel_providers.dart`; Test sahte oturumla
- [x] **Step 1:** Kırmızı testler: yalnız açık telefonlar bağlanır; cihaz sayfasıyla aynı bağlantı paylaşılır; kopunca yeniden bağlanma; kalıcı hatada durma; ilk listede uyarı yok; toplama; içeriği gizleme.
- [x] **Step 2:** Uygulama. Commit `feat(rc_ui): bildirim yansıtma bağlantısı`

### Task 5: Windows uyarısı ve bildirim alanı simgesi
**Files:** Create `desktop-app/windows/runner/tray.{h,cpp}` ve testi; Modify `flutter_window.cpp`, `main.cpp`; Create `desktop-app/lib/tray_windows.dart`
- [x] **Step 1:** Simge, menü (**Aç**, **Çıkış**), uyarı, tıklama; Gezgin yeniden başlayınca simge geri gelir; pencereyi kapatma yalnız yansıtma açıkken gizler; ikinci kez açılınca var olan pencere öne gelir; **Windows açılınca başlat**.
- [x] **Step 2:** Uzun metin yarım karakter bırakmadan kesilir; testler Wine'da. Commit `feat(desktop-app): bildirim alanı simgesi ve uyarı`

### Task 6: Arayüz
**Files:** Create `rc_ui/lib/src/screens/device/notifications_page.dart`; Modify `device_sections.dart`, genel bakış, ayarlar, ARB
- [x] **Step 1:** Kırmızı testler: liste, **Kapat**, boş liste, izin yok, eski ajan, telefon başına anahtar.
- [x] **Step 2:** Uygulama; a11y, büyük yazı ve görsel testlere eklenir. Commit `feat(rc_ui): Bildirimler bölümü`

### Task 7: Kılavuz, doğrulama ve inceleme
- [x] **Step 1:** `docs/user-guide.md`; tam doğrulama; hata ayıklama APK'sı. Commit `docs(phase-12): bildirim kılavuzu ve doğrulama`
- [x] **Step 2:** Bağımsız inceleme; bulgular testle düzeltilir.

### Task 8: Gerçek cihazda deneme (kullanıcının PC'si ve telefonu gerekir)
- [ ] **Telefon:** mağaza dışı APK'ya bildirim erişimi verilebiliyor mu; doğrulama kodu bildirimi; yeniden başlatma sonrası dinleyici; bir günlük pil etkisi.
- [ ] **PC:** `flutter build windows`; uyarı, Rahatsız Etmeyin, tam ekran oyun, kilit ekranı, oturum açılışında başlama, Gezgin'in yeniden başlaması.
- [ ] **Pil (karar gerekir):** her eşleşmiş bağlantı telefonda `PARTIAL_WAKE_LOCK` tutar (`WakeGuard`); yansıtma bunu gün boyu sürdürür. Ölçülür; kabul edilemezse kilidin yalnız istek sürerken tutulması ADR ile önerilir.
- [ ] **Diğer:** grup özeti kalıyor mu; uygulama adı ve simgesi doğru mu; Windows uyarısı Bildirim Merkezi'nde kalıyor mu; uygulama saat yanındayken kurulum güncellemesi ve kaldırma; başka yönetici hesabıyla kaldırma (Run kaydı kullanıcıda kalabilir).

### Task 9: Demo (kullanıcıyla)
- [ ] **Step 1:** Kabul ölçütleri denenir. **Step 2:** Kapanış belgeleri; merge ve push yalnız kullanıcı onayıyla.

---

## İlerleme Notları
- **2026-12-22 — Plan yazıldı.** Kod yazılmadı. Android kısıtları resmî belgelerden, Windows sayfaları GitHub kaynağından okundu. Doğrulanamayan: mağaza dışı uygulamada bildirim erişimi (Task 8).
- **2026-12-22 — Onay.** Kullanıcı planı ve dört öneriyi onayladı.
- **2026-12-22 — Kod bitti (görev 1–7).** Bağımsız incelemenin dar bulguları testleriyle düzeltildi. Windows uygulaması derlenmedi: `tray` Wine'da çalıştırıldı, `flutter_window.cpp` ve `main.cpp` yalnız sözdizimi denetiminden geçti, kurulum betiği derlenmedi. Android `app` modülündeki dinleyicinin birim testi yok; APK derlendi, telefonda denenmedi. Açık: görev 8 ve 9.

## Gözden Geçirme
