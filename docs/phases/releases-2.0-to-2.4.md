# 2.0 – 2.4 sürüm planı

Kullanıcının 2026-12-23'te seçtiği beş özelliğin planı. Kararlı taban `release/1.15.3`'tür. Sürümler sırayla yapılır: her 2.x kendi dalında ve bir öncekinin üstünde. Kullanıcı planların sırayla uygulanmasını onayladı; `test` ve `main`'e almak için her sürümde ayrıca sorulur.

Bu dosya ilerlemenin tek kaynağıdır: yarıda kalan iş buradan sürdürülür.

## Senden beklenenler

### Kararlar
Yanıt gelmezse öneri uygulanır; hepsi sonradan değiştirilebilir.

| # | Sürüm | Soru | Öneri ve nedeni |
|---|---|---|---|
| 1 | 2.0 | Arama nerede yapılsın? | Açık klasörde ve altında; **Tümü** ekranındayken bütün sürücülerde. Bütün diski her seferinde taramak dakikalar sürebilir, içinde bulunulan klasör çoğu zaman yeter. |
| 2 | 2.0 | Klasör tek ZIP mi, klasör olarak mı insin? | Klasör olarak. Yarıda kalırsa biten dosyalar yeniden inmez, telefonda ayrıca açmak gerekmez ve eski sürümlü bilgisayarla da çalışır. |
| 3 | 2.1 | Kısayollar telefon kilitliyken çalışsın mı? | Hayır, önce kilidi açtırır. Telefonu eline alan başkası bilgisayarını yönetemesin. |
| 4 | 2.3 | Arayan nereden okunsun? | Telefonun arama **bildiriminden**. Rehber, arama kaydı ve telefon izni istemez, WhatsApp gibi uygulamaların aramalarını da görür. Karşılığı: gösterilen ad, telefonun gösterdiği kadardır. |
| 5 | 2.4 | Sanal kamera nasıl kurulsun? | Windows 11'in kendi sanal kamera desteğiyle; sürücü yüklenmez. Windows 10'da görüntü yalnız uygulamanın içinde görünür. |
| 6 | — | `release/1.0.0` dalındaki "Claude" yazarları da düzeltilsin mi? | Evet, aynı yöntemle. Daha önce o dala dokunulmaması istendiği için ayrıca soruluyor. |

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
| 2.0.0 | Dosya arama ve klasör indirme | `feature/file-search-and-folder-download` | ⏳ |
| 2.1.0 | Ana ekran kısayolları | `feature/home-screen-shortcuts` | ⏳ |
| 2.2.0 | Çalan medya kartı | `feature/now-playing-card` | ⏳ |
| 2.3.0 | Gelen arama | `feature/incoming-calls` | ⏳ |
| 2.4.0 | Telefon kamerası bilgisayardaki uygulamada | `feature/phone-as-webcam` | ⏳ |
| 2.4.1 | Bütün uygulamalarda sanal kamera | aynı | ⏳ |

Sıra değiştirilmedi. 2.0 yalnız var olan dosya katmanını genişletir ve yeni izin istemez; kamera en büyük iş olduğu için sonda durur.

---

## 2.0 — Dosya arama ve klasör indirme
[ADR-0057](../adr/0057-file-search-and-folder-download.md)

**Ne kazandırır:** dosyanın yerini bilmeden adıyla bulunur; klasör dosya dosya değil tek dokunuşla iner.

- **Kapsam:** adda arama (büyük/küçük harf ve Türkçe harf duyarsız, birden çok sözcük), sonuçtan açma, indirme, bulunduğu klasöre gitme; klasörü alt klasörleriyle indirme, duraklatma, sürdürme, alınamayan dosyaları bildirme.
- **Kapsam dışı:** dosya içeriğinde arama, arka planda dizin tutma, klasör yükleme, ZIP.
- **Protokol:** `fs.search`, `fs.searchNext`, `fs.searchCancel`; yetenek `fs.search`. Klasör indirme yeni metot istemez.
- **Ajan (Windows, Android):** klasörleri sırayla gezen, bağlara ve yasak yollara girmeyen arama; bağlantı başına bir arama.
- **Kumandalar:** Dosyalar'da arama kutusu ve sonuç listesi; klasör menüsünde **İndir**; Aktarımlar'da klasör tek satır, içinde kaçıncı dosyada olduğu.
- **İzin ve güvenlik:** yeni izin yok. Aramalar da `fs.list` ile aynı yol denetiminden geçer; aranan sözcük günlüğe yazılmaz. İnen adlar kumandanın sisteminde geçersizse düzeltilir ve hedef klasörün dışına çıkamaz.
- **Eski sürümler:** eski ajanda arama düğmesi görünmez; klasör indirme çalışır.
- **Bluetooth:** dosyalar Bluetooth'ta zaten kapalıdır, bu da kapalıdır.
- **Riskler:** çok büyük diskte uzun arama (sonuçlar geldikçe gösterilir, durdurulabilir, 1000 sonuçta biter); binlerce küçük dosya yavaş iner; Android boş klasör oluşturmaz.

**Görevler**
- [ ] ADR ve protokol
- [ ] Windows ajanı: arama ve testleri
- [ ] Android ajanı: arama ve testleri
- [ ] `rc_core`: istemci ve modeller
- [ ] Klasör indirme kuyruğu; Windows ve Android hedefleri
- [ ] Arayüz: arama, klasör indirme, Aktarımlar satırı
- [ ] Paket ve belgeler

**Denenecekler:** otomatik testlerde bağ döngüsü, yasak klasör, Türkçe harf, iptal, kopup sürme, geçersiz ad. Cihazda: telefondan PC'de arama, klasör indirme ve yarıda kesip sürdürme; PC'den telefonda aynısı.

**Bitti sayılır:** iki yönde arama ve klasör indirme çalışır, kesilen klasör biten dosyaları yeniden indirmez, bütün testler geçer.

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

**Görevler**
- [ ] Tek istekli Kotlin istemcisi ve testleri
- [ ] Kimliğin saklanması, eşleşme silinince temizlenmesi
- [ ] Hızlı ayar düğmeleri
- [ ] Widget ve bilgisayar seçimi
- [ ] Fare ekranını doğrudan açma
- [ ] Paket ve belgeler

**Denenecekler:** testlerde yanlış parmak izi, zaman aşımı, silinmiş eşleşme. Cihazda: uygulama kapalıyken üç düğme, telefon kilitliyken, bilgisayar kapalıyken.

**Bitti sayılır:** uygulama hiç açılmadan kilitleme ve ses çalışır, ulaşılamayınca anlaşılır bir ileti çıkar.

---

## 2.2 — Çalan medya kartı
[ADR-0059](../adr/0059-now-playing-card.md)

**Ne kazandırır:** bilgisayarda ne çaldığı telefonda adı ve kapağıyla görünür, şarkı ileri sarılır.

- **Kapsam:** ad, sanatçı, kapak, süre ve konum; oynat/duraklat, önceki, sonraki, sarma; birden çok oynatıcıda Windows'un etkin saydığı.
- **Kapsam dışı:** çalma listesi, arama, telefondaki müziği PC'de gösterme, bildirimdeki medya oynatıcısı.
- **Protokol:** `media.get`, `media.control`, `media.art`, olay `media.changed`; yetenek `media.nowPlaying`.
- **Ajan (Windows):** oturum yardımcısı Windows'un medya oturumlarını (`GlobalSystemMediaTransportControlsSessionManager`) okur. Android ajanı değişmez.
- **Kumandalar:** Genel bakış ve Ses bölümünde kart; bilgi yoksa bugünkü düğmeler.
- **İzin ve güvenlik:** yeni izin yok; yalnız kart ekrandayken okunur, ad ve kapak günlüğe yazılmaz ve saklanmaz.
- **Eski sürümler:** yetenek yoksa bugünkü düğmeler kalır. **Bluetooth:** çalışır, kapak gönderilmez.
- **Riskler:** Go'dan WinRT çağrısı; bazı oynatıcılar süre ya da kapak bildirmez, o alan gizlenir.

**Görevler**
- [ ] Windows medya oturumlarını okuma ve yönetme
- [ ] Protokol, ajan ve testler
- [ ] `rc_core` ve kart
- [ ] Paket ve belgeler

**Denenecekler:** testlerde boş oturum, bilgisi eksik oynatıcı, büyük kapak. Cihazda: tarayıcı ve bir müzik uygulaması, sarma, oynatıcı değişimi.

**Bitti sayılır:** şarkı değişince kart 2 saniye içinde yenilenir, sarma bilgisayarda doğru yere gider.

---

## 2.3 — Gelen arama
[ADR-0060](../adr/0060-incoming-calls.md)

**Ne kazandırır:** telefon başka odadayken arayan bilgisayarda görünür, zil oradan susturulur.

- **Kapsam:** arayan adı ve uygulaması, PC'de bildirim, **Sustur**; arama bitince bildirimin kalkması.
- **Kapsam dışı:** bilgisayardan yanıtlama, reddetme ve konuşma, arama geçmişi.
- **Protokol:** olaylar `call.incoming`, `call.ended`; metot `call.silence`; yetenek `call.incoming`.
- **Telefon:** bildirim dinleyicisi arama türündeki bildirimleri ayırır. Susturma önce bildirim dinleyicisinin sisteme verdiği "arama sesini kapat" isteğiyle, olmazsa Rahatsız Etmeyin erişimi varsa zil kipiyle yapılır; arama bitince eski durum geri gelir.
- **PC uygulaması:** var olan bildirim gösterimi, **Sustur** düğmesiyle. Windows ajanı değişmez.
- **İzin ve güvenlik:** ayrı ve kapalı gelen **Gelen aramaları paylaş** anahtarı; bildirim paylaşımından bağımsızdır. Arayan adı günlüğe yazılmaz, saklanmaz.
- **Eski sürümler:** yetenek yoksa hiçbir şey değişmez. **Bluetooth:** çalışır.
- **Riskler:** telefon uygulamaları arama bildirimini farklı kurar; susturma isteğini Samsung yok sayabilir. İkisi de ancak gerçek aramayla görülür.

**Görevler**
- [ ] Arama bildirimini ayırma ve testleri
- [ ] Susturma ve eski duruma dönme
- [ ] Protokol, `rc_core`, PC bildirimi
- [ ] Ayar anahtarı, paket ve belgeler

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
- [ ] 2.4.0: kamera yayını (telefon), protokol ve testler
- [ ] 2.4.0: PC'de kamera ekranı, ayarlar, paket
- [ ] 2.4.1: sanal kamera ve görüntü aktarımı
- [ ] 2.4.1: kurulum ve kaldırma, paket, belgeler

**Denenecekler:** testlerde izin yok, bağlantı kopması, kamera başka uygulamada. Cihazda: 10 dakika kesintisiz görüntü, gecikme, bir görüntülü görüşme uygulaması.

**Bitti sayılır:** görüntü 720p'de en az 24 kareyle akar, sanal kamera Windows Kamera uygulamasında görünür, uygulama kaldırılınca iz kalmaz.

---

## Cihazda denenecekler
Sürümler bittikçe buraya eklenir.
