# Faz 14 — Bluetooth Klavye, Fare ve Kol

| | |
|---|---|
| **Branch** | `phase-14-bluetooth-input` (temel: `phase-13-gamepad` = `49b5578`) |
| **Durum** | 🚧 Kod ve bağımsız inceleme tamam; bilgisayarla deneme açık — [ADR-0041](../adr/0041-bluetooth-input-device.md) |
| **Projeler** | `mobile-app`, `packages/rc_ui` |

## Amaç
Telefonu, ağ ve ajan olmadan PC'nin Bluetooth klavyesi, faresi ve oyun kolu yapmak.

## Neden iki faz?
Bu faz ile [Faz 15](phase-15-bluetooth-transport.md) yalnız "Bluetooth" adını paylaşır; ortak kodları izin isteme ve eşlenmiş aygıt listesidir. Bu faz yalnız telefonu değiştirir, ajanı ve protokolü değiştirmez. Faz 15 üç dilde ağ katmanına dokunur. İkisinin de başta sınanacak ayrı bir engeli var; ayrı olunca biri tutmazsa öteki sürer. Bu faz önce gelir: daha küçük, tek başına kullanılabilir.

## Kabul Ölçütleri (faz sonu demo)
- [ ] Wi-Fi kapalıyken, ajan kurulu olmayan bir Windows PC'de fare, tıklama, kaydırma ve yazma çalışıyor.
- [ ] Türkçe Q'da `ğüşıöçİ@€` doğru yazılıyor; yazılamayan karakter söyleniyor.
- [ ] Kol `joy.cpl`'de görünüyor; en az bir oyunda Steam Input ile oynanıyor.
- [ ] Tuş basılıyken uygulama arka plana alınınca ya da Bluetooth kapanınca PC'de tuş takılı kalmıyor.
- [x] Uygulama yeniden açılınca seçili PC'ye tek dokunuşla bağlanıyor.
- [ ] Desteklemeyen telefonda sayfa nedenini söylüyor; izin reddi uygulamayı bozmuyor.

## Kapsam Dışı
Ekran kapalıyken çalışma, kol titreşimi, Xbox kolu gibi görünme, iOS, PC uygulamasının Bluetooth klavye olması, TV desteğinin sınanması.

## Kararlar
| Konu | Öneri | Durum |
|---|---|---|
| Faz ayrımı | İki faz; önce bu | ✅ Onaylandı (2026-12-22) |
| Kol | Eklenir, sınırı sayfada yazar; oyunda önerilen yol Wi-Fi kolu (ADR §1) | ✅ Onaylandı (2026-12-22) |
| Klavye düzeni | Türkçe Q varsayılan, İngilizce (ABD) seçilebilir (ADR §4) | ✅ Onaylandı (2026-12-22) |
| İlk deneme | Küçük APK hazır; deneme ertelendi, kod önce yazılıyor (Task 1) | Kullanıcı istedi (2026-12-22) |

# Uygulama Planı

**Global Constraints**
- Kod, ADR-0041 ve bu plan onaylanınca başlar. Yeni paket yok; GPL kod alınmaz.
- Denenmemiş davranış **denenmedi** diye yazılır. Bulut ortamında Bluetooth yoktur.
- Metinler Türkçe ve ARB'de; renkler `RcColors`'tan; dokunma alanı ≥ 44 px.
- Her görevin commit'i kutucuğu ve `docs/code-overview.md`'yi içerir. Push ve merge ayrıca onay ister. İş `release/1.0.0`'a girmez.

**Review Focus**
1. Hiçbir çıkış yolunda tuş ya da düğme basılı kalmaz.
2. Yalnız kullanıcının seçtiği bilgisayara bağlanılır ve girdi gider.
3. Yazılan metin günlüğe geçmez.
4. Sayfa kapanınca kayıt silinir; telefonun kendi Bluetooth klavyesi yeniden çalışır.

---

### Task 0: Hazırlık
- [x] Onay kaydedilir (ADR "Kabul", `docs/README.md`, oturum günlüğü). Commit `docs(phase-14): faz başladı`

### Task 1: Telefon denemesi (kullanıcının telefonu ve PC'si gerekir) — ertelendi, diğer görevler bunu beklemez
- [x] **Step 1:** Yalnız profili açan, kayıt olan ve harf, fare hareketi, kol düğmesi gönderen küçük APK (bulutta derlenir, depoya girmez).
- [ ] **Step 2:** Kullanıcı dener: telefon modeli ve Android sürümü, profil var mı, Windows eşlemesi, önceden eşliyken davranış, kopunca basılı tuş, kilit ekranı, `joy.cpl`, bir oyun.
- [ ] **Step 3:** Profil yoksa özellik o telefonda kullanılamaz (sayfa nedenini yazar) ve faz burada durur; sonuç ADR'ye yazılır, BLE seçeneği kullanıcıya sorulur.

### Task 2: Raporlar ve tuş düzenleri
**Files:** Create `packages/rc_ui/lib/src/bluetooth_input/{hid_reports,key_layouts}.dart`
- [x] **Step 1:** Kırmızı testler: HID tanımının baytları, klavye (6 tuş sınırı), fare (hareketin bölünmesi, tekerlek), kol (eksen uçları, yön tuşları), iki düzenin bütün karakterleri, olmayan karakter, boş rapor.
- [x] **Step 2:** Uygulama. Commit `feat(rc_ui): Bluetooth giriş raporları`

### Task 3: Android kanalı
**Files:** Create `mobile-app/android/app/src/main/kotlin/io/rcontrol/mobile/BluetoothInputChannel.kt`; Modify `MainActivity.kt`, `AndroidManifest.xml`
- [x] **Step 1:** Durum makinesi testleri (saf Kotlin): profil yok, izin yok, Bluetooth kapalı, kayıt, bağlanma, kopma, arka plan, dönüş.
- [x] **Step 2:** Kanal: izinler, görünürlük, eşlenmiş liste, bağlanma, rapor gönderme, bırakma. Commit `feat(mobile-app): Bluetooth HID kanalı`

### Task 4: Sayfa
**Files:** Create `packages/rc_ui/lib/src/screens/bluetooth_input_page.dart`; Modify cihaz listesi, `gamepad/`, ARB
- [x] **Step 1:** Kırmızı testler: durum ekranları, Fare, Klavye, Kol, sekme değişince ve sayfa kapanınca bırakma, bağlantı kaybı; golden.
- [x] **Step 2:** Uygulama; kol yüzeyi, profiller ve düzenler yeniden kullanılır. Commit `feat(rc_ui): Bluetooth ile kumanda sayfası`

### Task 5: Kılavuz, doğrulama ve inceleme
- [x] Kılavuz (eşleme, eski eşlemeyi silme, Steam Input, erişimi kaldırma); tam doğrulama; APK. Commit `docs(phase-14): Bluetooth giriş kılavuzu ve doğrulama`
- [x] Bağımsız inceleme ve düzeltmeler (sonuç: Gözden Geçirme).

### Task 6: Demo (kullanıcıyla)
- [ ] Kabul ölçütleri denenir; gecikme ve pil not edilir. Merge ve push yalnız kullanıcı onayıyla.

---

## İlerleme Notları
- **2026-12-22 — Plan yazıldı.** Kod yazılmadı, hiçbir şey cihazda denenmedi. Microsoft ve Android kaynak kodu sayfalarının bir kısmı arama özetinden okundu. Doğrulanamayan: kullanıcının telefonunda profilin açık olması, Windows'un tanımı saklama davranışı, ani kopmada tuşun bırakılması, gecikme.
- **2026-12-22 — Faz onaylandı.** Kullanıcı planı kararlarıyla onayladı. Sıradaki iş Task 1; telefon denemesi geçilmeden Task 2'ye başlanmaz.
- **2026-12-22 — Deneme APK'sı hazır (Task 1, Step 1).** Ayrı uygulama ("BT Deneme", `io.rcontrol.bttest`), hata ayıklama imzalı, internet izni yok; depoya girmedi. Bulutta sınanan: HID tanımındaki rapor boyları, tuş tablosu, bağlantı yokken düğmelerin uygulamayı düşürmemesi (Robolectric, API 29 ve 34). **Denenmedi:** gerçek telefon, Windows eşlemesi, tuşların PC'de çıkışı. Step 2 kullanıcıyı bekliyor.
- **2026-12-22 — Deneme ertelendi.** Kullanıcının bilgisayarı yanında değil; geliştirmeye başlanmasını istedi. Task 2–5 cihaz denemesi olmadan yapılır, sonuç kodu değiştirebilir.
- **2026-12-22 — Task 2–5 kodlandı.** Testler: `rc_ui` 514, `rc_core` 212 (1 atlandı), `mobile-app` 27, `agent-core` 268 geçti; çözümleyici temiz; hata ayıklama APK'sı derlendi. `desktop-app`'te bir test Linux'ta kalıyor (Windows yol ayracı bekliyor); bu faz `desktop-app`'i değiştirmedi. Yazanın gözden geçirmesinde düzeltilenler: kullanıcı bağlantıyı kestikten sonra kendiliğinden bağlanan bilgisayar artık sorulur; rapor sorgusuna yalnız seçili bilgisayar gerçek durumu görür; sekme değişirken yüzeyde kalan parmak tık üretmez.
- **Denenmedi (gerçek cihaz gerekir):** uygulamanın izin ve görünürlük pencereleri, Windows eşlemesi ve HID tanımının kabulü, Türkçe Q harfleri, `joy.cpl` ve oyun, ani kopmada basılı tuş, kilit ekranı, arka plandan dönünce yeniden bağlanma, gecikme ve pil. `BluetoothInputChannel` yalnız derlendi; otomatik testi yoktur.
- **2026-12-22 — Telefon kısmı denendi (Task 1, Step 2'nin bir bölümü).** Deneme uygulamasının raporu, kullanıcının ekran görüntüsünden başka bir oturumda aktarıldı: Samsung SM-A346E, Android 16 (API 36); HID profili var, kayıt tamam, görünürlük ve bağlanma istendi. Rapor "Bağlanıyor…" satırında bitiyor, bilgisayar yanında değildi. Bilgisayara bağlanma, tuş, fare ve kol hâlâ denenmedi; Step 2 açık kalır.
- **2026-12-23 — Bilgisayara bağlanamama çözümlendi (1.14.3).** Neden: eşleme sayfa kapalıyken yapılmış, Windows telefonu klavyesiz kaydetmiş (ADR-0041 uygulama notu). Uygulama artık bunu ayırt edip adımları söylüyor. Kullanıcının onayıyla eşleme yenilendi; bağlanma, fare, tuşlar (Türkçe harfler) ve kol telefonda ve Windows 11'de çalıştı. Açık kalan: kaydırma, bir oyunda deneme, kilit ekranı.

## Gözden Geçirme

**2026-12-22 — Bağımsız inceleme (`49b5578..3e01c1d`).** Kodu yazan bağlamı görmeyen ayrı bir ajan yaptı: 1 kritik, 1 önemli, 6 küçük bulgu. Hepsi kodda doğrulandı ya da makul bulundu ve düzeltildi; onaylı karar değişmedi.

| # | Önem | Bulgu | Düzeltme |
|---|---|---|---|
| 1 | Kritik | Yarış ya da Uçuş düzeninde kol kapanırken gelen son eğim yeniden gidiyor, direksiyon ve gaz PC'de basılı kalıyordu | Ekran kapanırken hareket durur, en son boş kol raporu gider |
| 2 | Önemli | Sayfa açıkken Bluetooth kapatılıp açılınca "açılamadı"da kalabiliyordu | Eski profil nesnesi bırakılır, yenisi istenir |
| 3 | Küçük | Kol ekranında neden yanlış, "Yeniden bağlan" bazı durumlarda etkisizdi | Neden duruma göre yazılır; düğme Bluetooth'u açar, yeniden dener ya da görünmez |
| 4 | Küçük | Ctrl + simge yanlış kısayol gönderiyordu (Ctrl + `@` → Ctrl + Q) | Simgenin kendi Shift ya da AltGr'si de basılır; Ctrl yalnız ilk karaktere uygulanır |
| 5 | Küçük | Yeni onaylanan bilgisayarda Caps Lock durumu kayboluyordu | Onay beklerken gelen ışık saklanır |
| 6 | Küçük | Boş raporların hemen ardından bağlantı kesiliyordu | Gönderim hemen durur, kesme 200 ms bekler |
| 7 | Küçük | Eski bilgisayar kopmadan yenisine bağlanılıyordu | Kopma beklenir (en çok 2 sn) |
| 8 | Küçük | Rapor sorgusu bırakılmış tuşu ve eski fare hareketini döndürebiliyordu | Bırakınca silinir, hareket saklanmaz |

6 ve 7 gerçek cihazda ayrıca denenmelidir. Testler: `rc_ui` 520, `rc_core` 212 (1 atlandı), `mobile-app` 27, `agent-core` 274 geçti; APK derlendi; `desktop-app`'teki Windows yolu testi Linux'ta yine kalıyor. Düzeltmeler ikinci bir incelemeden geçmedi.
