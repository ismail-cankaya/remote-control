# Uzaktan Kontrol Sistemi — Tasarım Dokümanı

Tarih: 2026-12-10
Durum: Onaylandı (2026-12-10) — mimari kararların ayrıntısı: [`docs/adr/`](../adr/README.md)

> İşaretler: **[Kullanıcı]** = kullanıcının verdiği karar. **[Öneri]** = tasarımı yazanın kararı; kullanıcı itiraz etmedikçe geçerli, değiştirilebilir. **[Uygulayıcı]** = uygulayıcıya bırakılan.

---

## 1. Amaç ve Neden

Kullanıcı, kendi cihazları arasında **çift yönlü** çalışan, kendine ait bir uzaktan kontrol sistemi istiyor:

- **Telefondan bilgisayara:** bilgisayarı kapatma / yeniden başlatma / uyku, dosyalara bakma, ekranı canlı görüp kontrol etme.
- **Bilgisayardan Android telefona:** aynı türden işler; telefonun ekranını görme, dokunma, dosyalarına erişme.

Hazır bir ürün (TeamViewer, AnyDesk, RustDesk) yerine kendi sistemi: tamamen kendi kontrolünde, kendi ihtiyacına göre şekillenen, üçüncü taraf sunucusuna bağlı olmayan bir araç.

## 2. Kapsam

### 2.1 Hedefler

1. **[Kullanıcı]** Kullanım ağırlıkla **yerel ağda (LAN)**. Dışarıdan erişim, kullanıcının kuracağı **Tailscale / OpenVPN** üzerinden; sistem açısından VPN de "yerel ağ" gibi davranır.
2. **[Kullanıcı]** Hem Windows'ta hem Android'de **native uygulama** olacak; web arayüzü **kullanılmayacak**.
3. **[Kullanıcı]** Önce kontrol paneli (butonlar + dosyalar), sonra **canlı ekran görme ve kontrol** (aşamalı yol, "C").
4. **[Kullanıcı]** Android tarafında gerekli izinler (Erişilebilirlik, ekran kaydı, tüm dosyalara erişim, pil optimizasyonu muafiyeti) kullanıcı tarafından verilecek; root yok.
5. **[Kullanıcı]** PC uzaktan **yeniden başlatıldıktan veya oturum kapatıldıktan sonra**, kimse oturum açmadan da erişilebilir kalmalı (güç, dosya, bilgi). → Windows ajanı bir **Windows servisi** + kullanıcı oturumunda çalışan bir **yardımcı** olarak tasarlanır (§5.2).
6. **[Kullanıcı]** **PC ↔ PC** kontrol de yapılacak; ancak son aşamaya bırakılır (§8, Aşama 8). İzleyici ve giriş katmanı baştan buna uygun (kontrol edilen platformdan bağımsız) kurulur.
7. **[Öneri]** Android telefon ekranı kapalıyken/uykudayken de bağlantıları **gecikmesiz** kabul eder (§5.2 Android).

### 2.2 Hedef dışı (v1'de yok)

- **[Kullanıcı]** Bilgisayarı uzaktan **açma** (Wake-on-LAN) — gerek yok.
- **[Öneri]** İnternete doğrudan açık çalışma, aracı/relay sunucusu, NAT delme (STUN/TURN). VPN bu ihtiyacı karşılıyor.
- **[Öneri]** iOS, macOS, Linux desteği.
- **[Öneri]** Telefon ↔ telefon kontrol.
- **[Öneri]** Windows giriş ekranını, UAC onay penceresini ve kilit ekranını **görme/kontrol etme** (Windows "güvenli masaüstü"). Servis mimarisi bunu ileride eklemeye izin verir ama v1'de yok. Kilitli PC'de ekran yayını siyah/donmuş görünebilir; bu kabul edilen bir sınırlama. (Güç/dosya/bilgi işlemleri ise giriş ekranındayken de çalışır — Hedef 5.)
- **[Öneri]** Telefonu kapatma/yeniden başlatma (root olmadan mümkün değil). Bunun yerine telefonda **güç menüsünü açma** ve **ekranı kilitleme** sunulur.
- **[Öneri]** Ses aktarımı (karşı cihazın sesini dinleme), pano senkronizasyonu, bildirim yansıtma, dosya senkronizasyonu, çoklu kullanıcı. İleride eklenebilir; mimari buna engel olmamalı.

### 2.3 Anti-hedefler (çalışsa bile başarısızlık sayılır)

- Ağdaki **eşleşmemiş** herhangi bir cihazın komut gönderebilmesi (örn. misafir telefonunun PC'yi kapatabilmesi).
- Ajanın kullanıcı habersiz internete port açması (UPnP vb.) — **yapılmayacak**.
- Boştayken belirgin kaynak tüketimi: bağlantı yokken ajan ≈ %0 CPU, düşük RAM; Android'de pili belirgin tüketmemesi.
- Ekran izlenirken izlenen cihazda bunun **görünmemesi** — izleme her zaman görünür olmalı.

### 2.4 Başarı ölçütleri

- Aynı Wi-Fi'da yeni bir cihazı **1 dakikadan kısa** sürede eşleştirmek.
- Telefondan PC'yi **2 dokunuşta** (cihaz → güç butonu + onay) kapatmak / uyutmak.
- PC dosyasında gezinip telefona indirmek; telefondan PC'ye yüklemek.
- PC ekranını telefonda **akıcı (~30 fps)** ve **düşük gecikmeli (LAN'da hedef < 150 ms)** görmek, fare/klavye ile kontrol etmek.
- PC'den telefon ekranını görmek, tıklayarak dokunmak, kaydırmak, geri/ana ekran tuşlarını kullanmak.
- Aynısının Tailscale üzerinden de çalışması.

## 3. Kısıtlar

- PC: **Windows 11** (kullanıcının sistemi Windows 11 Pro for Workstations). **[Öneri]** Windows 10 22H2+ da desteklensin ama test önceliği Windows 11.
- Android: **[Öneri]** minSdk 29 (Android 10), targetSdk güncel. Android 14+ kısıtları dikkate alınacak:
  - Ekran kaydı (MediaProjection) için **her oturumda** kullanıcı onayı gerekebilir; bu sistemin değiştiremeyeceği bir platform kuralı. Bu yüzden ilk ekran yayını isteğinde telefonda onay penceresi çıkacak — kullanıcı telefonun başında değilse PC'den telefon ekranı başlatılamayabilir. (Bkz. §9 Açık riskler.)
  - Foreground service tipleri (`mediaProjection`, `dataSync`/`specialUse`) manifest'te bildirilmeli.
  - **[Kullanıcı]** Telefondaki ayarlarda **"Ekran paylaşımını açık tut"** seçeneği olur, **varsayılan: kapalı**.
    - Kapalı: izleyici ayrılınca yakalama durur; sonraki izlemede telefonda yeniden onay gerekir. Kumanda "Telefonda onay bekleniyor" durumunu gösterir.
    - Açık: izleyici ayrılınca yakalama devam eder, yalnızca kodlayıcı duraklatılır; sonraki izlemede onay gerekmez. Ekran kaydı göstergesi ve bildirim açık kalır (izleme görünür kalır), pil maliyeti kabul edilir. Telefondan bildirimle durdurulabilir.
- Uygulamalar mağazaya konmayacak (kişisel kullanım, APK yan yükleme); bu yüzden "Tüm dosyalara erişim" (`MANAGE_EXTERNAL_STORAGE`) ve Erişilebilirlik servisi kullanımı sorun değil.
- Ağ: LAN veya VPN arayüzü; cihazlar birbirine **doğrudan IP ile** ulaşabilir varsayımı.

## 4. Değerlendirilen Yaklaşımlar

| | Yaklaşım | Artı | Eksi |
|---|---|---|---|
| A | Native ajanlar + ajanların sunduğu **tek web arayüzü** | En az kod; tarayıcı WebRTC'yi hazır çözer | Kullanıcı web arayüzü istemedi |
| **B** | Native ajanlar + **Flutter ile native kumanda uygulaması** (Windows + Android tek kod tabanı) | Gerçek uygulama hissi; kumanda arayüzü bir kez yazılır | Derleme/dağıtım daha karmaşık; zor kısımlar (ekran yakalama, giriş enjeksiyonu) yine native kodda |
| C | Python PC ajanı + Kotlin Android | Başlangıçta hızlı | Akıcı ekran yayını ve donanım kodlama zahmetli; tek dosya dağıtım zor |
| — | RustDesk çatallama | Ekran paylaşımı hazır | Devasa kod tabanı; "kendi sistemim" hedefiyle çelişir — elendi |

**[Kullanıcı] Seçilen: B.**

## 5. Mimari

### 5.1 Genel bakış

Her cihazda iki rol var:

- **Ajan (agent):** Kontrol *edilen* taraf. Arka planda sürekli çalışır, ağdan gelen komutları dinler.
- **Kumanda (controller):** Kontrol *eden* taraf. Kullanıcının gördüğü Flutter arayüzü.

```
┌──────────────── Windows PC ────────────────┐        ┌────────────── Android Telefon ─────────────┐
│                                             │        │          (mobile-app — tek APK)             │
│  desktop-app (Flutter kumanda)              │──────▶│  Kotlin Ajan (Foreground Service)           │
│   - cihaz listesi, panel, dosya, ekran      │ TLS WS │   - güç menüsü/kilit, dosya, bilgi          │
│   - "Bu cihaz" ayarları ──┐ (localhost)     │ WebRTC │   - MediaProjection → H.264 → WebRTC        │
│                           ▼                 │        │   - AccessibilityService → dokunuş          │
│  rc-service.exe (Windows servisi, SYSTEM)   │◀──────│                                             │
│   - ağ, eşleştirme, güç, işlem, dosya, bilgi│ TLS WS │  Flutter kumanda (rc_core + rc_ui)          │
│            │ named pipe                     │ WebRTC │                                             │
│            ▼                                │        │                                             │
│  rc-session.exe (kullanıcı oturumunda)      │        │                                             │
│   - ekran → H.264 → WebRTC, SendInput, ses  │        │                                             │
└─────────────────────────────────────────────┘        └─────────────────────────────────────────────┘
```

- **[Kullanıcı]** Servis, masaüstü arayüz ve mobil taraf **ayrı projeler**dir (§7).
- Android'de ajan ve kumanda **tek APK** içinde (Flutter + Kotlin, platform kanalları ile) — mobil proje.
- Windows'ta ajan **ayrı süreçler** (Go: servis + oturum yardımcısı), kumanda uygulaması ayrı (Flutter). Hepsi tek kurulum paketiyle gelir. Neden ayrı: ajanın uygulama penceresi kapalıyken ve kimse oturum açmamışken de çalışması gerekiyor.

### 5.2 Bileşenler

#### Windows Ajanı (Go) — `windows-agent/`

İki süreçten oluşur (**[Kullanıcı]** kararı Hedef 5'in sonucu; ayrıntılar **[Öneri]**):

- **`rc-service.exe` — Windows servisi (LocalSystem, otomatik başlangıç):**
  - Ağ dinleyicisi (TLS WebSocket + HTTPS), mDNS duyurusu, eşleştirme, kimlik doğrulama — dış dünyaya açılan **tek kapı** budur.
  - Oturum gerektirmeyen işler: güç (kapat/yeniden başlat/uyku/hazırda beklet/oturumu kapat), sistem bilgisi, işlemler, dosyalar.
  - Kullanıcı oturumu açıldığında yardımcıyı o oturumda başlatır (`WTSQueryUserToken` + `CreateProcessAsUser`), oturum değişikliklerini (`WTS_SESSION_LOGON/LOGOFF/LOCK`) izler, yardımcı çökerse yeniden başlatır.
  - Servis, Session 0'da çalıştığı için kullanıcının masaüstünü yakalayamaz; oturuma bağlı işleri yardımcıya devreder.
- **`rc-session.exe` — oturum yardımcısı (aktif kullanıcı oturumunda):**
  - Ekran yakalama + kodlama + WebRTC, fare/klavye enjeksiyonu (`SendInput`), ekran kilitleme, ses seviyesi/medya tuşları (Core Audio kullanıcı oturumunda çalışır).
  - Sistem tepsisi simgesi: durum, "ekran izleniyor" göstergesi.
  - Ağa **doğrudan açılmaz**; servisle yerel bir IPC kanalı (named pipe, yalnızca servis erişebilir) üzerinden konuşur. Servis, ekran/giriş isteklerini yardımcıya iletir; WebRTC sinyalleşmesi de bu kanaldan geçer.
  - Oturum açık değilse ekran/giriş/ses yetenekleri `device.capabilities`'te "kullanılamaz (oturum yok)" olarak bildirilir.
- **Özellikler:**
  - Güç: kapat, yeniden başlat, uyku, hazırda beklet, kilitle, oturumu kapat. Kapat/yeniden başlat için isteğe bağlı gecikme (örn. 30 sn) ve iptal.
  - Sistem bilgisi: CPU, RAM, disk, ağ, pil (varsa), çalışma süresi, aktif pencere.
  - İşlemler: listele (ad, PID, CPU, RAM), sonlandır.
  - Ses: ana ses seviyesi, sessize alma; medya tuşları (oynat/duraklat/ileri/geri).
  - Dosyalar: sürücüleri listele, klasör gez, indir, yükle, sil (Geri Dönüşüm Kutusu'na), yeniden adlandır, klasör oluştur. Büyük dosyalarda kaldığı yerden devam (HTTP Range).
  - Ekran: monitör listesi, seçilen monitörü WebRTC ile yayınla; fare (hareket, tık, sağ tık, sürükle, tekerlek) ve klavye (tuşlar, kombinasyonlar, metin) olaylarını `SendInput` ile uygula.
- **Ekran yakalama + kodlama [Uygulayıcı, önerilen yol]:** DXGI Desktop Duplication ile yakalama, donanım H.264 kodlayıcısı (NVENC / QuickSync / AMF / Media Foundation), yazılım yedeği (OpenH264/x264). Hızlı başlangıç için FFmpeg (`ddagrab` + donanım kodlayıcı) alt süreç olarak kullanılabilir, sonra native'e geçilebilir. Çıktı H.264 Annex-B → `pion/webrtc` ile paketlenir.
- **WebRTC:** `pion/webrtc`. LAN/VPN olduğu için yalnızca **host ICE adayları**; STUN/TURN yok.

#### Android Uygulaması (Flutter + Kotlin) — `mobile-app/`

- **Ajan:** Kotlin **Foreground Service** (kalıcı bildirim: "Uzaktan kontrol aktif"). Açılışta otomatik başlar (`BOOT_COMPLETED`), pil optimizasyonundan muaf tutulması istenir.
- **Uykuda erişilebilirlik [Öneri]:** Ekran kapalıyken de bağlantı gecikmesiz kabul edilir. Servis bir **Wi-Fi kilidi** (`WifiManager.WifiLock`, düşük gecikme modu) ve mDNS için **multicast kilidi** tutar; sürekli **CPU wake lock tutulmaz** — yalnızca aktif bir bağlantı/aktarım/yayın sürerken alınır. Pil etkisi ölçülür (Aşama 4 kabul ölçütü: boşta, ekran kapalı, 8 saatte belirgin ek tüketim olmamalı).
- **Özellikler:**
  - Cihaz bilgisi: pil (seviye, şarj durumu), depolama, ağ, model/Android sürümü.
  - Güç/sistem eylemleri (AccessibilityService global actions): ekranı kilitle, güç menüsünü aç, geri, ana ekran, son uygulamalar, bildirim paneli, hızlı ayarlar.
  - Ses: medya/zil seviyesi, sessiz/titreşim.
  - Dosyalar: `MANAGE_EXTERNAL_STORAGE` ile dahili depolamada gezinme, indir, yükle, sil, yeniden adlandır, klasör oluştur.
  - Ekran: MediaProjection → donanım H.264 (MediaCodec) → WebRTC (Google libwebrtc Android derlemesi, örn. `stream-webrtc-android`, `ScreenCapturerAndroid` ile). Ekran döndürmesi değişince çözünürlük güncellenir.
  - Giriş: AccessibilityService `dispatchGesture` ile dokunma, uzun basma, kaydırma (swipe), sürükleme; odaktaki metin alanına metin yazma (`ACTION_SET_TEXT`).
- **Kumanda:** Flutter arayüzü (§6).

#### Flutter Kumanda — `desktop-app/`, `mobile-app/`, `packages/`

- **[Kullanıcı]** Masaüstü arayüz (`desktop-app/`, Flutter Windows) ve mobil uygulama (`mobile-app/`, Flutter Android + Kotlin ajan) **ayrı projeler**.
- **[Öneri]** Kodun tekrar yazılmaması için ortak kısımlar **ayrı Dart paketlerinde** durur ve iki uygulama bunları yerel yol bağımlılığı (`path:`) ile kullanır:
  - `packages/rc_core/` — protokol istemcisi, modeller, eşleştirme/sertifika sabitleme, keşif (mDNS), dosya aktarımı, WebRTC oturum yönetimi. Arayüz içermez; birim testleri burada.
  - `packages/rc_ui/` — paylaşılan ekranlar/bileşenler (cihaz listesi, panel, dosya gezgini, ekran izleyici). Platforma özgü giriş eşlemesi (dokunmatik → fare, fare → dokunma, fare → fare) burada **kontrol eden × kontrol edilen** platform çiftine göre seçilir; böylece Aşama 8'de PC ↔ PC eklemek yeni bir eşleme eklemekten ibaret olur.
- WebRTC alıcı tarafı: `flutter_webrtc`.
- Masaüstü uygulamasındaki "Bu cihaz" bölümü, yerel servisle **localhost** üzerinden konuşur (eşleştirme kodunu göstermek, eşleşmiş cihazları yönetmek için; yerel yönetim token'ı ile). Mobil uygulamada aynı işi platform kanalı yapar.

### 5.3 İletişim protokolü — `protocol/`

- **Taşıma:** Ajan tek bir TCP portunda **TLS** dinler (**[Öneri]** varsayılan `47800`, ayarlanabilir).
  - `wss://<ip>:47800/ws` — kontrol kanalı (JSON mesajlar).
  - `https://<ip>:47800/files/...` — dosya indirme/yükleme (akış, Range desteği). Kimlik doğrulama: kontrol kanalındaki aynı token, `Authorization: Bearer`.
- **Mesaj biçimi [Öneri]:** JSON-RPC benzeri.
  ```json
  { "id": 12, "method": "power.sleep", "params": {} }
  { "id": 12, "result": { "ok": true } }
  { "id": 13, "error": { "code": "permission_denied", "message": "..." } }
  { "event": "screen.stopped", "data": { "reason": "projection_revoked" } }
  ```
- **Metot ad alanları:** `device.*` (bilgi, yetenekler), `power.*`, `process.*`, `audio.*`, `fs.*`, `screen.*` (başlat/durdur/monitör seç + WebRTC sinyalleşmesi: offer/answer/ICE), `input.*` (yedek; asıl giriş DataChannel'dan), `pairing.*`.
- **Yetenek bildirimi:** `device.capabilities` her ajanın neyi desteklediğini döner (örn. Android'de `power.shutdown` yok, `system.powerMenu` var; Erişilebilirlik izni kapalıysa `input` yok). Arayüz butonları buna göre gösterilir/gizlenir.
- **Ekran ve giriş:** Video WebRTC medya akışında; fare/dokunma/klavye olayları WebRTC **DataChannel** üzerinden (düşük gecikme). Koordinatlar **normalize** (0–1) gönderilir, ajan kendi çözünürlüğüne çevirir.
- **Protokol tanımı:** `protocol/` altında insan okunur şartname + örnek mesajlar (test vektörleri). Go, Kotlin ve Dart tarafları bu belgeye göre yazılır. **[Uygulayıcı]** Elle yazılmış tipler mi, şemadan üretim mi — uygulayıcı seçer.
- **Sürümleme:** Bağlantıda `hello` mesajı ile protokol sürümü takası; uyumsuzsa anlaşılır hata.

### 5.4 Cihaz keşfi

- **[Öneri]** Ajanlar **mDNS/DNS-SD** ile kendini duyurur: `_rcontrol._tcp`, TXT kaydında cihaz adı, cihaz ID'si, platform, protokol sürümü.
  - Windows: Go mDNS kütüphanesi. Android: `NsdManager`.
- Kumanda uygulaması aynı ağdaki ajanları otomatik listeler.
- **Elle ekleme:** IP/host + port ile (VPN'de mDNS çalışmaz; Tailscale IP'si veya MagicDNS adı girilir). Eşleşmiş cihazlar son bilinen adresleriyle saklanır.

### 5.5 Güvenlik ve eşleştirme

- İlk çalıştırmada her ajan:
  - Kalıcı bir **cihaz ID'si** ve **kendinden imzalı TLS sertifikası** üretir.
- **Eşleştirme:**
  1. Kullanıcı ajan tarafında "Yeni cihaz eşleştir" der → ajan **6 haneli tek kullanımlık kod** (5 dk geçerli) ve aynı bilgiyi içeren bir **QR kod** gösterir (adres, port, sertifika parmak izi, kod).
  2. Telefon kumandası PC'yi eşlerken **QR okutur** (veya kodu girer). PC kumandası telefonu eşlerken kodu **elle girer** (PC'de kamera varsayılmıyor).
  3. Başarılı eşleştirmede ajan, o kumanda için **uzun ömürlü bir token** üretir; kumanda ajanın **sertifika parmak izini sabitler** (pinning). Sonraki bağlantılarda parmak izi değişirse bağlantı reddedilir ve kullanıcı uyarılır.
- Ajan, eşleşmemiş bağlantılara yalnızca `hello` ve `pairing.*` yanıtı verir.
- Eşleştirme denemelerinde hız sınırı (örn. 5 yanlış denemeden sonra kod geçersiz).
- Ajan tarafında **eşleşmiş cihazlar listesi** ve tek tıkla **iptal (revoke)**.
- Hassas eylemler (kapat, yeniden başlat, dosya silme, işlem sonlandırma) **kumandada** onay ister. **[Öneri]** Ajan tarafında ek onay istenmez (kullanıcının kendi cihazları).
- **İzleme görünürlüğü:** Ekran yayını sırasında Windows'ta tray simgesi/kenar göstergesi, Android'de sistemin kendi ekran kaydı göstergesi + bildirim. İstisna (Windows): PC'de önceden izin verilmişse, yönetici onayıyla (Windows parolası / PC'de onay) açılan "yönetici olarak bağlan" yayınında gösterge onaydan sonra kapanır; her böyle bağlantı ajan günlüğüne yazılır ([ADR-0029](../adr/0029-hidden-indicator-for-admin-sessions.md)).
- Ajan **UPnP/port yönlendirme yapmaz**. Dokümantasyonda "portu internete açma, VPN kullan" uyarısı yer alır.

## 6. Kullanıcı Arayüzü (Flutter Kumanda)

Ekranlar:

1. **Cihazlar:** Eşleşmiş cihazlar (çevrimiçi/çevrimdışı), ağda bulunan yeni cihazlar, "Elle ekle".
2. **Cihaz paneli** (sekme yapısı):
   - **Genel:** sistem bilgisi kartları; güç butonları (PC: kapat, yeniden başlat, uyku, hazırda beklet, kilitle, oturumu kapat / Android: kilitle, güç menüsü); ses kaydırıcısı; medya tuşları.
   - **Dosyalar:** gezgin; indir/yükle/sil/yeniden adlandır/yeni klasör; transfer ilerleme listesi.
   - **İşlemler** (yalnızca PC): liste, arama, sonlandır.
   - **Ekran:** tam ekran görüntüleyiciye geçiş.
3. **Ekran görüntüleyici:**
   - Telefondan PC'yi kontrol: **[Öneri]** iki mod — *Doğrudan* (dokunduğun yere tıklar; varsayılan) ve *Touchpad* (telefon dokunmatik yüzey gibi, imleç göreli hareket). Hareketler: tek dokunuş = sol tık, iki parmak dokunuş = sağ tık, uzun basıp sürükle = sürükleme, iki parmak kaydırma = tekerlek, iki parmak sıkıştırma = görüntüyü yakınlaştır (yalnızca görüntü). Ekran klavyesi açma butonu + özel tuş çubuğu (Ctrl, Alt, Win, Esc, Tab, F tuşları, Ctrl+Alt+Del hariç).
   - PC'den Android'i kontrol: fare tık = dokunma, basılı tut = uzun basma, sürükle = kaydırma, tekerlek = dikey kaydırma; yan çubukta Geri / Ana Ekran / Son Uygulamalar / Bildirimler / Kilitle; PC klavyesiyle yazma (odaktaki alana metin gönderilir).
   - PC'den PC'yi kontrol (Aşama 8): fare birebir aktarılır; izleyici penceresi odaktayken **tam klavye yakalama** (Win, Alt+Tab, Alt+F4 vb. düşük seviyeli klavye kancasıyla yakalanıp karşıya gönderilir); "klavye yakalamayı bırak" kısayolu.
   - Üst çubuk: monitör seçimi (PC), kalite (otomatik / yüksek / düşük), FPS/gecikme göstergesi, bağlantıyı kes.
4. **Bu cihaz / Ayarlar:** ajanı aç/kapat, "Yeni cihaz eşleştir" (kod + QR), eşleşmiş cihazlar ve iptal, port, Android'de izin durum listesi (her izin için "ver" butonu).

Metinler **Türkçe** (**[Öneri]**; i18n altyapısı ile, ileride İngilizce eklenebilir).

## 7. Proje ve Depo Yapısı

**[Kullanıcı]** Servis, masaüstü arayüz ve mobil taraf ayrı projeler. **[Öneri]** Hepsi **tek git deposunda, ayrı klasörlerde** (monorepo) durur; her proje kendi bağımlılıklarına, derlemesine ve testlerine sahiptir, birbirinin içine girmez.

```
remote-control/
├── windows-agent/        # Proje: Go — rc-service.exe (servis) + rc-session.exe (oturum yardımcısı)
├── desktop-app/          # Proje: Flutter Windows kumanda uygulaması
├── mobile-app/           # Proje: Flutter Android uygulaması + Kotlin ajan (android/)
├── packages/
│   ├── rc_core/          # Ortak Dart paketi: protokol istemcisi, keşif, eşleştirme, aktarım
│   └── rc_ui/            # Ortak Dart paketi: paylaşılan ekranlar ve giriş eşlemeleri
├── protocol/             # Protokol şartnamesi + örnek mesajlar (tüm projelerin sözleşmesi)
├── installer/            # Windows kurulum paketi (servis + yardımcı + masaüstü uygulaması)
└── docs/
```

Neden tek depo: protokol üç projenin ortak sözleşmesi; bir protokol değişikliği servis, masaüstü ve mobil kodu **aynı anda** etkiler ve tek commit/branch'te tutarlı kalmalı. Ayrıca fazlar birden fazla projeye dokunuyor (örn. Aşama 4: mobil ajan + masaüstü kumanda); "her faz için bir branch" kuralı tek depoda doğal çalışır, çoklu depoda aynı branch'i üç depoda açıp birlikte birleştirmek gerekir.

## 8. Aşamalar (yol haritası)

Her aşama sonunda çalışır, denenebilir bir şey olur.

| # | Aşama | Sonuç |
|---|---|---|
| 0 | **Temel iskelet** | Depo yapısı (§7), protokol şartnamesinin ilk hali, `windows-agent` iskeleti (servis kurulup başlıyor), `desktop-app` ve `mobile-app` iskeletleri derleniyor, `rc_core`/`rc_ui` paketleri bağlı |
| 1 | **Bağlantı + güvenlik (PC servisi)** | `rc-service` TLS WebSocket dinliyor, mDNS ile duyuruyor; eşleştirme (kod + QR); mobil uygulama PC'yi buluyor, eşleşiyor, `device.info` gösteriyor |
| 2 | **PC kontrol paneli** | Güç eylemleri, sistem bilgisi, işlemler — telefondan çalışıyor. `rc-session` yardımcısı + IPC ilk kez devrede: kilitle, ses/medya. Kabul: telefondan yeniden başlatılan PC, oturum açılmadan tekrar erişilebilir |
| 3 | **PC dosya yönetimi** | Gezinme, indirme/yükleme (devam ettirmeli), sil/yeniden adlandır/klasör |
| 4 | **Android ajanı (panel + dosya)** | Foreground service, mDNS, eşleştirme, bilgi, kilitle/güç menüsü/global eylemler, ses, dosyalar — PC'deki Flutter uygulamasından çalışıyor |
| 5 | **PC ekran yayını + kontrol** | WebRTC ile PC ekranı telefonda; fare/klavye; çoklu monitör; doğrudan/touchpad modları |
| 6 | **Android ekran yayını + kontrol** | MediaProjection + WebRTC ile telefon ekranı PC'de; dokunma/kaydırma/metin; döndürme |
| 7 | **Paketleme ve sağlamlaştırma** | Windows kurulum paketi (servis kaydı, Defender istisnası önerisi), imzalı APK, Tailscale üzerinden uçtan uca test, yeniden bağlanma, hata mesajları |
| 8 | **PC ↔ PC kontrol** | Masaüstü uygulamasından başka bir PC'nin ekranını görme ve kontrol; fare birebir, tam klavye yakalama |

## 9. Açık Riskler

- **Android 14+ ekran kaydı onayı:** Her yayın oturumunda telefonda onay gerekebilir. Telefon başında kimse yokken PC'den ekran görme başlatılamayabilir. Bu bir platform kısıtı; tasarım bunu "onay bekleniyor" durumu olarak ele almalı.
- **Erişilebilirlik servisi kapanması:** Bazı üreticiler (Xiaomi, Samsung vb.) arka plan uygulamalarını ve erişilebilirlik servislerini agresif şekilde kapatır. İzin ekranında üreticiye özel yönlendirme gerekebilir.
- **Windows güvenli masaüstü:** UAC/kilit ekranı yakalanamaz (bkz. §2.2).
- **Donanım kodlayıcı çeşitliliği:** GPU'ya göre farklı kodlayıcı; yazılım yedeği şart.
- **Antivirüs algısı:** İmzasız, SYSTEM olarak çalışan, ekran yakalayıp giriş enjekte eden bir program Windows Defender'a uzaktan erişim truva atı gibi görünebilir. **[Öneri]** Ücretli kod imzalama sertifikası alınmaz (kişisel kullanım); kurulum paketi kurulum klasörü için Defender istisnası eklemeyi önerir (kullanıcı onayıyla). FFmpeg alt süreci de bu klasörde durur.

## 10. Geliştirme Kuralları ve Takip **[Kullanıcı]**

Ayrıntılar: [`docs/development-guidelines.md`](../development-guidelines.md). Özet:

- Faz başına branch (`phase-<N>-<short-name>`), adım başına commit (Conventional Commits, kapsam = proje).
- ⚠️ **Hiçbir commit mesajında Claude / yapay zekâ etiketi yer almaz.**
- ⚠️ **`test` ve `main` dallarına merge ve push, kullanıcının açık onayı olmadan yapılmaz.** Çalışma dalında commit ve push için onay gerekmez (2026-12-22).
- Çevik ilkeler: her faz sonunda çalışan çıktı + kullanıcıyla gözden geçirme; küçük, test edilmiş adımlar.
- Gidişat [`docs/README.md`](../README.md) üzerinden takip edilir: faz dosyaları (`docs/phases/`), promptlar (`docs/prompts/`), mimari kararlar (`docs/adr/`).
- Her projenin kodu kendi `docs/code-overview.md` dosyasında özet + detaylı anlatılır ve her adımda güncellenir.

## 11. Uygulayıcıya Bırakılanlar

- Ekran yakalama/kodlama yöntemi (FFmpeg ile başlayıp native'e geçmek veya doğrudan native).
- Go, Kotlin ve Dart için kullanılacak somut kütüphaneler (mDNS, WebSocket sunucusu, Flutter durum yönetimi vb.).
- Protokol tiplerinin elle mi şemadan mı üretileceği.
- Kalite/bit hızı uyarlama stratejisi.
- Test stratejisi ayrıntıları (protokol için birim testleri, ajanlar için entegrasyon testleri beklenir).
- Windows kurulum paketi aracı (Inno Setup, WiX, MSIX vb.). → Karar: [ADR-0032](../adr/0032-windows-installer-inno-setup.md) (Inno Setup 6).
- Verilerin (token'lar, eşleşmiş cihazlar, sertifikalar) saklanacağı yer — işletim sisteminin güvenli deposu tercih edilir (Windows DPAPI, Android Keystore).
