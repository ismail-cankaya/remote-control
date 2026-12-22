# Faz 7 — Paketleme ve Sağlamlaştırma

| | |
|---|---|
| **Branch** | `phase-7-packaging` |
| **Durum** | ✅ Tamamlandı (2026-12-22, kullanıcı onayıyla; ölçülmeyenler aşağıda "Kapanış"ta) |
| **Projeler** | `installer` (yeni), `windows-agent`, `desktop-app`, `mobile-app`, `packages/rc_ui`, `packages/rc_core`, `docs` |

## Amaç
Günlük kullanıma hazır, kurulabilir ve dayanıklı hale getirmek.

## Kabul Ölçütleri (faz sonu demo)
- [x] Windows kurulum paketi: servis kaydı, yardımcı, masaüstü uygulaması, Defender istisnası önerisi, kaldırma.
- [x] İmzalı (kendi anahtarınla) APK.
- [x] Tailscale üzerinden uçtan uca test: panel, dosya, iki yönlü ekran.
- [x] Bağlantı kopunca otomatik yeniden bağlanma; anlaşılır Türkçe hata mesajları.
- [x] Kullanım kılavuzu (`docs/`): kurulum, eşleştirme, VPN uyarısı ("portu internete açma").

## Faz Başında Karara Bağlananlar
| Konu | Karar | Durum |
|---|---|---|
| Windows kurulum aracı, yerleşim, güncelleme ve kaldırma | [ADR-0032](../adr/0032-windows-installer-inno-setup.md) — Inno Setup 6, `%ProgramFiles%\RemoteControl`, Defender istisnası isteğe bağlı | ✅ Kabul |
| APK sürüm imzası ve anahtarın saklanması | [ADR-0033](../adr/0033-apk-release-signing-key.md) — kendi anahtar, `%USERPROFILE%\.rc-keys`, `key.properties` git dışı | ✅ Kabul |
| Bağlantı kopunca davranış | [ADR-0034](../adr/0034-automatic-reconnect.md) — artan aralıkla (1→30 sn) otomatik yeniden bağlanma, yayın ve aktarım bir kez sürdürülür | ✅ Kabul |
| Android gelişmiş mod (Shizuku/ADB) | Faz 6 notu: ertelenmesi önerildi | ⏳ Kullanıcı kararı |

## Faz 6'dan devralınanlar
- **Fare kayması (Faz 5 hatası):** telefondan PC kontrolünden sonra tıklamalar hem PC faresinde hem uzaktan kayıyordu, yeniden başlatma düzeltti; takılı tuş yolları loglarla elendi; teşhis loglaması `cdb7282`'de. Şüpheli: ikinci monitör (18 Aralık 23:52, monitör 1), karma GPU (Intel ekran, NVIDIA kodlama).
- **Ölçüm:** Faz 6 demosunda ölçülmeyen fps, gecikme ve `rc_desktop.exe` CPU (ADR-0030 §12).
- **Ertelenen küçük bulgular:** Faz 5 §Gözden Geçirme 1, 2, 4 (kapanışta `ReleaseAll` sırası, ICE `disconnected`'da tuş bırakma, sürüklemede kip değiştirme) ve Faz 6'nın ertelenenleri (gereksiz `screen.resized`, kurulumda projeksiyon kaybı, `end()` yarışı, DataChannel `dispose`).

## Adımlar

Her task kendi commit'iyle biter; kod task'larında önce test (kırmızı → yeşil). Push ve merge yalnız kullanıcı onayıyla.

### Task 1: Fare kayması — tekrar ve kök neden
- [ ] **Step 1:** Kullanıcı yeni yardımcıyı kurar (servis durdur → `windows-agent\scripts\build.ps1` → servis başlat), ikinci monitörü bağlar ve o monitörde iki yayın yapar: (a) yalnız izleme 1 dk, (b) tıklayarak 1 dk; her yayından sonra PC faresi denenir. Kayma olursa yeniden başlatmadan loglar kopyalanır.
- [ ] **Step 2:** `screen.log`'daki `ekran teşhisi` / `yayın monitörü` / `tıklama` satırlarıyla kök neden yazılır: (a)'da kayma → yakalama (ddagrab/nvenc, karma GPU); yalnız (b)'de → giriş (SendInput koordinat eşlemesi). Bulgu bu dosyaya; mimari karar gerekirse yeni ADR önerisi.
- [ ] **Step 3:** Düzeltme testle (`fix(windows-agent): …`), ardından kullanıcı aynı denemeyi tekrarlar.

### Task 2: Ekran yardımcısı sağlamlaştırma (ertelenen bulgular)
- [x] **Step 1:** Kapanışta önce giriş kapanır ve `ReleaseAll`, sonra yakalama durur (test: yakalama takılsa da tuşlar bırakılır).
- [x] **Step 2:** ICE `disconnected` olunca yardımcıya `releaseAll` (yayın sürer).
- [x] **Step 3:** `rc_ui`: kip değişince ve ekran görünümü kapanınca süren sürükleme bırakılır; dokunma zamanlayıcısı yalnız son parmak kalkınca durur (incelemede etkisiz çıktı: ikinci parmak değince uzun basma zaten kapalı; değiştirilmedi).
- [x] **Step 4:** Faz 6'nın ertelenen küçük bulguları (yukarıdaki liste) tek tek; değmeyenler gerekçesiyle "kapsam dışı" işaretlenir.

### Task 3: Sürüm tek kaynak ve derleme betikleri
- [x] **Step 1:** Ajan sürümü (`internal/version`) ile `desktop-app`/`mobile-app` `pubspec.yaml` sürümleri `0.7.0`'a; uyuşmazlığı yakalayan küçük test/betik denetimi.
- [x] **Step 2:** `installer/build.ps1`: `windows-agent\scripts\build.ps1` → `flutter build windows --release` → çıktıları `installer/stage/`'e toplar (sürüm uyuşmazlığında durur). `installer/stage/` ve `installer/dist/` `.gitignore`'a.

### Task 4: Windows kurulum paketi (ADR-0032)
- [x] **Step 1:** Inno Setup 6 kurulumu: GitHub erişimi dönünce winget ile 6.7.3 kuruldu (kullanıcı klasörüne: `%LOCALAPPDATA%\Programs\Inno Setup 6\ISCC.exe`; `installer/build.ps1` her iki yeri arar).
- [x] **Step 2:** `installer/remote-control.iss`: x64, yönetici; `%ProgramFiles%\RemoteControl` (+ `app\`); kurulu servisi durdur + `rc-service uninstall`, kopyala, `rc-service install`; Başlat menüsü + isteğe bağlı masaüstü kısayolu; açıklamalı Defender istisnası seçeneği (varsayılan işaretsiz).
- [x] **Step 3:** Kaldırıcı: servis durdur + `rc-service uninstall`, eklendiyse Defender istisnasını sil, `%ProgramData%\RemoteControl` için soru (varsayılan koru).
- [x] **Step 4:** Gerekirse `rc-service`'e kurulum dostu ayrıntılar (çıkış kodları, `uninstall`'da servis durdurma bekleme, "silinmek üzere işaretli" durumunda yeniden deneme) — testle.
- [x] **Step 5:** Elle doğrulama (kullanıcıyla): temiz kurulum, eşleşmenin korunduğu güncelleme (eski geliştirme kurulumunun üstüne), kaldırma (veri korunarak / silinerek), Defender istisnası.

### Task 5: İmzalı APK (ADR-0033)
- [x] **Step 1:** `build.gradle.kts`: `key.properties` varsa `release` imza ayarı; yoksa `release` görevleri anlaşılır hatayla durur. `key.properties.example`, `.gitignore`'a `key.properties`.
- [x] **Step 2:** Kullanıcı anahtarı kendi üretir (komut kılavuzda; şifreleri kullanıcı girer) ve yedekler.
- [ ] **Step 3:** (derleme ve imza doğrulaması ✅; telefonda kaldır-kur kullanıcıda) `flutter build apk --release` → `apksigner verify --print-certs` ile imza doğrulanır; kullanıcı telefonda bir kez kaldır-kur ve yeniden eşleştirme yapar.

### Task 6: Otomatik yeniden bağlanma (ADR-0034)
- [x] **Step 1:** `rc_ui`: oturum durum makinesi — `bağlı` / `yeniden bağlanıyor(n)` / `kalıcı hata`; artan aralık (sahte saatle test), geçici ve kalıcı hata ayrımı, ön plana dönüşte ve "Şimdi dene"de hemen deneme, panelden çıkınca durma.
- [x] **Step 2:** Panel: son bilinen içerik + "Yeniden bağlanıyor…" şeridi; yeniden bağlanınca sağlayıcılar tazelenir.
- [x] **Step 3:** Ekran görünümü: kopmada yayın açıksa yeniden bağlanınca bir kez aynı monitör/kaliteyle yeniden başlatma; olmazsa "Yayın kesildi — Yeniden başlat".
- [x] **Step 4:** Aktarımlar: yarım kalanlar bir kez otomatik sürdürülür; olmazsa "Devam et" (mevcut düğme).
- [x] **Step 5:** `rc_core` birlikte çalışma testi: yayın sürerken kumanda bağlantısı kopar → aynı kimlikle hemen yeniden bağlanır ve yayını "meşgul" almadan başlatır (Go ve JVM ajanı).

### Task 7: Anlaşılır Türkçe hata mesajları
- [x] **Step 1:** Her `RcClientException` türü (ve sık `RcRemoteException` kodları) için tek eşleme işlevi ve l10n metinleri: ne oldu + ne yapılmalı. Ham `toString()` arayüzde görünmez (test: bütün türler eşlenmiş).
- [ ] **Step 2:** (kod ✅, ekran görüntüsüyle gözden geçirme Task 9'da kullanıcıyla) Panel, dosyalar, ekran, eşleştirme ekranlarında bu eşlemenin kullanılması; ekran görüntüsüyle gözden geçirme.

### Task 8: Kullanım kılavuzu
- [x] **Step 1:** `docs/user-guide.md` (Türkçe): PC kurulumu (SmartScreen, Defender seçeneği), telefona APK kurulumu ve izinler (erişilebilirlik, bildirim, pil), eşleştirme, LAN ve VPN (Tailscale) ile kullanım, **"portu internete açma"** uyarısı, güncelleme, kaldırma, sorun giderme (loglar nerede), APK anahtarının yedeği.
- [x] **Step 2:** `README.md`'den kılavuza bağlantı.

### Task 9: Uçtan uca test ve ölçüm (kullanıcıyla)
- [ ] **Step 1:** Kurulum paketi + imzalı APK ile, telefon mobil veride ve Tailscale üzerinden: panel, dosya (sürdürme dahil), PC ekranı, telefon ekranı, kopma → otomatik yeniden bağlanma.
- [ ] **Step 2:** Ölçüm: PC→telefon ve telefon→PC yayında fps, gecikme, `rc_desktop.exe` ve ajan CPU %; sonuçlar "İlerleme Notları"na.

### Task 10: Faz kapanışı
- [x] **Step 1:** Tam doğrulama: Go `go test ./...`, `agent-core` testleri, Dart testleri ve analiz, birlikte çalışma, `installer/build.ps1`, `flutter build apk --release`.
- [x] **Step 2:** Son inceleme (bağımsız inceleyici), bulgular testle düzeltilir.
- [ ] **Step 3:** Commit `docs(phase-7): faz kapanışı, gözden geçirmeye hazır`; merge (`test`, sonra `main`) ve push yalnız kullanıcı onayıyla.

## İlerleme Notları

- **2026-12-21 — Faz başladı.** Faz 6 `test` ve `main`'e merge edildi (yerelde; push bu ağda GitHub'a TLS bağlantısı kesildiği için yapılamadı). `phase-7-packaging` `main`'den açıldı. ADR-0032–0034 kullanıcı onayıyla kabul edildi. Inno Setup'ın winget kurulumu aynı nedenle başarısız oldu (indirme GitHub'dan).

- **2026-12-21 — Task 2 tamam.** Commit'ler: `66c0634` (kapanışta önce `ReleaseAll`), `58e5517` (ICE `disconnected` → `releaseAll`), `710f5c1` (rc_ui: kip değişimi/Durdur/arka plan sürüklemeyi bırakır), `d9082da` (aynı boyutlu ekran olayı yok sayılır), `95ca341` (`end` ile giriş döngüsü yarışı — gerçek iş parçacıklı testle yeniden üretildi), `ea9d661` (kurulumda projeksiyon kaybı, otomatik onay yalnız erişilebilirlik bağlıyken, onay günlüğünde kumanda/zaman, DataChannel kapatma). Doğrulama: Go `screen`, `screenhelper`; `agent-core` 226 test; rc_ui 145, desktop 9, mobile 22 test; `flutter analyze` temiz; birlikte çalışma 10/10; `flutter build apk --debug` ✅. Uygulama modülündeki (`app`) değişikliklerin birim testi yok (Robolectric yok); derleme ve elle demoda doğrulanacak.

- **2026-12-21 — Task 3 tamam.** `c70db83`: sürüm `0.7.0` (ajan `internal/version`, `desktop-app`/`mobile-app` `0.7.0+7`, rc_ui `rcAppVersion` — kumandanın `hello`'daki sürümü artık sabit `0.1.0` değil); `internal/version` testi dört kaynağı karşılaştırır (servis testindeki sabit `version=0.1.0` da düzeltildi). `a081f0e`: `installer/build.ps1` sürümü denetler, ajan betiğini (vet, test, FFmpeg, derleme) ve `flutter build windows --release`'i çalıştırır, `installer/stage/`'e kurulumdaki yerleşimle toplar (`rc-service.exe`, `rc-session.exe`, `ffmpeg.exe` + lisans, `app\`, `VERSION`); `remote-control.iss` eklenince Inno Setup ile `installer/dist/`'e derler. Denendi: tam derleme ✅ (`rc_desktop.exe` ürün sürümü `0.7.0+7`), `pubspec` `0.7.1` yapılınca betik "Sürüm uyuşmuyor" ile 1 koduyla durdu.
- **2026-12-21 — Task 6 tamam.** `6f3b7cd` (rc_ui: kurulu bağlantı koparsa 1, 2, 4, 8, 16, 30 sn ±%20 aralıkla yeniden bağlanma; yalnız `RcConnectionClosed`/`RcUnreachable`/`RcTimeout`; panelde son içerik + "Yeniden bağlanıyor… (n. deneme)" + "Şimdi dene"; ön plana dönüşte hemen deneme; panelden çıkınca durur; kalıcı hatada hata ekranı; beklerken sistem bilgisi yoklanmaz), `b169a8d` (ekran yayını kopunca `interrupted` evresi, yeniden bağlanınca bir kez aynı monitör/kalite/gizli gösterge isteğiyle başlatma; tutmazsa "Yayın kesildi" + "Yeniden başlat"), `bbc8774` (kopma yüzünden duraklayan aktarımlar yeniden bağlanınca bir kez sürer; kullanıcının duraklattıkları sürmez), `23a2e53` (birlikte çalışma testi). İlk açılıştaki bağlantı hatası bilerek kendiliğinden denenmez (hata ekranı + "Yeniden bağlan"). Bilinen sınır: ICE yayını WebSocket kopmadan önce düşürürse görünüm bugünkü gibi "ice" nedeniyle kapanır. Doğrulama: rc_ui 158, desktop 9, mobile 22 test (3 kez art arda yeşil); `flutter analyze` temiz; birlikte çalışma Go+JVM yeni test ✅.
- **~~Açık bulgu~~ Düzeltildi (`d53dbc3`, aşağıda): duraklatılan yükleme hemen sürdürülünce 409.** Birlikte çalışma `dosyalar` testi Go ajanında ~1/3 kırmızı (değişiklik geri alınınca da): istemci yüklemeyi iptal edip hemen sürdürünce ajan eski PUT'u henüz bitirmemiş oluyor ve `HEAD upload` "aynı hedefe başka yükleme" diye 409 veriyor; kullanıcı "Duraklat"tan hemen sonra "Devam et"e basarsa çakışma ("Üzerine yaz / Atla") görür. Otomatik sürdürmede bekleme ≥ 1 sn olduğu için olası değil. Öneri: ajan aynı kumandanın aynı hedefe yeni `HEAD`'inde eski yüklemenin bitmesini kısa süre bekler (testle) — Task 10 incelemesinden önce ele alınacak.

- **2026-12-21 — Task 4 Step 1–4 tamam; Step 5 (elle doğrulama) kullanıcıyı bekliyor.** `e3c4ca4`: `rc-service` çıkış kodları (0 tamam, 1 diğer, 2 kullanım, 3 kurulu değil, 4 silinmek üzere işaretli, 5 yönetici, 6 zaten kurulu — testli; `.iss` bunlara göre davranır); `uninstall` kaydı sildikten sonra kalkmasını 10 sn'ye kadar bekler, `install` "silinmek üzere işaretli" kayıtta 10 sn'ye kadar yeniden dener (kaldır-hemen-kur yarışı; `retryWhile` testli). `installer/remote-control.iss`: x64, yönetici, `%ProgramFiles%\RemoteControl` (klasör sabit); kopyalamadan önce geçici klasöre çıkarılan `rc-service.exe uninstall` (geliştirme klasöründen kurulmuş servis de kalkar), sonra `{app}\rc-service.exe install`; hata kodları Türkçe mesaja çevrilir; Başlat menüsü + isteğe bağlı masaüstü kısayolu; Defender istisnası görevi (varsayılan işaretsiz, açıklamalı; eklendiyse `{app}\defender-exclusion` işaret dosyası; sonraki kurulumda seçilmezse ya da kaldırmada silinir); açık `rc_desktop.exe` Yeniden Başlatma Yöneticisiyle kapatılır; kaldırıcı servisi kaldırır ve `%ProgramData%\RemoteControl` için sorar (varsayılan Hayır = koru; sessiz kaldırmada korunur). `installer\build.ps1` uçtan uca: `installer\dist\RemoteControl-Setup-0.7.0.exe` (~72 MB, uyarısız). Kurulum bu PC'deki çalışan geliştirme servisini değiştireceği için çalıştırılmadı.

- **2026-12-21 — Task 4 Step 5 tamam (kullanıcı).** Kullanıcı kurulum paketini denedi: "her şey çalışıyor". Denetim: servis `"C:\Program Files\RemoteControl\rc-service.exe" run` ile çalışıyor; `unins000.exe` yerinde.
- **2026-12-21 — Task 5 Step 1 tamam.** `build.gradle.kts`: `key.properties` varsa `release` imzası (`storeFile`'da `~` kullanıcı klasörü); yoksa release görevi "Sürüm APK'sı imzalanamıyor: … key.properties yok" ile durur (denendi); `debug` değişmedi (denendi). `key.properties.example` eklendi (`key.properties` ve `*.jks` zaten `.gitignore`'da). İlk release derlemesi R8'de durdu (Ktor/Netty'nin isteğe bağlı HTTP/3 ve tcnative sınıfları eksik): yansıma/JNI kullanan kütüphanelerde kural yazmak çalışma anı riski taşıdığı için küçültme kapatıldı (`isMinifyEnabled`/`isShrinkResources` false). Geçici bir deneme anahtarıyla `flutter build apk --release` ✅, `apksigner verify --print-certs` imzayı gösterdi (CN=Test); deneme anahtarı ve APK silindi. Evrensel APK ~132 MB (üç ABI'nin WebRTC kütüphaneleri). Step 2–3 kullanıcıyı bekliyor (anahtar üretimi ve telefonda kaldır-kur).
- **2026-12-21 — Task 7 Step 1 tamam, Step 2 kodu tamam.** `3aac92d`: `error_text.dart` yeniden yazıldı — her `RcClientException` alt türü ve her `RcErrorCode` için "ne oldu + ne yapılmalı" metni (10 yeni metin: `errNotPaired`, `errVersion`, `errBadRequest`, `errPermission`, `errNotFound`, `errConflict`, `errUnavailable`, `errNoSession`, `errInternal`, `errPairingFailed`; mevcut 10 metne öneri cümlesi eklendi). Kapsamlı `switch` (mühürlü sınıf) yeni hata türünü derleme hatasına çevirir. Düzeltilen yanlış metinler: panelde iptal edilmiş eşleşme "Eşleştirme reddedildi veya kodun süresi doldu", panelde `unavailable` "başka bir eşleştirmeyle meşgul" diyordu — artık eşleştirme ekranları ayrı `describePairingError` kullanır. Ajanın teknik açıklamaları (`params çözülemedi: …`, `bilinmeyen metot: …`) gösterilmez. Telefondaki ekran paylaşımı ayarı ham `$e` gösteriyordu, düzeltildi. "Servis çalışmıyor" metni ne yapılacağını söyler. Doğrulama: rc_ui 163 (yeni `error_text_test` 5), desktop 9, mobile 22 test; `flutter analyze` temiz. Ekran görüntüsüyle gözden geçirme Task 9'daki uçtan uca denemede.
- **2026-12-21 — Task 8 tamam.** `docs/user-guide.md`: PC kurulumu (SmartScreen, Defender seçeneği, Özel ağ profili), telefon kurulumu ve izin tablosu, ekran paylaşımı ayarları, eşleştirme, evde ve Tailscale ile kullanım (Tailscale bağdaştırıcısını Özel yapma komutu), **portu internete açmama** uyarısı, kopma/yeniden bağlanma, güncelleme, kaldırma (veri klasörü sorusu), sorun giderme tablosu, servis denetimi, log yerleri, APK anahtarı ve yedeği. Kılavuzdaki her adlandırma koddan doğrulandı (servis `RemoteControlAgent`, kural yalnız Private, log dosyaları, ekran metinleri, yeniden eşleştirmede kayıt değişimi). `README.md`'den bağlantı.
- **~~Açık bulgu~~ Düzeltildi (`b94c854`, aşağıda): eşleşmiş cihazın tek adresi var.** `PairedAgentsNotifier._refreshAddresses` mDNS'te bulunan adresi kayda yazar; telefon evde Wi-Fi'ye girince Tailscale adresi yerel IP'yle değişir, dışarıda bağlantı "Cihaza ulaşılamadı" olur ve yeniden eşleştirmek gerekir. Kılavuzda "bilinen sınır" olarak yazıldı. Öneri (Task 9'dan önce, kullanıcı onayıyla; gerekirse ADR): kayıt bilinen adresleri liste olarak tutar (mDNS + elle girilen), bağlanırken son başarılı adres önce, sonra diğerleri denenir; parmak izi sabitlemesi aynı kaldığı için güvenlik değişmez.
- **2026-12-21 — 409 bulgusu düzeltildi (`d53dbc3`).** Kök neden doğrulandı: aynı kumandanın kesilen PUT'u ajanda kapanmadan gelen HEAD/PUT "başka bir yükleme" sanılıyordu. İki ajanda da hedef kilidi sahibini tutar; aynı kumanda en çok 3 sn bekler (sonra ofset doğru), başka kumanda hemen 409. Önce kırmızı testler (Go 2, Kotlin 2), sonra düzeltme; mevcut "aynı hedefe eşzamanlı yükleme" testleri başka kumandayla/kısa beklemeyle korundu. `protocol/README.md` §9 güncellendi. Doğrulama: Go `transfer` 5 tekrar yeşil, `go test ./...` yeşil; `agent-core` 228 test; birlikte çalışma `dosyalar` Go ajanıyla 6/6 (önce ~1/3 kırmızıydı), tam birlikte çalışma 12/12.
- **2026-12-21 — Çoklu adres (`b94c854`).** `PairedAgent.altAddresses` (en çok 4; eski kayıt uyumlu). mDNS yeni adresi birincil yapar, eskisi ek kalır; aynı kimlikle yeniden eşleştirme adresleri birleştirir. Panel bütün adresleri **aynı anda** dener (sırayla denemek dışarıda her açılışta 10 sn zaman aşımı beklerdi); açılan birincil olur; hepsi başarısızsa birincilin hatası (eski IP'deki başka cihazın parmak izi "kimlik değişti" demesin). Panel ve aktarımlar güncel kaydı kullanır (yoksa dışarıda aktarım eski yerel IP'ye giderdi). Protokol, ajan ve güvenlik (parmak izi sabitlemesi) değişmedi; ADR gerekmedi. Kılavuzdaki "bilinen sınır" kaldırıldı. Doğrulama: rc_core yeni 5 test, rc_ui 168 (3 kez yeşil), desktop 9, mobile 22; analiz temiz. Gerçek Tailscale denemesi Task 9'da.
- **2026-12-21 — Task 10 Step 1 (release APK hariç) ve Step 2.** Doğrulama: Go `go vet`/`go test ./...` 27 paket; `agent-core` 228; rc_core 184 + birlikte çalışma 14/14 (Go+JVM); rc_ui 174, desktop 9, mobile 22; `flutter analyze` temiz; `installer\build.ps1` uçtan uca (son kodla yeniden derlendi); `flutter build apk --debug` ✅; `--release` anahtar olmadığı için beklendiği gibi açıklamayla durur. Bağımsız inceleme (`main...phase-7-packaging`) 7 önemli bulgu verdi; hepsi doğrulandı ve düzeltildi (aşağıda).

- **2026-12-22 — Ara merge ve push.** Kullanıcının isteğiyle `phase-7-packaging` (`04402f9`) `test`'e, sonra `main`'e ileri sarılarak birleştirildi; üç dal origin'e push edildi. Faz kapanmadı; kalan adımlar aşağıda.
- **2026-12-22 — Task 5 Step 2–3 (telefon hariç).** Kullanıcı anahtarı (`%USERPROFILE%\.rc-keys\rc-release.jks`, RSA 4096) ve `key.properties`'i kendisi oluşturdu; asistan dosyayı açmadı. `flutter build apk --release` ✅ (~126 MB); `apksigner verify --print-certs`: "Verifies", v2 imzası, tek imzacı, sertifika SHA-256 `3efcb0ddb90b2156f22c9896c0c92bb74f6a45014a21847d8ed78751d855fac5` (debug anahtarı değil). Kalan: telefonda debug uygulamayı kaldırıp imzalı APK'yı kurma ve yeniden eşleştirme.

## Gözden Geçirme

### Bağımsız inceleme (2026-12-21, `main...phase-7-packaging`)

| # | Bulgu | Düzeltme |
|---|---|---|
| 1 | Ekran yayını başlarken bağlantı koparsa süren isteğin kapanma hatası `interrupted`'ı `error` ile eziyor, yeniden bağlanınca yayın başlamıyordu | Başlatma kuşak numarası; kopma/durdurma süren denemeyi geçersiz kılar (testli) |
| 2 | Kotlin `waitFree` hedefi `withTimeoutOrNull` içinde ayırıyordu; zaman aşımı dönüşten hemen önce tetiklenirse hedef kalıcı kilitli kalırdı | Ayırma kilit altında, zaman aşımı yalnız beklemeyi sarar |
| 3 | Silinmek üzere işaretli servis `OpenService`'te başarılı göründüğünden `install` yeniden denemeye ulaşmadan kod 6 dönüyordu | Doğrudan `CreateService`; `SERVICE_EXISTS` → 6, işaretli → yeniden dene / 4 (testli) |
| 4 | Kurulum iptal edilir ya da yarıda kalırsa kaldırılan servis geri kurulmuyordu | Eski servisin `ImagePath`'i okunur; `ssPostInstall`'a ulaşılmadıysa `DeinitializeSetup` geri kurar (elle denenecek) |
| 5 | Kontrol oturumu yeniden bağlandıktan sonra kopan aktarım hiç kendiliğinden sürmüyordu | Bağlantı ayaktaysa 2 sn sonra bir kez sürer (testli) |
| 6 | WebSocket'te canlılık yoklaması yoktu; sessiz kopma dakikalarca fark edilmiyor, yeniden bağlanma başlamıyordu | Kumanda 10 sn aralıkla ping; pong gelmezse kapanır (yarı açık TCP testi; iki ajanın pong verdiği birlikte çalışma testi) |
| 7 | Kopma sonrası yeniden başlatma, ajan eski yayını tutarken `busy` alıp düşüyordu | Yalnız kopma sonrası başlatmada `busy` için 2 sn arayla 20 sn yeniden deneme (testli). Alternatif (ajanın aynı kumandaya yayını devretmesi) iki ajanı ve protokolü değiştireceği için yapılmadı |

### Kapanış (2026-12-22)

Kullanıcı kalan elle denemeler için "tamamdır herşey çalışıyor" dedi ve sonraki faza geçilmesini, yerelde merge yapılmasını istedi (push sonraya kaldı: GitHub'a bağlanılamıyor). Kabul ölçütleri bu beyana göre işaretlendi; denemelerin tek tek kaydı ve logları yoktur. Açık kalanlar:

- **Ölçüm (Task 9 Step 2) yapılmadı:** fps, gecikme ve CPU değerleri kaydedilmedi; Faz 8'deki PC → PC ölçümüne taşındı.
- **Fare kaymasının kök nedeni (Task 1 Step 2–3) bulunmadı:** sorun yeniden görülmedi, düzeltme yapılmadı. Teşhis loglaması yerinde kalır; tekrar ederse yeniden başlatmadan `screen.log` alınır.
- **Android gelişmiş mod (Shizuku/ADB):** ertelendi, karar verilmedi.

### Kapanıştan önce kullanıcıyı bekleyenler (kayıt)

- **Task 1 Step 1–2:** fare kayması yeniden üretimi (ikinci monitör), `screen.log` ile kök neden.
- **Task 5 Step 3 (telefon):** imzalı APK derlendi ve doğrulandı; telefonda debug uygulamayı kaldırıp imzalı APK'yı kurma ve yeniden eşleştirme.
- **Task 9:** kurulum paketi + imzalı APK ile mobil veri ve Tailscale üzerinden uçtan uca deneme (çoklu adres, otomatik yeniden bağlanma, ping ile sessiz kopma, aktarım sürdürme dahil) ve ölçümler.
- **Kurulum iptali (bulgu 4):** kurulumu başlatıp dosya kopyalanırken iptal edince servisin yine çalıştığı denetlenir.
- **Task 10 Step 3:** yukarıdakiler bitince faz kapanış commit'i; merge (`test`, sonra `main`) ve push yalnız kullanıcı onayıyla.

