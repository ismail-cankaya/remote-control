# Faz 7 — Paketleme ve Sağlamlaştırma

| | |
|---|---|
| **Branch** | `phase-7-packaging` |
| **Durum** | 🚧 Devam ediyor — ADR'ler kabul edildi, plan yazıldı |
| **Projeler** | `installer` (yeni), `windows-agent`, `desktop-app`, `mobile-app`, `packages/rc_ui`, `packages/rc_core`, `docs` |

## Amaç
Günlük kullanıma hazır, kurulabilir ve dayanıklı hale getirmek.

## Kabul Ölçütleri (faz sonu demo)
- [ ] Windows kurulum paketi: servis kaydı, yardımcı, masaüstü uygulaması, Defender istisnası önerisi, kaldırma.
- [ ] İmzalı (kendi anahtarınla) APK.
- [ ] Tailscale üzerinden uçtan uca test: panel, dosya, iki yönlü ekran.
- [ ] Bağlantı kopunca otomatik yeniden bağlanma; anlaşılır Türkçe hata mesajları.
- [ ] Kullanım kılavuzu (`docs/`): kurulum, eşleştirme, VPN uyarısı ("portu internete açma").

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
- [ ] **Step 1:** Ajan sürümü (`internal/version`) ile `desktop-app`/`mobile-app` `pubspec.yaml` sürümleri `0.7.0`'a; uyuşmazlığı yakalayan küçük test/betik denetimi.
- [ ] **Step 2:** `installer/build.ps1`: `windows-agent\scripts\build.ps1` → `flutter build windows --release` → çıktıları `installer/stage/`'e toplar (sürüm uyuşmazlığında durur). `installer/stage/` ve `installer/dist/` `.gitignore`'a.

### Task 4: Windows kurulum paketi (ADR-0032)
- [ ] **Step 1:** Inno Setup 6 kurulumu (winget GitHub'dan indiriyor; bu ağda GitHub erişimi kesik — kullanıcıyla kaynak seçilir).
- [ ] **Step 2:** `installer/remote-control.iss`: x64, yönetici; `%ProgramFiles%\RemoteControl` (+ `app\`); kurulu servisi durdur + `rc-service uninstall`, kopyala, `rc-service install`; Başlat menüsü + isteğe bağlı masaüstü kısayolu; açıklamalı Defender istisnası seçeneği (varsayılan işaretsiz).
- [ ] **Step 3:** Kaldırıcı: servis durdur + `rc-service uninstall`, eklendiyse Defender istisnasını sil, `%ProgramData%\RemoteControl` için soru (varsayılan koru).
- [ ] **Step 4:** Gerekirse `rc-service`'e kurulum dostu ayrıntılar (çıkış kodları, `uninstall`'da servis durdurma bekleme, "silinmek üzere işaretli" durumunda yeniden deneme) — testle.
- [ ] **Step 5:** Elle doğrulama (kullanıcıyla): temiz kurulum, eşleşmenin korunduğu güncelleme (eski geliştirme kurulumunun üstüne), kaldırma (veri korunarak / silinerek), Defender istisnası.

### Task 5: İmzalı APK (ADR-0033)
- [ ] **Step 1:** `build.gradle.kts`: `key.properties` varsa `release` imza ayarı; yoksa `release` görevleri anlaşılır hatayla durur. `key.properties.example`, `.gitignore`'a `key.properties`.
- [ ] **Step 2:** Kullanıcı anahtarı kendi üretir (komut kılavuzda; şifreleri kullanıcı girer) ve yedekler.
- [ ] **Step 3:** `flutter build apk --release` → `apksigner verify --print-certs` ile imza doğrulanır; kullanıcı telefonda bir kez kaldır-kur ve yeniden eşleştirme yapar.

### Task 6: Otomatik yeniden bağlanma (ADR-0034)
- [ ] **Step 1:** `rc_ui`: oturum durum makinesi — `bağlı` / `yeniden bağlanıyor(n)` / `kalıcı hata`; artan aralık (sahte saatle test), geçici ve kalıcı hata ayrımı, ön plana dönüşte ve "Şimdi dene"de hemen deneme, panelden çıkınca durma.
- [ ] **Step 2:** Panel: son bilinen içerik + "Yeniden bağlanıyor…" şeridi; yeniden bağlanınca sağlayıcılar tazelenir.
- [ ] **Step 3:** Ekran görünümü: kopmada yayın açıksa yeniden bağlanınca bir kez aynı monitör/kaliteyle yeniden başlatma; olmazsa "Yayın kesildi — Yeniden başlat".
- [ ] **Step 4:** Aktarımlar: yarım kalanlar bir kez otomatik sürdürülür; olmazsa "Sürdür".
- [ ] **Step 5:** `rc_core` birlikte çalışma testi: ajan bağlantıyı kapatır → kumanda yeniden bağlanır.

### Task 7: Anlaşılır Türkçe hata mesajları
- [ ] **Step 1:** Her `RcClientException` türü (ve sık `RcRemoteException` kodları) için tek eşleme işlevi ve l10n metinleri: ne oldu + ne yapılmalı. Ham `toString()` arayüzde görünmez (test: bütün türler eşlenmiş).
- [ ] **Step 2:** Panel, dosyalar, ekran, eşleştirme ekranlarında bu eşlemenin kullanılması; ekran görüntüsüyle gözden geçirme.

### Task 8: Kullanım kılavuzu
- [ ] **Step 1:** `docs/user-guide.md` (Türkçe): PC kurulumu (SmartScreen, Defender seçeneği), telefona APK kurulumu ve izinler (erişilebilirlik, bildirim, pil), eşleştirme, LAN ve VPN (Tailscale) ile kullanım, **"portu internete açma"** uyarısı, güncelleme, kaldırma, sorun giderme (loglar nerede), APK anahtarının yedeği.
- [ ] **Step 2:** `README.md`'den kılavuza bağlantı.

### Task 9: Uçtan uca test ve ölçüm (kullanıcıyla)
- [ ] **Step 1:** Kurulum paketi + imzalı APK ile, telefon mobil veride ve Tailscale üzerinden: panel, dosya (sürdürme dahil), PC ekranı, telefon ekranı, kopma → otomatik yeniden bağlanma.
- [ ] **Step 2:** Ölçüm: PC→telefon ve telefon→PC yayında fps, gecikme, `rc_desktop.exe` ve ajan CPU %; sonuçlar "İlerleme Notları"na.

### Task 10: Faz kapanışı
- [ ] **Step 1:** Tam doğrulama: Go `go test ./...`, `agent-core` testleri, Dart testleri ve analiz, birlikte çalışma, `installer/build.ps1`, `flutter build apk --release`.
- [ ] **Step 2:** Son inceleme (bağımsız inceleyici), bulgular testle düzeltilir.
- [ ] **Step 3:** Commit `docs(phase-7): faz kapanışı, gözden geçirmeye hazır`; merge (`test`, sonra `main`) ve push yalnız kullanıcı onayıyla.

## İlerleme Notları

- **2026-12-21 — Faz başladı.** Faz 6 `test` ve `main`'e merge edildi (yerelde; push bu ağda GitHub'a TLS bağlantısı kesildiği için yapılamadı). `phase-7-packaging` `main`'den açıldı. ADR-0032–0034 kullanıcı onayıyla kabul edildi. Inno Setup'ın winget kurulumu aynı nedenle başarısız oldu (indirme GitHub'dan).

- **2026-12-21 — Task 2 tamam.** Commit'ler: `66c0634` (kapanışta önce `ReleaseAll`), `58e5517` (ICE `disconnected` → `releaseAll`), `710f5c1` (rc_ui: kip değişimi/Durdur/arka plan sürüklemeyi bırakır), `d9082da` (aynı boyutlu ekran olayı yok sayılır), `95ca341` (`end` ile giriş döngüsü yarışı — gerçek iş parçacıklı testle yeniden üretildi), `ea9d661` (kurulumda projeksiyon kaybı, otomatik onay yalnız erişilebilirlik bağlıyken, onay günlüğünde kumanda/zaman, DataChannel kapatma). Doğrulama: Go `screen`, `screenhelper`; `agent-core` 226 test; rc_ui 145, desktop 9, mobile 22 test; `flutter analyze` temiz; birlikte çalışma 10/10; `flutter build apk --debug` ✅. Uygulama modülündeki (`app`) değişikliklerin birim testi yok (Robolectric yok); derleme ve elle demoda doğrulanacak.

## Gözden Geçirme
