# Faz 13 — Oyun Kolu

| | |
|---|---|
| **Branch** | `phase-13-gamepad` (temel: `phase-12-notification-mirroring` = `27e2d45`) |
| **Durum** | 🚧 Devam ediyor — [ADR-0040](../adr/0040-gamepad.md) |
| **Projeler** | `windows-agent`, `mobile-app`, `protocol`, `packages/rc_core`, `packages/rc_ui` |

## Amaç
Telefonu, PC'de oynanan oyunda Xbox kolu olarak kullanmak; oyun türüne göre profil ve kişisel düzen seçmek.

## Kabul Ölçütleri (faz sonu demo)
- [ ] Sürücü kuruluyken telefonda kol sayfası açılınca PC'de Xbox 360 kolu görünüyor, kapanınca kalkıyor.
- [ ] Kol destekli bir oyun ek ayar yapmadan oynanıyor; iki çubuk ve düğmeler aynı anda çalışıyor.
- [ ] **Yarış** profilinde telefonu eğmek direksiyonu, pedallar gaz ve freni kademeli sürüyor; **ortala** çalışıyor.
- [ ] **Nişancı** profilinde telefonu çevirmek nişanı oynatıyor, telefon dururken nişan kaymıyor.
- [ ] Kullanıcı bir düzeni değiştirip oyun adıyla kaydediyor; uygulama yeniden açılınca düzen duruyor.
- [ ] Oyunun titreşimi telefonda hissediliyor.
- [ ] Çubuk itiliyken Wi-Fi kesilince karakter en geç yarım saniyede duruyor; bağlantı gelince kol sürüyor.
- [ ] İki telefon iki ayrı oyuncu oluyor.
- [ ] Sürücü yokken sayfa ne yapılacağını söylüyor, diğer özellikler etkilenmiyor.

## Kapsam Dışı
Ekran yayını üstünde kol, telefona takılı fiziksel kol, klavye/fareye çevirme, makro, düzen paylaşma, oyuna göre kendiliğinden profil seçme, PlayStation kolu, sürücünün otomatik kurulması, hile korumasını aşma.

## Kararlar
| Konu | Öneri | Durum |
|---|---|---|
| Kullanım | Telefon dokunmatik kol olur, oyun PC ekranında oynanır (ADR §1) | ✅ |
| Sürücü | Önce VIIPER + usbip-win2 (bakımı sürüyor, ücretsiz), yedek ViGEmBus (ADR §5) | ✅ |
| Kurulum | Sürücüyü kullanıcı resmî sayfadan kendisi kurar (ADR §7) | ✅ |
| Hazır profiller | Genel, Yarış, Nişancı, Uçuş ve Dövüş / klasik (ADR §2) | ✅ |
| Kendi düzenin | Yer, boyut, saydamlık, hassasiyet; oyun adıyla kayıt, makro yok (ADR §3) | ✅ |
| Çevrim içi oyunlar | Uyarı gösterilir, koruma aşılmaz (ADR §12) | ✅ |

# Uygulama Planı

**Global Constraints**
- Kod, ADR-0040 ve bu plan onaylanınca başlar. Yeni paket yok; sürücü istemcileri Go'da yazılır, VIIPER'ın GPL'li deposundan kod alınmaz.
- Başka uygulamanın düzeni, görseli ya da adı kopyalanmaz.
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
5. VIIPER sunucusu ağa açık değildir; kayıp ya da takılmış sunucu servisi bekletmez.
6. Algılayıcı yalnız kol ekranı açıkken çalışır.
7. Kol, süren ekran yayınını ve dosya aktarımını bozmaz.

## Protokol taslağı

Kesin hâli: `protocol/README.md` §5.15 ve §11. Taslaktan farkı: `gamepad.ice` yok, adaylar ekran yayınındaki gibi SDP ile gider; `gamepad.status` arıza nedenini (`problem`) de bildirir.

- Yetenek `gamepad.control`. Eski ajan bildirmez, kumanda `unsupported` sayar.

---

### Task 0: Hazırlık
- [x] **Step 1:** Onay kaydedilir (ADR "Kabul", `docs/README.md`, oturum günlüğü). Commit `docs(phase-13): faz başladı`

### Task 1: Sürücü denemesi (kullanıcının PC'si gerekir)
Tasarımın dayandığı varsayımlar burada sınanır; olmazsa ADR değişir.
- [ ] **Step 1:** Kurulumdan önce: Windows sürümü, VIIPER ve usbip-win2'nin güncel sürüm notları, imzalar ve Microsoft'un engel listesi denetlenir; geri yükleme noktası oluşturulur.
- [ ] **Step 2:** Kullanıcı onaylarsa VIIPER'ı kurar. Deneme programı servisten bir kol açar; `joy.cpl` ve bir oyunda görünüyor mu, titreşim geliyor mu, kolun açılması kaç saniye sürüyor, sunucu hangi arayüzü dinliyor bakılır. Kol art arda 50 kez açılıp kapatılır, PC uykudan uyandırılır. Ayrıca: usbip-win2 kurulu değilken sayfa ne yazıyor (şu an "hazır" deyip açarken hata verir), `usbip.exe` özel kapıyla ve yönetici olmadan bağlanıyor mu, ikinci bir VIIPER örneği açıkken ne oluyor, VIIPER'ın kendi ayar dosyası otomatik takmayı kapatabiliyor mu.
- [ ] **Step 3:** Sorun çıkarsa VIIPER kaldırılıp aynı deneme ViGEmBus ile yapılır.

**Sıra (kullanıcı kararı):** Task 2–8 bu denemeden önce yapılır; deneme kullanıcının PC'sindeki oturumda yapılana kadar sürücü kısmı **denenmemiştir**.

### Task 2: Protokol ve ortak istemci
**Files:** Modify `protocol/README.md`, `protocol/vectors/`, `packages/rc_core/lib/src/client/`
- [x] **Step 1:** Kırmızı testler: ikili biçim (iki dilde ortak vektörler), sıra numarasının başa dönmesi, eksik ve fazla bayt, hatalar.
- [x] **Step 2:** Uygulama ve şartname. Commit `feat(rc_core): oyun kolu istemcisi`

### Task 3: Windows ajanı
**Files:** Create `windows-agent/internal/gamepad/{backend,viiper,vigem_windows,manager}.go`; Modify `internal/server`
- [x] **Step 1:** Kırmızı testler (sahte sürücüyle): açma, dört kol sınırı, eski paketin atılması, 500 ms sessizlikte bırakma, kopma ve iptalde kaldırma, titreşim, sürücü hatası; VIIPER için sahte TCP sunucusu: kısmi okuma, yanıtsız sunucu, kapanma, ağa açık adres.
- [x] **Step 2:** Görüntüsüz WebRTC bağlantısı, yönetici, VIIPER istemcisi ve ViGEmBus yedeği. Commit `feat(windows-agent): oyun kolu`

### Task 4: Telefon bağlantısı
**Files:** Create `packages/rc_ui/lib/src/gamepad/{pad_input,pad_layout,pad_sender,pad_device,gamepad_peer,gamepad_session}.dart`; Test sahte bağlantıyla
- [x] **Step 1:** Kırmızı testler: aynı anda çok parmak, çubuk ölü bölgesi ve daire sınırı, 100 ms yineleme, arka planda bırakma, yeniden bağlanma.
- [x] **Step 2:** Uygulama. Commit `feat(rc_ui): oyun kolu bağlantısı`

### Task 5: Kol ekranı ve genel profil
**Files:** Create `packages/rc_ui/lib/src/screens/device/gamepad_page.dart`, `packages/rc_ui/lib/src/gamepad/gamepad_screen.dart`; Modify `device_sections.dart`, ARB
- [x] **Step 1:** Kırmızı testler: sürücü yok, dolu, bağlı, koptu; yalnız Windows cihazda ve telefondaki kumandada görünür; yatay ekran, çentik ve geri tuşu.
- [x] **Step 2:** Uygulama: tam ekran kol, titreşim ayarı, ekranın açık kalması, çevrim içi oyun uyarısı; a11y ve görsel testler. Commit `feat(rc_ui): Oyun kolu bölümü`

### Task 6: Oyun profilleri ve hareket
**Files:** Create `mobile-app/android/app/…/GamepadChannel.kt`; Modify `pad_input.dart`, `pad_layout.dart`
- [x] **Step 1:** Kırmızı testler: eğme açısından çubuğa (iki yatay yön, ölü bölge, en büyük açı, ortalama), pedallar, jiroskoptan sağ çubuğa (dururken sıfır, hassasiyet, ters eksen, nişan düğmesi), algılayıcısız telefon, ekran kapanınca algılayıcının durması.
- [x] **Step 2:** Yarış, Nişancı, Uçuş ve Dövüş / klasik. Commit `feat(rc_ui): oyun profilleri`

### Task 7: Kendi düzenin
**Files:** Create `packages/rc_ui/lib/src/gamepad/layout_editor.dart`; Modify kayıt deposu, ARB
- [x] **Step 1:** Kırmızı testler: kopyalama, taşıma, boyut, saydamlık, gizleme, geri alma, ekran dışına çıkmama, başka ekran oranında açma, adla kayıt, bozuk kaydın atlanması, ilk hâline döndürme.
- [x] **Step 2:** Uygulama; sürüklemeden de (düğmelerle) taşınabilir. Commit `feat(rc_ui): oyun kolu düzenleyicisi`

### Task 8: Kılavuz, doğrulama ve inceleme
- [x] **Step 1:** `docs/user-guide.md` (kurulum, kaldırma, uyarılar); tam doğrulama; hata ayıklama APK'sı. Commit `docs(phase-13): oyun kolu kılavuzu ve doğrulama`
- [x] **Step 2:** Bağımsız inceleme; bulgular testle düzeltilir.

### Task 9: Gerçek cihazda deneme (kullanıcının PC'si ve telefonu gerekir)
- [ ] Gecikme ölçümü (Wi-Fi 5 GHz ve 2,4 GHz), bir saatlik oyun, telefonun ısınması ve pili, iki telefon, eğme ve nişan hassasiyeti (en az bir yarış ve bir nişancı oyunu), uyku sonrası, sürücü kaldırılınca davranış.

### Task 10: Demo (kullanıcıyla)
- [ ] **Step 1:** Kabul ölçütleri denenir. **Step 2:** Kapanış belgeleri; merge ve push yalnız kullanıcı onayıyla.

---

## İlerleme Notları
- **2026-12-22 — Plan yazıldı.** Kod yazılmadı, sürücü kurulmadı. Sürücü bilgisi GitHub'daki proje sayfalarından, Microsoft belgeleri GitHub kaynağından okundu; libvirtualhid fiyatı ve ViGEmBus'ın kapanış açıklaması yalnız arama özetinden. Doğrulanamayan: engel listesi, oyun yapımcılarının resmî tutumu.
- **2026-12-22 — Plan genişletildi.** Kullanıcının isteğiyle oyun profilleri ve kişisel düzen eklendi; ilk sürücü önerisi VIIPER oldu, ViGEmBus yedeğe geçti. PC Remote'un resmî sayfaları açılamadı, özellikleri ikincil kaynaklardan. Kod yazılmadı.
- **2026-12-22 — Onay.** Kullanıcı planı dört öneriyle onayladı; PC denemesi sona kaldı.
- **2026-12-22 — Telefon tarafı (Task 4–7).** Dört görev aynı dosyaları paylaştığı için tek commit oldu. Eğme ve nişan yönleri yalnız hesapla sınandı; gerçek telefonda denenmedi.
- **2026-12-22 — Bağımsız inceleme.** Düzeltildi: VIIPER kol açamazsa ViGEmBus denenir; kapanan kol yeni açılışı engellemez; boyut değişince takılı kalan düğme; yeniden bağlanınca basılı düğmenin gitmemesi; uçuşta düz duruşun erken alınması; WebRTC eşinin bırakılması; düzenleyicide ikinci parmak. Açık: aynı bırakma eksiği ekran yayını eşinde de (`WebRtcScreenPeer`, Faz 13 öncesi) var.
- **2026-12-22 — Sürücü uygulamadan kuruluyor (ADR-0044).** PC denemesinde kurulum paketi seçeneği ve ayarlardaki **Kur** da denenir.

## Gözden Geçirme
