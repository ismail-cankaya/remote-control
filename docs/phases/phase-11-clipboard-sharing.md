# Faz 11 — Pano Paylaşımı

| | |
|---|---|
| **Branch** | `phase-11-clipboard-sharing` (temel: `phase-10-apps-menu` = `2817b84`) |
| **Durum** | 👀 Gözden geçirmede — kod tamam, gerçek cihaz denemesi (Task 8) ve demo (Task 9) açık; plan ve [ADR-0038](../adr/0038-clipboard-sharing.md) onaylandı (2026-12-22) |
| **Projeler** | `windows-agent`, `mobile-app`, `desktop-app`, `protocol`, `packages/rc_core`, `packages/rc_ui` |

## Amaç
Bir cihazda kopyalanan metni öbür cihazda yapıştırmak: telefon ↔ PC ve PC ↔ PC.

## Kabul Ölçütleri (faz sonu demo)
- [ ] Telefonda kopyalanan metin **Gönder** ile PC'nin panosuna geçiyor; Ctrl+V ile yapıştırılıyor.
- [ ] PC'de kopyalanan metin **Al** ile telefonun panosuna geçiyor; başka uygulamaya yapıştırılıyor.
- [ ] İki yön PC ↔ PC'de de çalışıyor.
- [ ] PC'den telefon yönetilirken **Gönder** çalışıyor; **Al** yerine nedeni yazıyor.
- [ ] Türkçe harf, emoji ve çok satırlı metin bozulmuyor.
- [ ] Parola yöneticisinden kopyalanan içerikte önce soruluyor; aktarılınca Win+V geçmişinde ve Android önizlemesinde görünmüyor.
- [ ] Yönetilen cihazda **Pano paylaşımı** kapatılınca iki yön de anlaşılır iletiyle reddediliyor.
- [ ] Günlüklerde pano içeriği yok.

## Kapsam Dışı
Kendiliğinden eşitleme, resim, dosya, biçimli metin, pano geçmişi, Android paylaşım ve metin seçme menüsü, telefonun panosunu PC'den okumak.

## Karara Bağlananlar
| Konu | Öneri | Durum |
|---|---|---|
| Elle mi, kendiliğinden mi | Elle (ADR §1) | ✅ Kabul |
| İçerik türü | Yalnız metin (ADR §3) | ✅ Kabul |
| Hassas içerik | Sorarak aktar (ADR §4) | ✅ Kabul |
| **Pano paylaşımı** anahtarının ilk hâli | Açık (ADR §6) | ✅ Kabul |

# Uygulama Planı

**Global Constraints**
- Kod, ADR-0038 ve bu plan onaylanınca başlar. Yeni paket yok.
- Pano metni günlükte, hata metninde, `toString` çıktısında ve test çıktısında yer almaz.
- Gerçek Windows'ta ya da telefonda doğrulanmamış davranış **denenmedi** diye işaretlenir.
- Metinler Türkçe ve ARB'de; renkler `RcColors`'tan; dokunma alanı ≥ 44 px; durum yalnız renkle anlatılmaz.
- Her görevin commit'i bu dosyadaki kutucuğu ve değişen projenin `docs/code-overview.md`'sini içerir. Push ve merge ayrıca onay ister. İş `release/1.0.0`'a girmez; sürüm numarası 1.0.0 yayımlandıktan sonra kullanıcıyla belirlenir.
- "Tam doğrulama": dört Dart projesinde `flutter analyze` ve `flutter test`; `windows-agent`'ta `go vet ./...` ve `go test ./...`; Android'de `agent-core` ve `app` birim testleri.

**Review Focus**
1. Kullanıcı düğmeye basmadan hiçbir cihazın panosu okunmaz (açılış, yeniden bağlanma ve öne dönme dahil).
2. Hassas içerik onaysız ağa çıkmaz; onaylanınca işaretini kaybetmez.
3. Panoyu kilitli tutan ya da yanıtsız bir program yardımcıyı durdurmaz; ses, kilitleme ve ekran onayı çalışır.
4. Anahtar kapalıyken eski ya da değiştirilmiş kumanda da reddedilir (denetim ajandadır).
5. Metin hiçbir günlüğe düşmez.

## Protokol taslağı

| Metot | `params` | `result` |
|---|---|---|
| `clipboard.get` | `{allowSensitive?: bool}` | `{text, sensitive: bool}` · metin yoksa `{empty: true}` · hassas ve izin verilmemişse `{sensitive: true}` (metinsiz) |
| `clipboard.set` | `{text, sensitive?: bool}` | `{}` |

- `text`: 1 bayt – 128 KiB UTF-8. Satır sonu ağda `\n`; Windows ajanı yazarken `\r\n`'e çevirir, okurken geri çevirir. NUL içeren metin `invalid_params`.
- PC panosundaki metin sınırı aşıyorsa `unavailable`, `data: {reason: "too_large"}`; pano başka programda açık kalırsa `{reason: "busy"}`; anahtar kapalıysa `permission_denied`, `{reason: "clipboard_not_allowed"}`; oturum yoksa `unavailable`.
- Yetenekler: `clipboard.read`, `clipboard.write` (`available`, `no_session`, `no_permission`, `unsupported`). Android'de `clipboard.read` her zaman `unsupported`. Anahtar kapalıysa `no_permission` (kutu görünür, nedenini yazar); değişince `device.capabilitiesChanged` gönderilir.
- `admin.settings`: yeni alan `allowClipboard` (varsayılan `true`).

---

### Task 0: Hazırlık
- [x] **Step 1:** Onay kaydedilir (ADR "Kabul", `docs/README.md`, oturum günlüğü); başlangıç doğrulaması yazılır. Commit `docs(phase-11): faz başladı`

### Task 1: Protokol ve ortak istemci
**Files:** Modify `protocol/README.md` (§5, §5.2, §5.3, §8 ve yeni pano bölümü), `protocol/vectors/`, `packages/rc_core/lib/src/client/`; Test `rc_core/test/client/`
- [x] **Step 1:** Kırmızı testler: boş, hassas ve metinli yanıt; eksik ve hatalı alan; sınır ve sınırı aşan metin (gönderilmeden reddedilir); emoji ve satır sonu; model `toString`'inde metin yok.
- [x] **Step 2:** Uygulama ve şartname. Commit `feat(rc_core): pano istemcisi`

### Task 2: Windows panosu
**Files:** Create `windows-agent/internal/clipboard/` (`text.go`, `clipboard_windows.go`) ve testleri; Modify `internal/helper/`, `cmd/rc-session`
- [x] **Step 1:** Kırmızı testler: satır sonu çevirisi, bozuk UTF-16, sınır; üç hassas işaretin her biri; pano meşgulken kısa aralıklarla en çok 1 sn deneme, sonra `busy`; aynı anda tek pano işi ve süre sınırı (yanıtsız program metni geç üretirse yardımcı takılmaz).
- [x] **Step 2:** Uygulama: `CF_UNICODETEXT` okuma ve yazma kilitli bir iş parçacığında. Commit `feat(windows-agent): pano okuma ve yazma`

### Task 3: Windows servisi ve anahtar
**Files:** Modify `internal/server/{pc,admin}.go`, `internal/config/config.go` ve testleri
- [x] **Step 1:** Kırmızı testler: eşleşmemiş bağlantı; oturum yok; anahtar kapalı (get ve set); anahtar değişince olay; eski `config.json`'da alan yoksa açık; günlükte metin yok.
- [x] **Step 2:** Uygulama. Commit `feat(windows-agent): clipboard metotları ve pano izni`

### Task 4: Android ajanı
**Files:** Modify `agent-core` (`DeviceRouter`, `Capabilities`, `Platform`, sahte platform), `app` (`AndroidPlatform`, `AgentPrefs`, `AgentChannel`); Test `agent-core`
- [x] **Step 1:** Kırmızı testler: `clipboard.set` yazar ve hassas işaretini taşır; `clipboard.get` → `unavailable`; anahtar kapalı; yetenekler; sınır.
- [x] **Step 2:** Uygulama: `setPrimaryClip`, hassassa `android.content.extra.IS_SENSITIVE`. Commit `feat(mobile-app): PC'den gelen metni panoya yazma`

### Task 5: Kumandanın kendi panosu
**Files:** Create `rc_ui` içinde `LocalClipboard` arayüzü ve sağlayıcısı, `mobile-app` Kotlin kanalı, `desktop-app/windows/runner/clipboard.{h,cpp}`; Test sahte kanal ile
- [x] **Step 1:** Kırmızı testler: okuma `{text, sensitive}` döner; boş pano; metin olmayan içerik; yazmada hassas işareti. Android'de önce `getPrimaryClipDescription()` ile işarete bakılır (sistem uyarısı çıkmaz), metin sonra okunur.
- [x] **Step 2:** Uygulama. Commit `feat(rc_ui): yerel pano kanalı`

### Task 6: Arayüz
**Files:** Create `rc_ui/lib/src/screens/device/clipboard_box.dart`; Modify `phone_overview.dart`, `pc_overview.dart`, uzak ekran araç çubuğu, `access_settings.dart`, ARB, `test/fakes.dart`; Test yeni ve ilgili testler
- [x] **Step 1:** Kırmızı testler: kendiliğinden okuma yok; Gönder ve Al; "n karakter kopyalandı" iletisi içerik göstermez; hassas soru, vazgeçme ve onay; boş pano, büyük metin, meşgul pano, kapalı izin iletileri; art arda dokunma; Android hedefinde Al yerine açıklama; eski ajanda kutu yok; erişim anahtarı.
- [x] **Step 2:** Uygulama; a11y, büyük yazı ve görsel testlere eklenir. Android 13+'ta alınan metin için ikinci bir ileti gösterilmez (sistem kendi gösterir). Commit `feat(rc_ui): Pano kutusu ve pano izni`

### Task 7: Kılavuz, doğrulama ve inceleme
- [x] **Step 1:** `docs/user-guide.md`: kullanım, Android kısıtı, hassas içerik ve Win+V notu; tam doğrulama; hata ayıklama APK'sı. Commit `docs(phase-11): pano kılavuzu ve doğrulama`
- [x] **Step 2:** Bağımsız inceleme; bulgular testle düzeltilir.

### Task 8: Gerçek cihazda deneme (kullanıcının PC'si ve telefonu gerekir)
Bulut ortamı bunları göstermez:
- [ ] **PC:** `flutter build windows`; Not Defteri, tarayıcı ve Word'den okuma ve yazma; panoyu meşgul tutan program; yönetici programından kopyalanan metin; kilitli ekran.
- [ ] **PC, hassas içerik:** parola yöneticisi işareti; Win+V geçmişinde görünmeme.
- [ ] **Telefon:** uygulama arka plandayken PC'den **Gönder** panoya yazıyor mu (belgede yazmıyor; çalışmazsa çözüm kullanıcıya sorulur); sistem uyarısı ve önizleme; farklı Android sürümü varsa orada da.
- [ ] **Yanıtsız program:** panonun sahibi donmuşken Gönder ve Al "meşgul" diyor, diğer programların panosu kilitlenmiyor.
- [ ] **PC ↔ PC:** iki yön (ikinci PC gerekir).

### Task 9: Demo (kullanıcıyla)
- [ ] **Step 1:** Kabul ölçütleri denenir. **Step 2:** Kapanış belgeleri; merge ve push yalnız kullanıcı onayıyla.

---

## İlerleme Notları
- **2026-12-22 — Plan yazıldı.** Kod yazılmadı. Android kısıtları ve Windows pano işaretleri resmî belgelerden okundu; Windows sayfaları ağ izni nedeniyle belgelerin GitHub kaynağından okundu.
- **2026-12-22 — Plan onaylandı ve faz başladı.** Kullanıcı: "Onaylıyorum, başla" (dört öneriyle). Başlangıç: Faz 10 sonundaki doğrulama (`2817b84`).
- **2026-12-22 — Doğrulama (bulut).** Dart: rc_core 202 (1 atlandı), rc_ui 411 (görsel testler dahil), mobile-app 25, desktop-app 18 geçti; 1 bilinen Linux hatası (`download_sink_windows_test`). `agent-core` testleri geçti, hata ayıklama APK'sı derlendi. Go: `vet` temiz; Wine'da pano canlı testi ve yardımcı testleri geçti, kalan hatalar önceden bilinenler (`TestProcessListReturnsProcesses`, `TestSystemOnlyDACL`). Masaüstü C++ panosu MinGW ile derlenip Wine'da geçti; `flutter build windows` yapılamadı.
- **2026-12-22 — Bağımsız inceleme.** Yüksek önemde bulgu yok; dokuz bulgu düzeltildi: aşırı büyük istek yardımcı bağlantısını düşürmüyor; "meşgul" denilen yazma sonradan yapılmıyor; donmuş programın panosu açılmıyor; işaretsiz yanıt reddediliyor; yalnız gerçek aktarım günlüğe yazılıyor (Android dahil); masaüstünde yabancı pencere iletisi etkisiz; yetenek yayını ayar yanıtını bekletmiyor; Android hedefinde ne yapılacağı yazıyor; protokol metni düzeltildi.
- **Kabul edilen kenar durum:** gizli içerik sorusu açıkken pano değişirse yeni içerik aktarılır; işareti korunur.
- **Test edilmeyen:** Android `TextClipboard` ve `ClipboardChannel` yalnız derlendi (`app` modülünde birim testi altyapısı yok); gerçek telefonda denenecek (Task 8).
- **2026-12-22 — Eşitleme kendiliğinden oldu (ADR-0043).** Gönder ve Al kalktı; Task 8'deki Gönder/Al denemeleri yerine kılavuzun 12. bölümündeki tablo denenir.

## Gözden Geçirme
