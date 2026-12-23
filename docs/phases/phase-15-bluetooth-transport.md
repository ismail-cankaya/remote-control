# Faz 15 — Bluetooth Üzerinden Bağlantı

| | |
|---|---|
| **Branch** | `feature/bluetooth-transport` |
| **Durum** | 🚧 Sürüyor — [ADR-0042](../adr/0042-bluetooth-transport.md); 1.15.0, 1.15.1 ve 1.15.2 olarak çıkar |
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

## Sürümler
| Sürüm | Konu |
|---|---|
| 1.15.0 | Tek liste ve durumlar; fare, klavye ve kol bilgisayarın özelliği, Wi-Fi'de de çalışır ([ADR-0056](../adr/0056-remote-mouse-and-keyboard.md)) |
| 1.15.1 | Ağ yoksa kendiliğinden Bluetooth, ağ gelince Wi-Fi; komutlar; Bluetooth'tan ilk eşleştirme |
| 1.15.2 | Metin panosu, bildirimler, uyarılar, Telefonumu bul; elle seçim (Otomatik, Wi-Fi, Bluetooth) |

## Kapsam Dışı
Ekran yayını, dosya aktarımı, PC'den PC'ye Bluetooth, telefondan telefona, BLE.

## Kararlar
| Konu | Öneri | Durum |
|---|---|---|
| Güvenlik | TLS, parmak izi, token ve izinler aynen; Bluetooth eşlemesi güven sayılmaz (ADR §1) | ⏳ |
| İlk eşleştirme | Ağdan da Bluetooth'tan da; kod onayı kalır (ADR §4) | Kullanıcı istedi (2026-12-23) |
| Varsayılan | Bilgisayarda açık gelir, kapatılabilir (ADR §5) | Kullanıcı kendiliğinden geçiş istedi |
| Ayrı sekme | Yok; tek liste, özellikler bilgisayarın sayfasında (ADR §8) | Kullanıcı istedi (2026-12-23) |
| Ağ ve Bluetooth | Her zaman önce ağ, yoksa Bluetooth; seçenekler ve kullanılan yol görünür; elle değiştirilebilir (ADR §8) | Kullanıcı istedi (2026-12-22) |
| Seçilen yol koparsa | Bir kez yeniden denenir, olmazsa Otomatik'e dönülür ve bildirilir (ADR §8) | ⏳ |
| Elle seçimin süresi | Cihaz başına, yalnız o oturum; kaydedilmez (ADR §8) | ⏳ |
| Kod gerektirmeyen yol | Bluetooth internet paylaşımı denenmez: elle açılır, istenen kendiliğinden geçiş | Kapandı |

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
- **2026-12-23 — Kullanıcı planı onayladı:** "Bluetooth veya Wi-Fi bağlantı yöntemleriyle bu uygulama kullanılabilsin. Ve ayrı ayrı sekme olmasın." İş üç sürüme bölündü.
- **2026-12-23 — RFCOMM dinleyicisi yazıldı** (`windows-agent/internal/bluetooth`). Normal kullanıcı sürecinde dinliyor, hizmeti duyuruyor ve kapanıyor. Windows servisinde aşağıda denendi.
- **2026-12-23 — Telefondan bağlanıldı.** Galaxy A34 (Android 16) → Windows 11, dinleyici oturum açmış kullanıcının sürecinde: bağlanma 1 sn, 100 baytlık gidiş dönüş 7–13 ms, 512 KiB ile iki yönde yaklaşık 150 KB/sn. Servis dinleyemezse ADR-0042 §11'deki `rc-session` yolu bu yüzden uygulanabilir. Uyku, radyo kapatma ve ekranı kapalı telefon denenmedi.
- **2026-12-23 — Servis bağlantı kabul ediyor.** Geçici LocalSystem servisi (oturum 0) telefondan üç bağlantının üçünü de aldı: bağlanma 0,25–0,95 sn, gidiş dönüş çoğunlukla 10–45 ms, iki yönde 56–76 KB/sn. HID (klavye ve fare) bağlıyken ve derleme sürerken ölçüldü; yavaşlığın nedeni ayrılmadı. Veri akarken HID fare de çalıştı. `rc-session` yoluna gerek yok, dinleyici serviste. Oturum açılmamışken denenmedi.
- **2026-12-23 — 1.15.1 kodlandı:** servis dinleyicisi, telefondaki köprü, kendiliğinden yol seçimi, Bluetooth'tan ilk eşleşme. Otomatik testler geçti; gerçek telefon ve bilgisayarla **denenmedi**. "Ağdan ayrılınca" kuralı, telefon Bluetooth'tan bağlıyken işlemez. Telefon uyarıları ve bildirimleri 1.15.2'de.
- **2026-12-23 — 1.15.1 gerçek cihazda denendi** (Galaxy A34, Windows 11). Telefon ağdan çıkınca uygulama kendiliğinden Bluetooth'a geçti, ağ gelince Wi-Fi'ye döndü. Wi-Fi'den ekran yayını (30 fps, 79 ms), fare ve Türkçe klavye çalıştı. Denenmedi: Bluetooth'tan ilk eşleşme, oturum açılmamışken bağlanma, uyku sonrası. Aynı gün Windows bir süre ekran yakalamayı reddetti ("Desktop duplication access denied") ve telefonda siyah ekran kaldı; kendiliğinden düzeldi, nedeni bilinmiyor. Telefona açıklama gösterilmesi 1.15.2'de.
- **2026-12-23 — 1.15.2 kodlandı:** uyarılar Bluetooth'tan, bilgisayardan telefona köprü (bildirimler, Telefonumu bul, pano), elle seçim, görüntü gelmeyen yayına açıklama. Seçenek listesi yalnız kullanılan yolu işaretler; ADR §8'deki öteki durum yazıları ("Son denemede ulaşılamadı" gibi) yapılmadı. Android kendi Bluetooth adresini veremediği için bilgisayar Windows'la eşli telefonları dener, parmak izi tutanı saklar. Otomatik testler geçti; gerçek cihazda **denenmedi**.

## Gözden Geçirme
