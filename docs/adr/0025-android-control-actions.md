# ADR-0025: Android kontrol eylemleri ve protokol eklemeleri

- **Durum:** Önerildi
- **Tarih:** 2026-12-16
- **Karar veren:** Öneri (kullanıcı onayı bekleniyor)

## Bağlam
Kabul ölçütleri: cihaz bilgisi (pil, depolama, ağ, model); erişilebilirlik ile kilitle, güç menüsü, geri, ana ekran, son uygulamalar, bildirimler, hızlı ayarlar; ses seviyesi, sessiz/titreşim; her izin için durum ekranı. Kısıtlar:
- Root yok (ADR-0007): kapatma/yeniden başlatma/uyku yapılamaz. Ekranı kilitleme ve güç menüsü yalnız **erişilebilirlik hizmeti** global eylemleriyle (`GLOBAL_ACTION_LOCK_SCREEN` API 28+, `GLOBAL_ACTION_POWER_DIALOG`) mümkün.
- Android 8+ uygulamalar `/proc/stat` okuyamaz: toplam CPU yüzdesi alınamaz. Wi-Fi ağ adı (SSID) konum izni ister.
- Telefonu **sessize** almak (Android 7+) "Rahatsız Etmeyin erişimi" ister; titreşim ve normal mod istemez.
- Windows'ta oturum yokluğu `no_session` durumuyla bildiriliyor; Android'de karşılığı **izin verilmemiş** olmasıdır.

## Karar
1. **Yeni yetenek durumu `no_permission`:** eylem için gereken izin verilmemiş (erişilebilirlik, tüm dosyalara erişim, Rahatsız Etmeyin erişimi). Eski kumandalar tanımadığı durumu `unsupported` sayar (§5.2), uyumlu. `device.capabilities` sonucuna Android'de `permissions: {accessibility, allFiles, notificationPolicy, batteryOptimization, notifications: "granted"|"denied"}` eklenir; izin değişince `device.capabilitiesChanged` gönderilir.
2. **Global eylemler:** yeni metot `android.globalAction {action}` — `back`, `home`, `recents`, `notifications`, `quickSettings`, `powerDialog`, `lockScreen`. Yetenek adları `android.globalAction`. Ek olarak `power.lock` Android'de de desteklenir (`lockScreen` ile aynı) — kumandadaki "Kilitle" düğmesi iki platformda aynı kalır. Diğer `power.*` Android'de `unsupported`.
3. **Ses:** `audio.get/set/mute` Android'de **medya** akışına uygulanır (0–100'e ölçeklenir); `audio.mediaKey` `AudioManager.dispatchMediaKeyEvent` ile. Yeni metotlar:
   - `audio.streams {}` → `{streams: [{stream: "media"|"ring"|"notification"|"alarm"|"call", volume: 0..100}]}`; `audio.setStream {stream, volume}`.
   - `audio.ringerMode {}` → `{mode: "normal"|"vibrate"|"silent"}`; `audio.setRingerMode {mode}` — `silent` Rahatsız Etmeyin erişimi yoksa `permission_denied` (`data.reason: "notification_policy"`).
   Yetenek adları: `audio.volume`, `audio.media`, `audio.streams`, `audio.ringer`.
4. **`system.info` Android'de:** aynı nesne; `cpu.percent` → `null` (alanın `null` olabileceği protokole yazılır), `cpu.model` (API 31+ `SOC_MODEL`, yoksa `HARDWARE`), `memory` (`ActivityManager.MemoryInfo`), `disks` (dahili depolama + takılı SD kartlar), `network` (Wi-Fi/mobil; IPv4; hız `TrafficStats` farkından), `battery` `{percent, charging}` + isteğe bağlı `temperatureC`, `health`. `activeWindow: null`. Yeni isteğe bağlı alan `model` (`"Samsung SM-S911B"`); Windows'ta `null`.
5. **Kumanda arayüzü (`rc_ui`):** platform `android` olan ajanda Genel sekmesi pil/model kartlarını gösterir; yeni **Kontroller** bölümü (global eylem düğmeleri, ses akışları, sessiz/titreşim/normal). Yetenek `no_permission` ise düğme yerine "Telefonda izin verilmedi" açıklaması.
6. **İzin ekranı (telefonda, "Bu cihaz"):** bildirimler, tüm dosyalara erişim, erişilebilirlik hizmeti, pil optimizasyonu muafiyeti, Rahatsız Etmeyin erişimi — her biri durum + "Ver" (ilgili sistem ayarına götürür). Erişilebilirlik hizmetinin açıklama metni ne yaptığını Türkçe ve açıkça söyler.

## Değerlendirilen Alternatifler
- **Global eylemleri `input.*` altında:** `input.*` Faz 5'te WebRTC girişinin yedeği; ayrı tutmak sorumlulukları karıştırmaz.
- **`no_permission` yerine `unsupported`:** kumanda "telefonda izni ver" diyemez; kullanıcı neden çalışmadığını anlamaz.
- **Cihaz yöneticisi (`DevicePolicyManager.lockNow`) ile kilitleme:** ek bir yönetici yetkisi ve kaldırma zorluğu getirir; erişilebilirlik zaten gerekli.
- **CPU yüzdesini kendi sürecimizden tahmin etmek:** yanıltıcı; `null` dürüst.

## Sonuçlar
- Olumlu: kumanda PC ve telefon için aynı ekran yapısını kullanır; izin eksikliği kumandada görünür.
- Olumsuz / maliyet: protokolde yeni durum, yeni metotlar ve `null` olabilen alanlar (Go ve Dart sabitleri, vektörler güncellenir); erişilebilirlik hizmeti kullanıcının elle açmasını ister ve bazı üreticiler (Samsung, Xiaomi) bunu güncellemeden sonra kapatabilir.
- Etkilenen projeler: `protocol`, `packages/rc_core`, `packages/rc_ui`, `mobile-app`, `windows-agent` (yalnız `system.info` `model: null` ve sabitler).
