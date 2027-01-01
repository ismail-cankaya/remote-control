# Remote Control — Proje Dokümantasyonu

Projenin gidişatı buradan takip edilir. Her adımda bu klasördeki ilgili dosyalar güncellenir.

## Güncel Durum

| Alan | Değer |
|---|---|
| Aktif faz | [7.x sürümleri](phases/releases-7.0.md) — 🚧 Denetlediklerim (7.0.0), kişi seçerek bilgisayarı verme (7.1.0), inerken oynayan video (7.2.0), fotoğrafın önce küçük hali (7.2.1), ana sayfadaki tuşları düzenleme (7.3.0), ayar kilidi (7.4.0), kendi hesabını verirken kilit (7.4.1), izin isteme ve kurtarma kodu (7.4.2), Android telefonda ayar kilidi (7.4.3), Ayarlarla birlikte seçilen işlevler de kilitlenir (7.4.4), Kilitli cihazda yalnız kilit ekranı kalır (7.4.5), Telefona günlük süre ve kullanım saati başka cihazdan konur (7.5.0), İki bilgisayarda geçen süre tek günlük süreden düşer (7.5.1), Dijital denge tarayıcıdaki oyun ve siteleri de görür (7.5.2), Telefonda parola yerine parmak izi yeter (7.6.0), Canlı ekranda da parola yerine parmak izi (7.6.1), Kullanım saatleri her gün için ayrı ayarlanır (7.7.0), bir gün tamamen kapatılabilir (7.7.1), ödev saati ve telefonun saatleri de gün gün ayarlanır (7.7.2), **Kur** Dijital denge 1.8.0'ı kurar (7.7.3), telefonda bilgisayarın ekranı yakınlaştırılır (7.8.0), büyütülmüş görüntü bilgisayarın kendi faresini de takip eder (7.8.1), Yönetici Modu açıkken sormadan görüşme, kapalıyken şifresiz istek (7.9.0), görüşmeye sormadan ses ve görüntü ekleme (7.9.1), ekran kararmışken kapatmak şifre isteyebilir (7.10.0), ekran kararmışken Başlat, Ctrl+Alt+Del ve kasa düğmesiyle de kapatılamaz (7.10.1), Dijital denge 1.9.0 kurulumu (7.10.2). Öncesi: [6.x sürümleri](phases/releases-6.0.md) — 🚧 uygulama içinden güncelleme (6.0.0), klasör eşitleme (6.1.0), ekran kaydı (6.2.0), misafir erişimi (6.3.0) ve sesli komut (6.4.0) bitti; erişim noktasında ekran (6.4.1) ve kapanışta çökme (6.4.2) düzeltildi; Güvenlik ağının kurulumu motor 1.1.0'a bağlandı (6.4.3), motorun yayımlanması bekleniyor; dijital denge ayrı eklentiye taşındı (6.5.0), kurulu değilken de görünür (6.5.1); Dijital denge (6.5.2) ve Güvenlik ağı (6.5.3) ekranları yenilendi; süre ve saat silindirle seçilir (6.5.4); yeni alt menü (6.6.0); menüde cihazlar üstte, sade cihaz sayfası (6.6.1); süre sınırı uyarısı kimin sınırı olduğunu söyler (6.6.2); Dijital denge sadeleşti, "Kardeşime verdim" düğmesi geldi (6.6.3); sayfa, menü ve pencerelere geçiş geldi (6.6.4); uygulamanın simgesi değişti (6.6.5); videolar tam ekran açılıyor (6.6.6); yazılar sadeleşti (6.6.7); cihaz denemesi sürüyor · [5.8 – 5.12 sürümleri](phases/releases-5.8.md) — 🚧 Güvenlik ağı bütünleşmesi (5.8.0), telefonda çocuk modu (5.9.0), aramayı bilgisayardan yönetme (5.10.0), arka planda Bluetooth (5.11.0), İngilizce arayüz (5.12.0, 5.12.1) bitti; cihaz denemesi açık · [5.7 sürümleri](phases/releases-5.7.md) — 🚧 Güvenlik ağı eklentisinin bu depodaki bölümü (5.7.1 – 5.7.5 bitti: Windows ve Android köprüsü, sayfa, uygulamadan kurma; 5.7.6 sağlamlaştırma düzeltmeleri; cihaz denemesi açık) · [5.6 sürümleri](phases/releases-5.6.md) — 🚧 çocuklar için dijital denge; 5.6.1 – 5.6.15 bitti, gözden geçirme düzeltmeleri 102. derlemede (`release/5`), cihaz denemesi açık · [3.0 – 5.4 sürümleri](phases/releases-3.0-to-5.4.md) — 👀 5.5.0'a kadar hepsi `test` ve `main`'de (2026-12-24): 3.x Yönetici Modu ve mesajlaşma, 4.0 – 4.2 görüşme, 5.0 günlük sınır, 5.1 uygulama sınırı, 5.2 karartma, 5.3 ek süre ve 5.4 kullanım saatleri bitti, 5.4.1 yayın düzeltmesi ve 5.5.0 Yönetici Modu'nun ayarlara taşınması eklendi; hepsinin cihaz denemesi açık · [2.5.0](phases/release-2.5.md) ekran kontrolü ve [2.6.0](phases/release-2.6.md) cihaz adresleri — 👀 `main`'de, cihaz denemesi açık · [2.0 – 2.4 sürümleri](phases/releases-2.0-to-2.4.md) — ✅ [2.0.0](phases/release-2.0.md), 2.1.0, 2.2.0, 2.3.0 ([gelen arama](adr/0060-incoming-calls.md)) ve 2.4.1 ([telefonu kamera yapma](adr/0061-phone-as-webcam.md)) `main`'de; İsmail cihazda denedi, sorunsuz dedi (2026-12-24) · [1.4.1 – 1.14 sürümleri](phases/releases-1.4-to-1.14.md) — 👀 hepsi kodlandı ve paketlendi, gerçek cihaz denemesi açık; 1.15.3'e kadar `main`'de · Faz 14 — 🚧 Bluetooth klavye, fare ve kol (ADR-0041), kod ve bağımsız inceleme tamam, bilgisayarla deneme açık · Faz 15 — 🚧 Bluetooth ikinci bağlantı yolu (ADR-0042, 1.15.0 – 1.15.2) · Faz 13 — 🚧 Oyun kolu (ADR-0040), sürücü denemesi açık · Faz 12 — 👀 Bildirim yansıtma kodlandı, gerçek PC ve telefon denemesi açık · Faz 11 — 👀 Pano paylaşımı kodlandı, gerçek PC ve telefon denemesi açık · Faz 10 — 👀 Uygulamalar menüsü kodlandı, gerçek PC denemesi açık (`phase-10-apps-menu`) · Faz 9 — 👀 Arayüz yenileme gözden geçirmede, `test` dalında (Windows derlemesi ve demo açık) · Faz 8: kod merge edildi, iki PC ile demo (görev 11) açık |
| Aktif branch | `release/8` (8.2.0, `test` ve `main` ile aynı, cihaz denemeleri açık) · `release/6` ve `feature/6.x.0-…` (6.x) · `feature/5.8.0-…` ve sonrası, üst üste (5.8 – 5.12) · `feature/5.7.x-…` (Güvenlik ağı) · `release/5` ve `feature/5.6.x-…` (5.6 sürümleri) · `release/5.5.0` (önceki `test` ve `main`) · `release/5` (3.0 – 5.5) · `release/2.6.0` (2.5 + 2.6), `feature/2.5-screen-controls` (2.5), `feature/2.6-device-addresses` (2.6), `feature/2.0-file-search-and-folder-download` (2.0), `feature/2.1-home-screen-controls` (2.1), `feature/2.2-now-playing-card` (2.2), `feature/2.3-incoming-calls` (2.3), `feature/2.4-phone-as-webcam` (2.4) (önceki kararlı sürüm: `release/1.15.3`; 1.15.x: `feature/bluetooth-transport`; önceki sürümlerin dalları planda; Faz 14: `phase-14-bluetooth-input`; Faz 13: `phase-13-gamepad`; Faz 12: `phase-12-notification-mirroring`; Faz 11: `phase-11-clipboard-sharing`; Faz 10: `phase-10-apps-menu`; Faz 9: `release/1.0.0`) |
| Son güncelleme | 2027-01-02 |
| Sürüm 8 | [8.x sürümleri](phases/releases-8.0.md) — 🚧 ilk açılış rehberi (8.0.0), Yardım (8.1.0 – 8.1.4), takıldığınız yerde yardım (8.2.0). 5.6.0 – 8.2.0 `test` ve `main`'de (2027-01-02) |

## Faz Durumları

| Faz | Ad | Branch | Durum |
|---|---|---|---|
| 0 | [Temel iskelet](phases/phase-0-skeleton.md) | `phase-0-skeleton` | ✅ Tamamlandı (merge edildi) |
| 1 | [Bağlantı + güvenlik (PC servisi)](phases/phase-1-connection.md) | `phase-1-connection` | ✅ Tamamlandı (merge edildi) |
| 2 | [PC kontrol paneli](phases/phase-2-pc-panel.md) | `phase-2-pc-panel` | ✅ Tamamlandı (merge edildi) |
| 3 | [PC dosya yönetimi](phases/phase-3-pc-files.md) | `phase-3-pc-files` | ✅ Tamamlandı (merge edildi) |
| 4 | [Android ajanı (panel + dosya)](phases/phase-4-android-agent.md) | `phase-4-android-agent` | ✅ Tamamlandı |
| 5 | [PC ekran yayını + kontrol](phases/phase-5-pc-screen.md) | `phase-5-pc-screen` | ✅ Tamamlandı (merge edildi) |
| 6 | [Android ekran yayını + kontrol](phases/phase-6-android-screen.md) | `phase-6-android-screen` | ✅ Tamamlandı (merge edildi) |
| 7 | [Paketleme ve sağlamlaştırma](phases/phase-7-packaging.md) | `phase-7-packaging` | ✅ Tamamlandı (merge edildi) |
| 8 | [PC ↔ PC kontrol](phases/phase-8-pc-to-pc.md) | `phase-8-pc-to-pc` | 🚧 Devam ediyor |
| 9 | [Arayüz yenileme](phases/phase-9-ui-redesign.md) | `phase-9-ui-redesign` | 👀 Gözden geçirmede |
| 10 | [Uygulamalar menüsü](phases/phase-10-apps-menu.md) | `phase-10-apps-menu` | 👀 Gözden geçirmede |
| 11 | [Pano paylaşımı](phases/phase-11-clipboard-sharing.md) | `phase-11-clipboard-sharing` | 👀 Gözden geçirmede |
| 12 | [Bildirim yansıtma](phases/phase-12-notification-mirroring.md) | `phase-12-notification-mirroring` | 👀 Gözden geçirmede |
| 13 | [Oyun kolu](phases/phase-13-gamepad.md) | `phase-13-gamepad` | 🚧 Devam ediyor |
| 14 | [Bluetooth klavye, fare ve kol](phases/phase-14-bluetooth-input.md) | `phase-14-bluetooth-input` | 🚧 Devam ediyor |
| 15 | [Bluetooth üzerinden bağlantı](phases/phase-15-bluetooth-transport.md) | `feature/bluetooth-transport` | 🚧 Sürüyor (1.15.0 – 1.15.2) |

Durum işaretleri: ⏳ Bekliyor · 🚧 Devam ediyor · 👀 Gözden geçirmede (kullanıcı onayı bekleniyor) · ✅ Tamamlandı (merge edildi)

## Klasör Haritası

| Yer | İçerik |
|---|---|
| [`design/`](design/) | Tasarım dokümanı — neyin, neden yapıldığı |
| [`phases/`](phases/) | Her faz için: amaç, kabul ölçütleri, adım adım plan, ilerleme, gözden geçirme notları |
| [`prompts/`](prompts/) | `sessions/`: kullanıcının promptları ve sonuçları · `tasks/`: yapay zekâ asistanlarına verilen görevler (asistanlar `AGENTS.md` üzerinden buraya yönlenir) |
| [`reports/`](reports/) | Araştırma ve karşılaştırma raporları (örn. [teknoloji ve mimari seçenekleri](reports/2026-12-11-technology-and-architecture-options.md)) |
| [`adr/`](adr/) | Mimari karar kayıtları (ADR) — her karar ayrı dosya: bağlam, karar, alternatifler, sonuçlar |
| [`development-guidelines.md`](development-guidelines.md) | Branch, commit, onay, dokümantasyon kuralları |
| [`user-guide.md`](user-guide.md) | Kullanım kılavuzu: kurulum, eşleştirme, VPN, güncelleme, kaldırma, sorun giderme |

## Projeler ve Kod Açıklamaları

Her projenin kodu kendi `docs/code-overview.md` dosyasında anlatılır (özet + detaylı). Dosyalar ilgili proje Faz 0'da oluşturulunca linkler çalışır.

| Proje | Teknoloji | Kod açıklaması |
|---|---|---|
| `windows-agent/` | Go — Windows servisi + oturum yardımcısı | [code-overview.md](../windows-agent/docs/code-overview.md) |
| `desktop-app/` | Flutter — Windows kumanda uygulaması | [code-overview.md](../desktop-app/docs/code-overview.md) |
| `mobile-app/` | Flutter + Kotlin — Android uygulaması ve ajanı | [code-overview.md](../mobile-app/docs/code-overview.md) |
| `packages/rc_core/` | Dart — ortak protokol/ağ katmanı | [code-overview.md](../packages/rc_core/docs/code-overview.md) |
| `packages/rc_ui/` | Dart/Flutter — ortak ekranlar | [code-overview.md](../packages/rc_ui/docs/code-overview.md) |
| `protocol/` | Protokol şartnamesi | [README.md](../protocol/README.md) |
