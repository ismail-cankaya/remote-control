# 2.0 – 2.4 sürüm planı

Kullanıcının 2026-12-23'te seçtiği beş özelliğin planı. Kararlı taban `release/1.15.3`'tür. Her 2.x kendi dalındadır ve kararlı sürümden açılır. `test` ve `main`'e almak için her sürümde ayrıca sorulur.

Bu dosya ilerlemenin tek kaynağıdır: yarıda kalan iş buradan sürdürülür.

## Paralel çalışma
Beş sürüm aynı anda, ayrı dallarda ve ayrı çalışma klasörlerinde geliştirilir (kullanıcının 2026-12-23 kararı).

- **Birleştirme sırası:** 2.0 → 2.1 → 2.2 → 2.3 → 2.4. Bir dal, önceki sürüm bitince onu alır ve bütün testleri yeniden çalıştırır.
- **Sürüm numarası ve kurulum paketi** ancak bu birleştirmeden sonra yapılır.
- Protokolde, `rc_core`'da ve arayüz metinlerinde her sürüm yalnız kendi eklerini yapar; ortak kodu yeniden düzenlemez.

## Senden beklenenler

### Kararlar
Yanıt gelmezse öneri uygulanır; hepsi sonradan değiştirilebilir.

| # | Sürüm | Soru | Öneri ve nedeni |
|---|---|---|---|
| 1 | 2.1 | Kısayollar telefon kilitliyken çalışsın mı? | Hayır, önce kilidi açtırır. Telefonu eline alan başkası bilgisayarını yönetemesin. |
| 2 | 2.3 | Arayan nereden okunsun? | Telefonun arama **bildiriminden**. Rehber, arama kaydı ve telefon izni istemez, WhatsApp gibi uygulamaların aramalarını da görür. Karşılığı: gösterilen ad, telefonun gösterdiği kadardır. |
| 3 | 2.4 | Sanal kamera nasıl kurulsun? | Windows 11'in kendi sanal kamera desteğiyle; sürücü yüklenmez. Windows 10'da görüntü yalnız uygulamanın içinde görünür. |
| 4 | — | `release/1.0.0` dalındaki "Claude" yazarları da düzeltilsin mi? | Evet, aynı yöntemle. Daha önce o dala dokunulmaması istendiği için ayrıca soruluyor. |

### Elle yapılacaklar
| Sürüm | İş |
|---|---|
| Hepsi | Bilgisayara kurulumu yapmak, telefona kurulum için onay vermek, `test` ve `main` onayı |
| 2.1 | Kısayolu ana ekrana ve hızlı ayarlara eklemek (Android bunu kullanıcıya bırakır) |
| 2.3 | Telefonda bildirim erişimi (1.10'da verildiyse yeniden gerekmez), **Gelen aramaları paylaş** anahtarı, denemek için bir gerçek arama |
| 2.4 | Telefonda kamera izni, bilgisayarda kurulum (sanal kameranın kaydı yönetici ister), bir görüntülü görüşme uygulamasında deneme |

## Bugünkü durum (koddan)

| Özellik | Var olan | Eksik olan |
|---|---|---|
| Arama, klasör indirme | `fs.list`, tek dosya indirme, kaldığı yerden sürme (`transfers.dart`) | Arama yok; klasörün menüsünde **İndir** yok |
| Ana ekran kısayolları | `power.lock`, `audio.mute`; uygulama kapalıyken ajana bağlanabilen Kotlin kodu (`AlertWatcher`, `ShareService`) | Widget ve hızlı ayar düğmesi yok |
| Medya kartı | Medya düğmeleri (`audio.mediaKey`) | Ad, kapak, süre okunmuyor |
| Gelen arama | Bildirim dinleyicisi; sürekli bildirimler süzülüyor, arama bu yüzden görünmüyor | Arama ayrımı, susturma yok |
| Kamera | Telefonda WebRTC yayını ve kodlayıcı (`WebRtcStream`), PC'de alıcı; kamera izni yalnız QR için | Kamera yayını ve sanal kamera yok |

## Her sürümde yapılacaklar
ADR → kod ve test → inceleme → sürüm adı ve kodu → Windows kurulumu + imzalı APK (`installer/dist/`, git'e girmez) → belge → commit ve push → kısa rapor (ne yapıldı, ne denendi, ne denenmedi, ne bekleniyor).

Yeni izin ve paylaşım özellikleri kapalı gelir. Serbest komut çalıştırma yoktur. Her yeni özellik bir **yetenek** adıyla duyurulur: karşı cihaz eskiyse düğme görünmez, hata çıkmaz.

## Sürümler

| Sürüm | Konu | Dal | Durum |
|---|---|---|---|
| 2.0.0 | Dosya arama ve klasör indirme | `feature/2.0-file-search-and-folder-download` | ✅ İsmail cihazda denedi, sorunsuz dedi (2026-12-24) |
| 2.1.0 | Ana ekran kısayolları | `feature/2.1-home-screen-controls` | ✅ İsmail cihazda denedi, sorunsuz dedi (2026-12-24) |
| 2.2.0 | Çalan medya kartı | `feature/2.2-now-playing-card` | ✅ İsmail cihazda denedi, sorunsuz dedi (2026-12-24) |
| 2.3.0 | Gelen arama | `feature/2.3-incoming-calls` | ✅ İsmail cihazda denedi, sorunsuz dedi (2026-12-24) |
| 2.4.0 | Telefon kamerası bilgisayardaki uygulamada | `feature/2.4-phone-as-webcam` | ✅ 2.4.1 paketinde; İsmail cihazda denedi, sorunsuz dedi (2026-12-24) |
| 2.4.1 | Bütün uygulamalarda sanal kamera | aynı | ✅ İsmail cihazda denedi, sorunsuz dedi (2026-12-24) |

Sıra birleştirme sırasıdır. 2.0 yalnız var olan dosya katmanını genişletir ve yeni izin istemez; kamera en büyük iş olduğu için sonda durur.

---

## 2.0 — Dosya arama ve klasör indirme
Planı, kararı (ADR-0057) ve ilerlemesi kendi dalında, `feature/2.0-file-search-and-folder-download`'dadır.

---

## 2.1 — Ana ekran kısayolları
[ADR-0058](../adr/0058-home-screen-shortcuts.md)

**Ne kazandırır:** uygulamayı açmadan bilgisayar kilitlenir, sesi kapatılır; fare ekranı tek dokunuşla açılır.

- **Kapsam:** ana ekran widget'ı (kilitle, sesi aç/kapat, fare) ve üç hızlı ayar düğmesi; hangi bilgisayar olduğu seçilir.
- **Kapsam dışı:** kapatma ve yeniden başlatma (yanlış dokunuş pahalı), kısayol panelindeki özel düğmeler, iOS.
- **Protokol ve ajan:** değişmez; `power.lock`, `audio.get`, `audio.mute` kullanılır.
- **Telefon:** `AppWidgetProvider`, `TileService`; uygulama kapalıyken tek istek gönderip kapanan Kotlin istemcisi. Kimlik ve parmak izi uyarı servisindeki gibi Keystore ile saklanır.
- **PC uygulaması:** değişmez.
- **İzin ve güvenlik:** yeni izin yok. Telefon kilitliyken önce kilit açtırılır. Kısayol yalnız kullanıcı bir bilgisayar seçince kimlik saklar; eşleşme silinince o da silinir.
- **Eski sürümler:** 1.x ajanla çalışır. **Bluetooth:** ağ yoksa uyarılardaki köprüyle denenir.
- **Riskler:** Samsung'un arka plan kısıtı; istek süresi sınırlı olduğundan ulaşılamayan bilgisayar en çok 8 saniyede bildirilir.

**Başlangıç noktaları**
- Kapalıyken bağlanma, parmak izi denetimi, Keystore ile saklama, eşleşme silinince temizleme: `agent-core/.../alerts/PcAlerts.kt`, `mobile/alerts/PcAlertsChannel.kt` (`sync`), `mobile/alerts/PcAlertService.kt`. Bunlar HTTPS uyarı ucunu kullanır; kısayol `/ws` üzerinden `hello` ve tek istek gönderir.
- Bluetooth köprüsü: `openBluetoothBridge` (`BluetoothTunnelChannel.kt`).
- Dart tarafında aynı düzenin örneği: `rc_ui/lib/src/state/pc_alerts.dart`, `screens/settings/pc_alert_settings.dart`.
- İletiler: `protocol/README.md` §4 (`hello`), §5.4 (`power.lock`), §5.7 (`audio.*`).

**2.0 ile ortak dosyalar** (iki dal aynı anda sürer)

| Dosya | Çakışmayı önleme |
|---|---|
| `rc_tr.arb` ve üretilen `rc_localizations*.dart` | Anahtarlar `homeControls…` ile başlar, dosyanın sonuna eklenir; birleştirirken üretilenler yeniden üretilir |
| `mobile-app/lib/app.dart` | Yalnız yeni sağlayıcı satırı eklenir |
| `AndroidManifest.xml`, `MainActivity.kt` | 2.0'ın bunlara dokunması beklenmez |
| İki `pubspec.yaml`, `version.go` | Sürüm yalnız birleştirmeden sonra 2.1.0 yapılır, 2.0'dan büyük derleme koduyla |
| `docs/README.md`, bu dosya, `docs/user-guide.md`, `code-overview.md` | Yalnız kendi bölümü değişir |

`protocol/`, `windows-agent/`, `rc_core`, Dosyalar ekranı ve aktarım kuyruğu 2.0'ındır; 2.1 bunlara dokunmaz. Birleştirme sırası: önce 2.0 biter, sonra 2.1 dalı onu alır, testler yeniden çalışır ve paket oradan çıkar.

**Görevler**
- [x] Tek istekli Kotlin istemcisi ve testleri
- [x] Kimliğin saklanması, eşleşme silinince temizlenmesi
- [x] Hızlı ayar düğmeleri
- [x] Widget ve bilgisayar seçimi
- [x] Fare ekranını doğrudan açma
- [x] Paket: 2.0 alındı, testler geçti, Windows kurulumu ve imzalı APK hazır

**Uygulama notu:** Bütün kısayollar tek seçili bilgisayarı yönetir; telefonda **Ayarlar → Cihazlar → bilgisayar → Ana ekran kısayolları** anahtarıyla seçilir. Seçim yokken kısayola dokunmak bu ayarı açar. Sonuç araçta saatiyle, hızlı ayar düğmesinde 30 saniye görünür. Kullanıcı istediği için sürüm bu dalda 2.1.0+50 yapıldı; birleştirirken bu değer kalır (46–49, 2.0.x içindir).

**Denenecekler:** testlerde yanlış parmak izi, zaman aşımı, silinmiş eşleşme. Cihazda: uygulama kapalıyken üç düğme, telefon kilitliyken, bilgisayar kapalıyken.

**Bitti sayılır:** uygulama hiç açılmadan kilitleme ve ses çalışır, ulaşılamayınca anlaşılır bir ileti çıkar.

---

## 2.2 — Çalan medya kartı
[ADR-0059](../adr/0059-now-playing-card.md)

**Ne kazandırır:** bilgisayarda ne çaldığı telefonda adı ve kapağıyla görünür, şarkı ileri sarılır.

- **Kapsam:** ad, sanatçı, kapak, süre ve konum; oynat/duraklat, önceki, sonraki, sarma; birden çok oynatıcıda Windows'un etkin saydığı.
- **Kapsam dışı:** çalma listesi, arama, telefondaki müziği PC'de gösterme, bildirimdeki medya oynatıcısı.
- **Protokol:** `media.get`, `media.control`, `media.art`; yetenek `media.nowPlaying`.
- **Ajan (Windows):** oturum yardımcısı Windows'un medya oturumlarını (`GlobalSystemMediaTransportControlsSessionManager`) okur. Android ajanı değişmez.
- **Kumandalar:** Genel bakış ve Ses bölümünde kart; bilgi yoksa bugünkü düğmeler.
- **İzin ve güvenlik:** yeni izin yok; yalnız kart ekrandayken okunur, ad ve kapak günlüğe yazılmaz ve saklanmaz.
- **Eski sürümler:** yetenek yoksa bugünkü düğmeler kalır. **Bluetooth:** çalışır, kapak gönderilmez.
- **Riskler:** Go'dan WinRT çağrısı; bazı oynatıcılar süre ya da kapak bildirmez, o alan gizlenir.

**Görevler**
- [x] Windows medya oturumlarını okuma ve yönetme
- [x] Protokol, ajan ve testler
- [x] `rc_core` ve kart
- [x] Belgeler
- [x] 2.1 (2.0 ile birlikte) alındı, bütün testler geçti, sürüm 2.2.0+55, Windows kurulumu ve imzalı APK hazır

**Denenecekler:** testlerde boş oturum, bilgisi eksik oynatıcı, büyük kapak. Cihazda: tarayıcı ve bir müzik uygulaması, sarma, oynatıcı değişimi.

**Bitti sayılır:** şarkı değişince kart 2 saniye içinde yenilenir, sarma bilgisayarda doğru yere gider.

---

## 2.3 — Gelen arama
[ADR-0060](../adr/0060-incoming-calls.md)

**Ne kazandırır:** telefon başka odadayken arayan bilgisayarda görünür, zil oradan susturulur.

- **Kapsam:** arayan adı ve uygulaması, PC'de bildirim, **Sustur**; arama bitince bildirimin kalkması.
- **Kapsam dışı:** bilgisayardan yanıtlama, reddetme ve konuşma, arama geçmişi.
- **Protokol:** olaylar `call.incoming`, `call.ended`; metotlar `call.subscribe`, `call.silence`; yetenek `call.incoming`.
- **Telefon:** bildirim dinleyicisi arama türündeki bildirimleri ayırır. Susturma, bildirim dinleyicisinin sisteme verdiği "arama sesini kapat" isteği ve geçici titreşim kipiyle yapılır; arama bitince eski durum geri gelir.
- **PC uygulaması:** pencerenin üstünde şerit ve **Sustur**; pencere önde değilse Windows uyarısı (düğmesiz). Windows ajanı değişmez.
- **İzin ve güvenlik:** ayrı ve kapalı gelen **Gelen aramaları paylaş** anahtarı; bildirim paylaşımından bağımsızdır. Arayan adı günlüğe yazılmaz, saklanmaz.
- **Eski sürümler:** yetenek yoksa hiçbir şey değişmez. **Bluetooth:** çalışır.
- **Riskler:** telefon uygulamaları arama bildirimini farklı kurar; susturma isteğini Samsung yok sayabilir. İkisi de ancak gerçek aramayla görülür.

**Görevler**
- [x] Arama bildirimini ayırma ve testleri
- [x] Susturma ve eski duruma dönme
- [x] Protokol, `rc_core`, PC bildirimi
- [x] Ayar anahtarı ve belgeler
- [x] 2.2 (2.0 ve 2.1 ile birlikte) alındı, bütün testler geçti, sürüm 2.3.0+60, Windows kurulumu ve imzalı APK hazır

**Denenecekler:** testlerde süren görüşme (gelen sayılmaz), art arda iki arama, bağlantı kopması. Cihazda: gerçek arama ve bir uygulama araması.

**Bitti sayılır:** arama 2 saniye içinde PC'de görünür, susturulur, bitince kalkar ve telefonun zil ayarı eskisi gibidir.

---

## 2.4 — Telefonu kamera yapma
[ADR-0061](../adr/0061-phone-as-webcam.md)

**Ne kazandırır:** kamerası olmayan ya da kötü olan bilgisayarda görüntülü görüşme telefonun kamerasıyla yapılır.

- **2.4.0:** kamera görüntüsü PC uygulamasında; ön/arka kamera, 720p/1080p, döndürme.
- **2.4.1:** görüntü bütün uygulamalarda "Remote Control Kamera" olarak seçilir.
- **Kapsam dışı:** telefonun mikrofonu, arka plan bulanıklaştırma, uzaktan ve kimse yokken kamera açma, Windows 10'da sanal kamera.
- **Protokol:** `camera.start`, `camera.answer`, `camera.configure`, `camera.stop`; yetenek `camera.stream`. Yayın ekran yayınıyla aynı WebRTC yolunu kullanır.
- **Telefon:** kamera ön plan servisi; `FOREGROUND_SERVICE_CAMERA` izni.
- **PC uygulaması:** kamera penceresi; 2.4.1'de sanal kameraya görüntü aktarımı.
- **Kurulum:** 2.4.1 sanal kameranın COM kaydını yapar ve kaldırırken siler. Sürücü değildir.
- **İzin ve güvenlik:** kapalı gelir. Kamera yalnız telefonda **Kamerayı başlat** denince açılır, bilgisayar tek başına açamaz; sürekli bildirim ve Android'in kamera göstergesi görünür, bağlantı kopunca kapanır.
- **Eski sürümler:** yetenek yoksa düğme yoktur. **Bluetooth:** kapalı, hız yetmez.
- **Riskler:** en büyük iş budur. Sanal kamera Windows'un düşük yetkili hizmetinde çalışır, görüntü aktarımı buna uygun olmalıdır; telefon ısınır ve pili hızlı biter.

**Görevler**
- [x] 2.4.0: kamera yayını (telefon), protokol ve testler
- [x] 2.4.0: PC'de kamera ekranı ve ayarlar
- [x] 2.4.1: sanal kamera ve görüntü aktarımı (yerel testle)
- [x] 2.4.1: kurulum betiğinde kayıt ve kaldırma, belgeler
- [x] 2.3 (2.0, 2.1 ve 2.2 ile birlikte) alındı, bütün testler geçti, sürüm 2.4.1+61, Windows kurulumu ve imzalı APK hazır
- [x] Gerçek cihaz denemesi: İsmail cihazda denedi, sorunsuz dedi (2026-12-24)

**Dal:** `feature/2.4-phone-as-webcam`; 2.3.0'ı içerir.

**Denenecekler:** testlerde izin yok, bağlantı kopması, kamera başka uygulamada. Cihazda: 10 dakika kesintisiz görüntü, gecikme, bir görüntülü görüşme uygulaması.

**Bitti sayılır:** görüntü 720p'de en az 24 kareyle akar, sanal kamera Windows Kamera uygulamasında görünür, uygulama kaldırılınca iz kalmaz.

---

## Cihazda denenecekler
Sürümler bittikçe buraya eklenir. 2.0 – 2.4 için: İsmail cihazda denedi, sorunsuz dedi (2026-12-24). Aşağıdaki adımların hangilerinin denendiği ayrıca yazılmadı, bu yüzden işaretlenmedi.

**2.1.0**
- [ ] Araç ana ekrana eklenir; üç düğme uygulama kapalıyken çalışır, yazılar sığar (aydınlık ve karanlık).
- [ ] Üç hızlı ayar düğmesi; telefon kilitliyken önce kilidi açtırır.
- [ ] Fare düğmesi uygulama kapalıyken ve başka sayfa açıkken fare ekranını açar.
- [ ] Bilgisayar kapalıyken en çok 8 saniyede "ulaşılamadı" yazar.
- [ ] Wi-Fi yokken Bluetooth'tan kilitler.
- [ ] Pil tasarrufu açıkken çalışır.
- [ ] Eşleştirme silinince araç "Bilgisayar seçin" yazar.
- [ ] Art arda "Kilitle" ve "Ses" düğmelerine dokunulunca ikisi de yapılır, uygulama çökmez.
- [ ] Android 16'da araç kilit ekranı seçeneklerinde görünmez.

**2.2.0**
Bilgisayarda, denemenin kendi sessiz oynatıcısıyla 2026-12-23'te denendi: ad, sanatçı, süre, kapak, duraklatma, sarma ve oynatma.
- [ ] Tarayıcıda video ya da müzik açıkken kart telefonda ad ve kapakla görünüyor; parça değişince 2 saniye içinde yenileniyor.
- [ ] Çubuğu sürükleyince bilgisayarda doğru yere gidiyor, geri sıçramıyor.
- [ ] İki oynatıcı açıkken kart Windows'un etkin saydığını gösteriyor.
- [ ] Bluetooth'ta kart kapaksız çalışıyor.
- [ ] Hiçbir şey çalmazken eski medya düğmeleri duruyor.

**2.3.0**
- [ ] Gerçek arama 2 saniye içinde PC'de görünür; telefonda yanıtlanınca, reddedilince ve arayan kapatınca kalkar.
- [ ] **Sustur** zili kapatır; arama bitince telefonun zil ayarı eskisi gibidir (normal, titreşim, sessiz ve Rahatsız Etmeyin ile).
- [ ] WhatsApp araması görünür ve susturulur.
- [ ] Süren görüşme ve giden arama PC'de çıkmaz; görüşme sırasında gelen ikinci arama çıkar.
- [ ] Pencere gizliyken Windows uyarısı çıkar, arama bitince kalkar; ad Bildirim Merkezi'nde kalıyor mu bakılır.
- [ ] Bluetooth bağlantısında çalışır.
- [ ] **Gelen aramaları paylaş** kapalıyken hiçbir arama gitmez.

**2.4.0 ve 2.4.1**
- [ ] Telefonda **Kamerayı başlat**: bildirim ve Android'in kamera göstergesi görünür, bilgisayarda görüntü gelir.
- [ ] Ön/arka kamera, 720p/1080p ve döndürme; telefonu yan çevirince görüntü düzgün kalır.
- [ ] 10 dakika kesintisiz görüntü, en az 24 kare; gecikme, ısınma ve pil.
- [ ] Bağlantı kopunca ve bildirimden durdurunca kamera kapanır.
- [ ] Kurulumdan sonra **Bütün uygulamalarda kullan**: Windows Kamera'da ve bir görüşme uygulamasında "Remote Control Kamera" görünür.
- [ ] Anahtar kapanınca ve uygulama kapanınca kamera listeden kalkar.
- [ ] Program kaldırılınca kayıt ve `rc_camera.dll` kalmaz.
