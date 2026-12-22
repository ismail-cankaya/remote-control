# Faz 13 — Oyun Kolu

| | |
|---|---|
| **Branch** | `phase-13-gamepad` (temel: `phase-12-notification-mirroring` = `27e2d45`) |
| **Durum** | ⏳ Bekliyor — plan ve [ADR-0040](../adr/0040-gamepad.md) kullanıcı onayı bekliyor |
| **Projeler** | `windows-agent`, `mobile-app`, `protocol`, `packages/rc_core`, `packages/rc_ui` |

## Amaç
Telefonu, PC'de oynanan oyunda Xbox kolu olarak kullanmak.

## Kabul Ölçütleri (faz sonu demo)
- [ ] Sürücü kuruluyken telefonda kol sayfası açılınca PC'de Xbox 360 kolu görünüyor, kapanınca kalkıyor.
- [ ] Kol destekli bir oyun ek ayar yapmadan oynanıyor; iki çubuk ve düğmeler aynı anda çalışıyor.
- [ ] Oyunun titreşimi telefonda hissediliyor.
- [ ] Çubuk itiliyken Wi-Fi kesilince karakter en geç yarım saniyede duruyor; bağlantı gelince kol sürüyor.
- [ ] İki telefon iki ayrı oyuncu oluyor.
- [ ] Sürücü yokken sayfa ne yapılacağını söylüyor, diğer özellikler etkilenmiyor.

## Kapsam Dışı
Ekran yayını üstünde kol, telefona takılı fiziksel kol, klavye/fareye çevirme, düğmelerin yerini düzenleme, PlayStation kolu, hareket algılayıcıyla nişan, sürücünün otomatik kurulması, hile korumasını aşma.

## Kararlar
| Konu | Öneri | Durum |
|---|---|---|
| Kullanım | Telefon dokunmatik kol olur, oyun PC ekranında oynanır (ADR §1) | ⏳ |
| Sürücü | ViGEmBus 1.22.0: ücretsiz ve yaygın, ama bakımı 2023'te bitti (ADR §2) | ⏳ |
| Kurulum | Sürücüyü kullanıcı resmî sayfadan kendisi kurar (ADR §3) | ⏳ |
| Çevrim içi oyunlar | Uyarı gösterilir, koruma aşılmaz (ADR §8) | ⏳ |

# Uygulama Planı

**Global Constraints**
- Kod, ADR-0040 ve bu plan onaylanınca başlar. Yeni paket yok; ViGEmBus istemcisi Go'da yazılır.
- Kullanıcının PC'sine onun açık onayı olmadan sürücü kurulmaz.
- Gerçek telefonda ya da Windows'ta doğrulanmamış davranış **denenmedi** diye işaretlenir. Wine'da sürücü yoktur: sürücüyle konuşma yalnız gerçek PC'de sınanır.
- Metinler Türkçe ve ARB'de; renkler `RcColors`'tan; dokunma alanı ≥ 44 px; durum yalnız renkle anlatılmaz.
- Her görevin commit'i bu dosyadaki kutucuğu ve değişen projenin `docs/code-overview.md`'sini içerir. Push ve merge ayrıca onay ister. İş `release/1.0.0`'a girmez.
- "Tam doğrulama" Faz 12 ile aynıdır.

**Review Focus**
1. Hiçbir kopma, arka plana geçme ya da iptal yolunda düğme basılı kalmaz.
2. Yalnız eşleşmiş kumanda kol açar; eşleştirme iptal edilince kolu hemen kalkar.
3. Bozuk ya da çok sık mesaj servisi durdurmaz; sürücüye yalnız sınanmış, sabit boyutlu veri gider.
4. Sürücü yokken ya da çalışırken kaldırılınca servis çökmez.
5. Kol, süren ekran yayınını ve dosya aktarımını bozmaz.

## Protokol taslağı

| Metot | `params` | `result` |
|---|---|---|
| `gamepad.status` | `{}` | `{driver: "ready" \| "missing" \| "error", inUse, max: 4}` |
| `gamepad.start` | `{}` | `{gamepadId, player, sdp}`; `player` 1–4, bilinmiyorsa `null` |
| `gamepad.answer` / `gamepad.ice` | `screen.*` karşılıklarıyla aynı biçim | `{}` |
| `gamepad.stop` | `{gamepadId}` | `{}` |

- Olaylar: `gamepad.ice`, `gamepad.stopped` `{gamepadId, reason}`; yalnız kolu açan bağlantıya gider.
- Hatalar: sürücü yoksa `unavailable` `{reason: "driver_missing"}`, dört kol doluysa `{reason: "limit"}`.
- DataChannel `gamepad` (sırasız, yeniden gönderme yok), ikili ve küçük uçlu. Telefon → PC, 18 bayt: sürüm `u8`, tür `u8`, sıra `u32`, düğmeler `u16`, LT `u8`, RT `u8`, LX, LY, RX, RY `i16`. PC → telefon titreşim, 4 bayt: sürüm `u8`, tür `u8`, büyük motor `u8`, küçük motor `u8`.
- Yetenek `gamepad.control`. Eski ajan bildirmez, kumanda `unsupported` sayar.

---

### Task 0: Hazırlık
- [ ] **Step 1:** Onay kaydedilir (ADR "Kabul", `docs/README.md`, oturum günlüğü). Commit `docs(phase-13): faz başladı`

### Task 1: Sürücü denemesi (kullanıcının PC'si gerekir)
Tasarımın dayandığı varsayımlar burada sınanır; olmazsa ADR değişir.
- [ ] **Step 1:** Kurulumdan önce resmî kapanış açıklaması okunur; 1.22.0 kurulumunun imzası ve sürücünün Microsoft'un engel listesinde olmadığı denetlenir.
- [ ] **Step 2:** Kullanıcı onaylarsa sürücüyü kurar. Küçük deneme programı kolu bir kez kullanıcı sürecinden, bir kez servisten açar; Windows'un `joy.cpl` ekranında ve bir oyunda görünüyor mu, titreşim geliyor mu bakılır.

Kullanıcı isterse Task 2–5 bu denemeden önce yapılabilir; o zaman Task 3'ün sürücü kısmı denenmemiş kalır.

### Task 2: Protokol ve ortak istemci
**Files:** Modify `protocol/README.md`, `protocol/vectors/`, `packages/rc_core/lib/src/client/`
- [ ] **Step 1:** Kırmızı testler: ikili biçim (iki dilde ortak vektörler), sıra numarasının başa dönmesi, eksik ve fazla bayt, hatalar.
- [ ] **Step 2:** Uygulama ve şartname. Commit `feat(rc_core): oyun kolu istemcisi`

### Task 3: Windows ajanı
**Files:** Create `windows-agent/internal/gamepad/{backend,vigem_windows,manager}.go`; Modify `internal/server`
- [ ] **Step 1:** Kırmızı testler (sahte sürücüyle): açma, dört kol sınırı, eski paketin atılması, 500 ms sessizlikte bırakma, kopma ve iptalde kaldırma, titreşim, sürücü hatası.
- [ ] **Step 2:** Görüntüsüz WebRTC bağlantısı, yönetici ve ViGEmBus istemcisi. Commit `feat(windows-agent): oyun kolu`

### Task 4: Telefon bağlantısı
**Files:** Create `packages/rc_ui/lib/src/gamepad/{gamepad_state,gamepad_session}.dart`; Test sahte bağlantıyla
- [ ] **Step 1:** Kırmızı testler: aynı anda çok parmak, çubuk ölü bölgesi ve daire sınırı, 100 ms yineleme, arka planda bırakma, yeniden bağlanma.
- [ ] **Step 2:** Uygulama. Commit `feat(rc_ui): oyun kolu bağlantısı`

### Task 5: Arayüz
**Files:** Create `packages/rc_ui/lib/src/screens/device/gamepad_page.dart`, `packages/rc_ui/lib/src/gamepad/gamepad_screen.dart`; Modify `device_sections.dart`, ARB
- [ ] **Step 1:** Kırmızı testler: sürücü yok, dolu, bağlı, koptu; yalnız Windows cihazda ve telefondaki kumandada görünür; yatay ekran, çentik ve geri tuşu.
- [ ] **Step 2:** Uygulama: tam ekran kol, çubuk boyutu ve titreşim ayarı, ekranın açık kalması, çevrim içi oyun uyarısı; a11y ve görsel testler. Commit `feat(rc_ui): Oyun kolu bölümü`

### Task 6: Kılavuz, doğrulama ve inceleme
- [ ] **Step 1:** `docs/user-guide.md` (kurulum, kaldırma, uyarılar); tam doğrulama; hata ayıklama APK'sı. Commit `docs(phase-13): oyun kolu kılavuzu ve doğrulama`
- [ ] **Step 2:** Bağımsız inceleme; bulgular testle düzeltilir.

### Task 7: Gerçek cihazda deneme (kullanıcının PC'si ve telefonu gerekir)
- [ ] Gecikme ölçümü (Wi-Fi 5 GHz ve 2,4 GHz), bir saatlik oyun, telefonun ısınması ve pili, iki telefon, uyku sonrası, sürücü kaldırılınca davranış.

### Task 8: Demo (kullanıcıyla)
- [ ] **Step 1:** Kabul ölçütleri denenir. **Step 2:** Kapanış belgeleri; merge ve push yalnız kullanıcı onayıyla.

---

## İlerleme Notları
- **2026-12-22 — Plan yazıldı.** Kod yazılmadı, sürücü kurulmadı. Sürücü bilgisi GitHub'daki proje sayfalarından, Microsoft belgeleri GitHub kaynağından okundu; libvirtualhid fiyatı ve ViGEmBus'ın kapanış açıklaması yalnız arama özetinden. Doğrulanamayan: engel listesi, oyun yapımcılarının resmî tutumu.

## Gözden Geçirme
