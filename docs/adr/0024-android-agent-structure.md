# ADR-0024: Android ajanının yapısı, sunucu yığını ve yaşam döngüsü

- **Durum:** Önerildi
- **Tarih:** 2026-12-16
- **Karar veren:** Öneri (kullanıcı onayı bekleniyor)

## Bağlam
Faz 4'te telefon **kontrol edilen** taraf olur. [ADR-0007](0007-kotlin-android-agent-in-single-apk.md) ajanın Kotlin ile aynı APK'da, foreground service olarak yazılacağını; [ADR-0014](0014-android-idle-reachability.md) Wi-Fi/multicast kilitlerini ve açılışta başlamayı; [ADR-0012](0012-pairing-and-certificate-pinning.md) / [ADR-0017](0017-sas-pairing-for-manual-code-entry.md) eşleştirmeyi belirledi. Açık kalanlar:
- Ajan, Windows ajanıyla **aynı protokolü** (TLS WebSocket `/ws` + HTTPS `/files`, aynı port 47800) konuşmalı; Go tarafındaki her kural (kanonik kodlayıcı, 1 MiB, derinlik 64, `hello` zaman aşımı, eşleştirme oturumu, SAS, aktarım) Kotlin'de yeniden yazılacak. Uyumu kanıtlamanın yolu gerekir.
- Android'de hazır bir TLS + WebSocket + HTTP sunucusu yok; kütüphane seçilmeli.
- Android 14+ her foreground service için bir **tür** ister; Android 15 `dataSync` türünü günde 6 saatle sınırlar ve açılışta (`BOOT_COMPLETED`) bazı türlerin başlatılmasını yasaklar.
- Telefondaki Flutter arayüzü ajanı yönetmeli (eşleştirme kodu/QR göster, SAS onayla, eşleşmiş cihazlar, iptal). Windows'ta bu, yerel yönetim kanalıdır ([ADR-0019](0019-local-admin-channel.md)).

## Karar
1. **İki katman:** `mobile-app/android/agent-core` — Android'e bağımlı olmayan saf Kotlin/JVM Gradle modülü (protokol kodlayıcı, `hello`, eşleştirme + SAS, yönlendirici, `fs` yol kuralları ve işlemleri, `/files` aktarımı, eşleşmiş cihaz deposu). `app` modülü yalnız Android'e özgü parçaları ekler (foreground service, NsdManager, Keystore, erişilebilirlik, ses, pil, depolama) ve bunları `agent-core`'daki arayüzlerle bağlar.
2. **Uyum kanıtı:** `agent-core` JVM birim testleri `protocol/vectors` dosyalarını okur (Go ve Dart ile aynı vektörler). Ayrıca `agent-core`'dan bir **JVM test ajanı** (`rc-testagent` eşdeğeri, geçici kök klasörle) çalıştırılır ve `rc_core`'un mevcut birlikte çalışma testleri (eşleştirme, SAS, `fs.*`, 8 MiB kesilip devam eden aktarım) ona karşı da koşar.
3. **Sunucu yığını:** Ktor sunucusu, **Netty** motoru (TLS + WebSocket + HTTP aynı portta; `Range` için hazır destek; Kotlin coroutine'leri). İlk görev bir **sivri uç denemesidir**: telefonda Netty + TLS + WebSocket çalışıyor ve APK boyut artışı < 8 MB. Başarısız olursa yedek: Java-WebSocket (TLS) + NanoHTTPD (`/files`, ayrı port 47802) — protokolde port değişikliği gerektirir, bu yüzden kullanıcıya yeniden sorulur.
4. **Kimlik ve sırlar:** EC P-256 anahtar çifti **Android Keystore**'da üretilir (dışarı aktarılamaz), kendinden imzalı sertifika `KeyGenParameterSpec` ile; TLS `AndroidKeyStore` `KeyManagerFactory` ile kurulur. Cihaz ID'si ve eşleşmiş cihazlar (token'ın yalnız SHA-256 özeti) uygulamanın özel klasöründe JSON. JVM test ajanı aynı arayüzün dosya tabanlı uygulamasını kullanır.
5. **Foreground service:** tür `connectedDevice` (izin önkoşulu `CHANGE_WIFI_MULTICAST_STATE`, zaten var; süre sınırı yok, açılışta başlatılabilir). Kalıcı bildirim: "Uzaktan kontrol açık · N bağlı cihaz", bildirimden "Durdur". `BOOT_COMPLETED` ve `MY_PACKAGE_REPLACED` alıcıları servisi başlatır (kullanıcı ajanı bir kez açtıysa). Ajan kapatılabilir ("Bu cihaz" ekranından); kapalıyken port dinlenmez.
6. **Flutter ↔ ajan:** aynı süreçte olduğu için yerel WebSocket yerine **platform kanalı** `io.rcontrol.mobile/agent` (MethodChannel + EventChannel). Metot ve olaylar `admin.*` ile birebir aynı adları ve JSON biçimini kullanır (`admin.pairing.start`, `admin.pairing.sasPending` …) — böylece masaüstündeki "Bu cihaz" ekran parçaları `rc_ui`'ye taşınır ve iki uygulama aynı ekranı farklı bir `AdminGateway` ile kullanır.
7. **Keşif:** `NsdManager` ile `_rcontrol._tcp`, TXT alanları Windows ajanıyla aynı; multicast kilidi ADR-0014'teki gibi.

## Değerlendirilen Alternatifler
- **Tüm ajan `app` modülünde, yalnız cihazda test:** her değişiklik telefon gerektirir; Go/Dart ile aynı vektör ve birlikte çalışma testleri koşturulamaz. Seçilmedi.
- **Ktor CIO motoru:** daha hafif ama sunucu tarafında TLS desteklemiyor.
- **Kendi HTTP/WebSocket ayrıştırıcımız (`SSLServerSocket` üzerinde):** bağımlılık yok ama RFC 6455 çerçeveleme, Range ve HTTP/1.1 ayrıntılarında hata riski yüksek.
- **Ajan mantığını Flutter/Dart'ta yazmak (`rc_core` yeniden kullanılır):** ADR-0007'ye aykırı; Flutter motoru arka planda ölünce ajan da ölür, erişilebilirlik ve foreground service yine Kotlin ister.
- **Yerel WebSocket yönetim kanalı (Windows gibi):** aynı süreçte gereksiz bir ağ yüzeyi ve token dosyası.
- **FGS türü `dataSync` / `specialUse`:** `dataSync` Android 15'te 6 saat sınırlı; `specialUse` gerekçe ister ve açılış kısıtları belirsiz.

## Sonuçlar
- Olumlu: protokol uyumu cihaz olmadan, Go ve Dart ile aynı testlerle kanıtlanır; ajan mantığının çoğu JVM'de hızlı test edilir; "Bu cihaz" ekranı iki uygulamada ortak.
- Olumsuz / maliyet: Netty APK'ya birkaç MB ekler; Keystore anahtarının Netty TLS ile çalışması denenmeden bilinmiyor (sivri uç denemesi); protokol mantığı üçüncü kez (Go, Dart, Kotlin) yazılıyor.
- Etkilenen projeler: `mobile-app` (yeni `agent-core` modülü, servis, izinler), `packages/rc_ui` ("Bu cihaz" ekranı taşınır), `desktop-app` (taşınan ekranı kullanır), `packages/rc_core` (birlikte çalışma testleri JVM ajanına karşı da).
