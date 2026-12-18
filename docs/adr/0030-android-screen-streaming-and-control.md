# ADR-0030: Android ekran yayını, uzaktan kontrol ve kilitli telefona erişim

- **Durum:** Önerildi
- **Tarih:** 2026-12-18
- **Karar veren:** Kullanıcı (yol seçimi: "açık tut" + otomatik onay, 2026-12-18); teknik ayrıntılar Öneri

## Bağlam
- Faz 6'da PC, telefon ekranını canlı görüp fare/klavyeyle kontrol eder ([ADR-0010](0010-webrtc-for-screen-and-input.md)). Kullanıcının tipik durumu: **telefon uzakta, ekranı kapalı ve kilitli.**
- Android ekran kaydı (MediaProjection) için telefonda onay ister. Android 14+ bu onay **tek kullanımlıktır** (her yayında yeniden; bir onayla yalnız bir `VirtualDisplay` kurulur). Android 13 ve öncesinde bir onay sonucu yeniden kullanılabilir.
- [ADR-0013](0013-android-screen-sharing-consent-mode.md) "Ekran paylaşımını açık tut" ayarını (varsayılan kapalı) zaten kararlaştırdı.
- Uygulamada Faz 5'ten beri `flutter_webrtc` var; bu paket Google libwebrtc'nin Android derlemesini (`io.github.webrtc-sdk:android`, `org.webrtc.*`) getirir. Tasarım dokümanındaki `stream-webrtc-android` aynı sınıfları ikinci kez ekler ve derleme çakışır.
- Erişilebilirlik hizmeti bugün yalnız `performGlobalAction` yapar; olay dinlemez, pencere içeriği okumaz ([ADR-0025](0025-android-control-actions.md)).
- Erişilebilirlik hizmeti sistem tarafından bağlıyken uygulama arka plandan etkinlik (Activity) başlatabilir (Android'in arka plan başlatma muafiyeti).

## Karar
1. **Yol (kullanıcı):** Uzaktaki kilitli telefona iki katmanla erişilir:
   - **"Açık tut" (ADR-0013):** telefon başında bir kez onay verilir; yakalama yayınlar arasında açık kalır, izleyici yokken kodlama durur.
   - **Otomatik onay ([ADR-0031](0031-android-auto-consent.md)):** "açık tut" kapalıysa ya da yakalama koptuysa (yeniden başlatma, sistem durdurdu) onay penceresine erişilebilirlik hizmeti kendisi basar. Varsayılan kapalı izinle.
2. **Uyandırma ve kilit:** `screen.start` gelince ekran kapalıysa uyandırılır ve yayın boyunca açık tutulur. Kilit ekranı yayında görünür; PIN/desen PC'den tıklanarak girilir. **Ajan PIN saklamaz ve girmez.**
3. **WebRTC:** Kotlin ajanı uygulamada zaten olan `io.github.webrtc-sdk:android` sürümünü doğrudan kullanır (`flutter_webrtc` ile aynı sürüme sabitlenir; ikinci kopya yok). Kodlama libwebrtc'nin donanım H.264 kodlayıcısıyla (MediaCodec); donanım H.264 yoksa yazılım VP8. 30 fps.
4. **Yakalayıcı:** Kendi yakalayıcımız `MediaProjection` + tek `VirtualDisplay`'i tutar; izleyici gidince yüzey ayrılır ama projeksiyon "açık tut" modunda kapatılmaz. Ekran dönünce `VirtualDisplay` yeniden boyutlanır, video boyutu değişir.
5. **Nerede çalışır:** `AgentService` içinde; yayın sırasında foreground service türü `connectedDevice | mediaProjection`. Protokol, durum makinesi ve giriş→hareket çevirisi `agent-core`'da (JVM testli); MediaProjection, PeerConnection, `dispatchGesture` ve onay etkinliği `app` modülünde.
6. **Protokol:** PC ile aynı `screen.*` ve `input` DataChannel'ı. Eklenenler:
   - `screen.start` onay beklerken sahibine `screen.consentPending` olayı gönderir; kumanda "Telefonda onay bekleniyor" gösterir. Onay en çok 60 sn beklenir; reddedilirse `permission_denied {reason: "consent_denied"}`, süre dolarsa `{reason: "consent_timeout"}`.
   - `screen.monitors` tek ekran döner (telefonun ekranı, o anki yönde).
   - Kalite: `low` 720p / `medium` 1080p / `high` doğal çözünürlük (uzun kenar), bit hızı buna göre.
7. **Giriş (ajanda çevrilir):** sol düğme bas-bırak = dokunma; aynı yerde ≥ 500 ms basılı = uzun basma; basılıyken hareket = sürükleme/kaydırma (`dispatchGesture`, devam eden vuruşlarla canlı); tekerlek = dikey kaydırma; sağ tık = Geri; orta tık = Ana ekran. `text` → odaktaki düzenlenebilir alana imleç konumuna eklenir; `Backspace`, `Delete`, `Enter`, ok tuşları alan üzerinde uygulanır; `Escape` = Geri.
8. **Yan çubuk:** Geri / Ana ekran / Son uygulamalar / Bildirimler / Kilitle — mevcut `android.globalAction` ve `power.lock` metotlarıyla (yeni protokol yok).
9. **Erişilebilirlik kapsamı genişler:** `canPerformGestures` (dokunma) ve `canRetrieveWindowContent` (yalnız odaktaki alanı bulmak ve ADR-0031'deki onay düğmesi için). Ajan içerik kaydetmez, günlüğe yazmaz.
10. **Yetenekler:** `screen.view` (her zaman `available`; onay yayın anında), `screen.control` (erişilebilirlik yoksa `no_permission`).
11. **Kumanda:** PC uygulamasında Android cihaz için Ekran sekmesi (`rc_ui` ortak). Görünümde yan çubuk, "Telefonda onay bekleniyor" durumu; giriş eşleme katmanında `ScreenTarget.android` doldurulur.
12. **Ölçüm:** `flutter_webrtc`'nin Windows'ta çözme maliyeti (CPU %, 1080p/30 fps) demo sırasında ölçülüp faz belgesine yazılır ([rapor §8 #5](../reports/2026-12-11-technology-and-architecture-options.md#8-açık-konular-adr-adayları)).
13. **Yaşam döngüsü (PC ile aynı kurallar):**
    - Aynı anda tek yayın; ikinci `screen.start` → `unavailable {reason: "busy"}`.
    - Yayını açan bağlantı kapanırsa ya da WebRTC koparsa yayın durur; "açık tut" açıksa yalnız kodlama durur, projeksiyon sürer.
    - Bildirimden "Durdur" projeksiyonu kapatır; sonraki yayın yeniden onay ister.
    - Yayın bitince ekranı açık tutma bırakılır; telefon kendi zaman aşımıyla kapanır. Otomatik kilitleme yok; yan çubuktaki Kilitle kullanılır.
    - "Ekran paylaşımını açık tut" ayarı telefondaki "Bu cihaz" ekranındadır, ADR-0031'deki ayarla yan yana.
    - Kumandada Android için `screen.start` zaman aşımı en az 75 sn (onay 60 sn + kurulum).
14. **İlk iş — telefonda deneme:** Kullanıcının telefonunda kısa bir sivri uç denemesi: (a) kilitli ve ekranı kapalı telefonda onay penceresi açılıyor mu, otomatik basılabiliyor mu; (b) "açık tut" ile projeksiyon ekran kapanıp kilitlenince yaşıyor mu, kilit ekranı yayında görünüyor mu; (c) libwebrtc donanım H.264 açılıyor mu. Sonuç plana yazılır; bir madde tutmazsa kullanıcıya yeniden sorulur.

## Değerlendirilen Alternatifler
- **`stream-webrtc-android` (tasarım dokümanı):** `flutter_webrtc`'nin getirdiği libwebrtc ile aynı sınıflar → derleme çakışması.
- **Yayını Flutter tarafında `flutter_webrtc` `getDisplayMedia` ile:** Flutter motoru ve etkinlik gerektirir; arka planda ölen motorla ajan ölür (ADR-0007/0024'e aykırı).
- **Yalnız "açık tut":** yeniden başlatma ya da sistemin projeksiyonu durdurması sonrası telefona gitmek gerekir; kullanıcı otomatik onayı da istedi.
- **ADB/Shizuku gelişmiş mod:** Android 14+'te onay penceresini kaldırıp kaldırmadığı belirsiz, PC'den ADB kurulumu ister; rapordaki gibi Faz 6 sonrasına bırakıldı.
- **Ajanın PIN'i saklayıp girmesi:** telefonun en önemli sırrı ajanda durur; reddedildi. PIN, yayında elle girilir.
- **Giriş çevirisinin kumandada (`rc_ui`) yapılması, ajana hareket mesajları gönderilmesi:** uzun basma ve canlı sürükleme zamanlaması cihazda daha doğru; protokol PC ile aynı kalır.

## Sonuçlar
- Olumlu: Uzaktaki kilitli telefon, platforma uygun yolla ("açık tut") ve gerekince otomatik onayla görülüp kontrol edilir; protokol PC ile aynı; libwebrtc tek kopya.
- Olumsuz / maliyet: Kilitli telefonda sistem onay penceresinin açılıp açılmadığı üreticiye/sürüme bağlı (deneme bunu gösterir; açılmazsa otomatik onay yalnız kilit açıkken işe yarar). "Açık tut" modunda kayıt simgesi sürekli açık, biraz pil. Erişilebilirlik hizmetinin kapsamı genişler. Bazı uygulamalar (bankacılık) `FLAG_SECURE` ile yakalanmayı engeller; siyah görünür.
- Etkilenen projeler: `mobile-app` (ajan: yakalama, WebRTC, giriş, onay etkinliği, ayarlar), `packages/rc_core` (`screen.consentPending`, yeni hata nedenleri), `packages/rc_ui` (Android hedefi, yan çubuk, onay bekleniyor durumu), `desktop-app` (Android için Ekran sekmesi), `protocol/`.
