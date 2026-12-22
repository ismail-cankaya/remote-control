# Faz 15 — Bluetooth Üzerinden Bağlantı

| | |
|---|---|
| **Branch** | `phase-15-bluetooth-transport` (Faz 14 dalından açılacak) |
| **Durum** | ⏳ Bekliyor (onay) — [ADR-0042](../adr/0042-bluetooth-transport.md) |
| **Projeler** | `windows-agent`, `mobile-app`, `desktop-app`, `packages/rc_core`, `packages/rc_ui`, `protocol` |

## Amaç
Ortak ağ yokken komut, pano ve bildirimleri Bluetooth'tan yürütmek; eşleştirme, şifreleme ve izinleri aynen korumak.

## Kabul Ölçütleri (faz sonu demo)
- [ ] Wi-Fi kapalıyken telefon PC'ye bağlanıyor: ses, kilitleme, uygulama açma ve pano çalışıyor.
- [ ] Wi-Fi kapalıyken telefon bildirimleri PC'de görünüyor.
- [ ] Uygulamada eşleşmesi iptal edilen telefon, Bluetooth eşlemesi dursa da komut gönderemiyor.
- [ ] Yanlış PC seçilince parmak izi hatası çıkıyor, başka yola geçilmiyor.
- [ ] Ekran, dosya ve Wi-Fi kolu sayfaları "Wi-Fi gerekir" diyor; ajan da isteği reddediyor.
- [ ] Otomatikte Wi-Fi varken Wi-Fi, yokken Bluetooth kullanılıyor; Wi-Fi gelince bağlantı kendiliğinden ağa dönüyor.
- [ ] Bağlantı seçenekleri (Otomatik, Wi-Fi / ağ, Bluetooth), durumları ve o an kullanılan yol görünüyor.
- [ ] Wi-Fi varken elle Bluetooth'a ve geri geçilebiliyor; geçiş tutmazsa eski bağlantı sürüyor.
- [ ] Elle seçilen yol kopunca Otomatik'e dönülüyor ve bildiriliyor; yeniden bağlanınca yine önce Wi-Fi deneniyor.
- [ ] Bluetooth'suz ya da ayarı kapalı PC'de ajan bugünkü gibi çalışıyor.

## Kapsam Dışı
Ekran yayını, dosya aktarımı, Bluetooth'tan ilk eşleştirme, PC'den PC'ye Bluetooth, telefondan telefona, BLE.

## Kararlar
| Konu | Öneri | Durum |
|---|---|---|
| Güvenlik | TLS, parmak izi, token ve izinler aynen; Bluetooth eşlemesi güven sayılmaz (ADR §1) | ⏳ |
| İlk eşleştirme | Ağda yapılır, Bluetooth sonra eklenir (ADR §4) | ⏳ |
| Varsayılan | Ayar iki tarafta da kapalı gelir (ADR §5) | ⏳ |
| Ağ ve Bluetooth | Her zaman önce ağ, yoksa Bluetooth; seçenekler ve kullanılan yol görünür; elle değiştirilebilir (ADR §8) | Kullanıcı istedi (2026-12-22) |
| Seçilen yol koparsa | Bir kez yeniden denenir, olmazsa Otomatik'e dönülür ve bildirilir (ADR §8) | ⏳ |
| Elle seçimin süresi | Cihaz başına, yalnız o oturum; kaydedilmez (ADR §8) | ⏳ |
| Kod gerektirmeyen yol | Önce Bluetooth internet paylaşımı denenir; yeterse faz yapılmaz (Task 1) | ⏳ |

# Uygulama Planı

**Global Constraints**
- Kod, ADR-0042 ve bu plan onaylanınca başlar. Yeni paket yok.
- Bulutta Bluetooth yoktur, Wine da RFCOMM'u sınamaz: köprü ve kurallar sahte akışla sınanır, radyo **denenmedi** diye yazılır.
- Her görevin commit'i kutucuğu ve `docs/code-overview.md`'yi içerir. Push ve merge ayrıca onay ister. İş `release/1.0.0`'a girmez.

**Review Focus**
1. Hiçbir yolda TLS ya da parmak izi denetimi atlanmaz.
2. Kapalı özellik ajan tarafında da reddedilir; Bluetooth bağlantısı ağ bağlantısı sayılmaz.
3. Telefondaki ve PC'deki yerel kapılar yalnız `127.0.0.1`'dedir; köprü tek bağlantı alır ve kapanır.
4. Yavaş hatta sağlam bağlantı kopmuş sayılmaz, bir istek ötekileri süresiz bekletmez.
5. Radyo kapanması, uyku ve arızalı sürücü servisi durdurmaz ya da kapanışta bekletmez.
6. Yol kendiliğinden ya da elle değişince istek iki kez çalışmaz (güç komutu gibi).
7. Elle seçim ne parmak izi hatasını gizler ne de kullanıcıyı bağlantısız bırakır; arka arkaya seçimde yalnız sonuncusu geçerlidir ve açık bağlantı sızmaz.

## Protokol taslağı
- Hizmet kimliği: bir kez üretilecek sabit UUID, `protocol/README.md` §1'e yazılır.
- `device.capabilities` bağlantı başına hesaplanır: `transport: "lan" | "bluetooth"` alanı eklenir, Bluetooth'ta kapalı yetenekler bildirilmez. Bilmeyen kumanda alanı yok sayar.
- Yeni hata kodu `transport_unsupported`; `/files` Bluetooth'ta `403` döner.
- Bluetooth mesaj sınırı 256 KiB; aşan yanıt `too_large` olur, bağlantı kapanmaz.

---

### Task 0: Hazırlık
- [ ] Onay kaydedilir. Commit `docs(phase-15): faz başladı`

### Task 1: Deneme (kullanıcının PC'si ve telefonu gerekir) — geçilmeden devam edilmez
- [ ] **Step 1:** Bluetooth internet paylaşımı açılıp bugünkü uygulama denenir. Kullanıcıya yeterse faz burada durur.
- [ ] **Step 2:** Küçük deneme programı: Go RFCOMM dinleyicisi önce normal süreçte, sonra Windows servisinde; telefondan bağlanma, iki yönde hız ve gecikme, uyku ve radyo kapatma sonrası.
- [ ] **Step 3:** Ters yön: telefon ekranı kapalıyken 30 dakika sonra PC'den bağlanma. Sonuçlarla ADR §7 sayıları ve §11 kesinleşir.

### Task 2: Protokol ve ortak istemci
**Files:** Modify `protocol/README.md`, `packages/rc_core/lib/src/client/{connection,paired_agent}.dart`
- [ ] **Step 1:** Kırmızı testler: yavaş ve kopan sahte akışta TLS + WebSocket, parmak izi hatası, süreler, mesaj sınırı, kayıtlı Bluetooth adresi, eski kaydın okunması.
- [ ] **Step 2:** Uygulama. Commit `feat(rc_core): Bluetooth taşıması için bağlantı seçenekleri`

### Task 3: Windows ajanı
**Files:** Create `windows-agent/internal/bluetooth/`; Modify `internal/agent/agent.go`, `internal/server/`, ayar deposu
- [ ] **Step 1:** Kırmızı testler (sahte dinleyici): bağlantı işareti, yetenek süzme, `transport_unsupported`, `/files` reddi, bağlantı sınırı, ayar kapanınca kesme, iptal, radyo yokken başlama, kapanış.
- [ ] **Step 2:** `net.Listener`, `WSASetService`, yenileme; gerekirse `rc-session` yolu. Commit `feat(windows-agent): Bluetooth dinleyicisi`

### Task 4: Android
**Files:** Create `BluetoothTunnel.kt`, `BluetoothListener.kt`; Modify `agent-core` sunucusu, ön plan servisi, `AndroidManifest.xml`
- [ ] **Step 1:** Kırmızı testler (JVM): köprü (tek bağlantı, kopma, yarım kapanma), ikinci kapının Bluetooth işareti, yetenek süzme, sınır.
- [ ] **Step 2:** Kumanda köprüsü ve ajan dinleyicisi. Commit `feat(mobile-app): Bluetooth köprüsü ve dinleyicisi`

### Task 5: PC uygulaması
**Files:** Create `desktop-app/windows/runner/bluetooth_tunnel.{h,cpp}`
- [ ] Eşlenmiş aygıt listesi, hizmete bağlanma, köprü. Bulutta yalnız `clang-cl` ile derleme denetimi yapılabilirse yapılır; Windows derlemesi açık iş kalır. Commit `feat(desktop-app): Bluetooth köprüsü`

### Task 6: Arayüz ve yol seçimi
**Files:** Modify `packages/rc_ui/lib/src/state/`, cihaz ayarları, cihaz sayfaları, ajan ayarları, ARB
- [ ] **Step 1:** Kırmızı testler, otomatik yol: önce ağ, sonra Bluetooth; ağa dönüş; bekleyen istek varken geçmeme; parmak izi hatasında durma; kapalı sayfalar; "Bluetooth'u ekle" akışı.
- [ ] **Step 2:** Kırmızı testler, elle seçim: iki yönde geçiş; yeni yol açılmayınca eskisinde kalma; parmak izi hatasında eski bağlantının sürmesi; Bluetooth seçiliyken ağa dönmeme; yol kopunca bir deneme, sonra Otomatik ve bildirim; yeni oturumda Otomatik; arka arkaya seçim; yayın ya da aktarım sürerken onay; isteğin yinelenmemesi.
- [ ] **Step 3:** Kırmızı testler, görünüm: şerit, seçenek listesi ve her yol durumu; ekran okuyucu etiketleri; golden.
- [ ] **Step 4:** Uygulama. Commit `feat(rc_ui): Bluetooth bağlantısı`

### Task 7: Kılavuz, doğrulama ve inceleme
- [ ] Kılavuz; tam doğrulama; bağımsız inceleme (güvenlik ağırlıklı). Commit `docs(phase-15): Bluetooth bağlantısı kılavuzu ve doğrulama`

### Task 8: Demo (kullanıcıyla)
- [ ] Kabul ölçütleri, pil ve Bluetooth kulaklık takılıyken davranış. Merge ve push yalnız kullanıcı onayıyla.

---

## İlerleme Notları
- **2026-12-22 — Plan yazıldı.** Kod yazılmadı, hiçbir şey cihazda denenmedi. Doğrulanamayan: Windows servisinde RFCOMM dinleme, gerçek hız, telefon ekranı kapalıyken dinlemenin sürmesi, Bluetooth internet paylaşımının bugünkü uygulamayla çalışması, Faz 14 klavyesiyle aynı anda kullanım.
- **2026-12-22 — Kullanıcı isteği eklendi.** Her zaman önce Wi-Fi, yoksa Bluetooth; seçenekler ve kullanılan yol görünür; bağlantı elle değiştirilebilir. Elle seçimin kopma ve süre davranışı öneridir, onay bekliyor. Kod yazılmadı.

## Gözden Geçirme
