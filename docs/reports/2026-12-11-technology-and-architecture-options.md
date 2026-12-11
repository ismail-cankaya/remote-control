# Teknoloji ve Mimari Seçenekleri Raporu

- **Tarih:** 2026-12-11
- **Kapsam:** `windows-agent`, `mobile-app` (Android ajanı + kumanda), `desktop-app`, ortak paketler, protokol ve güvenlik
- **İlgili:** [Tasarım dokümanı](../design/2026-12-10-remote-control-design.md) · [ADR'ler](../adr/README.md)

> Bu rapor her proje için değerlendirilen yazılım dillerini ve mimari seçenekleri, seçilen yolu ve gerekçesini karşılaştırır. Kütüphane sürümleri Faz 0 Görev 2'de makinede doğrulanıp [`development-setup.md`](../development-setup.md)'ye yazılacaktır. Raporun sonunda yeni ADR gerektirebilecek **açık konular** listelenmiştir.

---

## 1. Yönetici Özeti

| Proje / Katman | Seçilen | Başlıca alternatifler | Seçim gerekçesi (kısa) |
|---|---|---|---|
| Windows ajanı | **Go** (`rc-service` + `rc-session`) | Rust, C#/.NET, C++ | Tek statik exe, olgun saf-Go WebRTC (pion), hızlı geliştirme |
| Windows ekran yakalama | **DXGI Desktop Duplication** (başlangıçta FFmpeg `ddagrab` ile) | Windows.Graphics.Capture, GDI | Düşük gecikme, GPU üzerinde kalır, ileride giriş ekranını da yakalayabilir |
| Video kodlama | **H.264**, donanım (NVENC/QSV/AMF/MF) + yazılım yedeği | VP8/VP9, H.265, AV1, MJPEG | Her cihazda donanım kodlama/çözme; WebRTC'de evrensel destek |
| Android ajanı | **Kotlin** (foreground service) | Java, saf Flutter, Shizuku/ADB tabanlı sunucu | Platform API'lerine birinci sınıf erişim; root/ADB gerekmez |
| Android ekran + giriş | **MediaProjection + MediaCodec + libwebrtc**, **AccessibilityService** | scrcpy tarzı ADB/Shizuku sunucusu, root | Kurulumu en basit, yeniden başlatmaya dayanıklı yol |
| Kumanda arayüzü | **Flutter** (Windows + Android) | Compose Multiplatform, .NET MAUI, Avalonia, Qt, React Native | Tek arayüz kodu, iki platformda native derleme, olgun `flutter_webrtc` |
| Kontrol kanalı | **TLS WebSocket + JSON (JSON-RPC benzeri)** | gRPC, MQTT, Protobuf/WebSocket | Üç dilde basit, okunabilir, test vektörleriyle doğrulanabilir |
| Ekran/giriş taşıma | **WebRTC** (video) + **DataChannel** (giriş) | H.264/WebSocket, MJPEG/HTTP, özel UDP | Uyarlamalı bit hızı, düşük gecikme, tıkanıklık kontrolü hazır |
| Dosya aktarımı | **HTTPS akış + Range** | WebSocket parçaları, DataChannel | Kaldığı yerden devam, akış, basit |
| Keşif | **mDNS/DNS-SD** + elle adres | UDP yayını, yalnız elle | Ev ağında sıfır yapılandırma; VPN'de elle |
| Güvenlik | **Kendinden imzalı TLS + sertifika sabitleme + eşleştirme kodu + token** | mTLS, Noise, PAKE | CA'sız, internetsiz güvenli kanal — **eşleştirme adımı için PAKE önerisi, bkz. §7.3** |

---

## 2. Değerlendirme Ölçütleri

Her seçenek şu ölçütlere göre puanlandı (★ = zayıf, ★★★ = güçlü):

1. **Gecikme / performans** — özellikle ekran yayını (hedef LAN'da < 150 ms, ~30 fps).
2. **Platform API erişimi** — Windows servisleri, DXGI, SendInput, Core Audio; Android MediaProjection, Accessibility.
3. **WebRTC olgunluğu** — o dilde/çatıda üretim kalitesinde WebRTC.
4. **Dağıtım kolaylığı** — tek dosya, çalışma zamanı bağımlılığı, boyut.
5. **Geliştirme hızı ve bakım** — tek kişilik kişisel proje; okunabilirlik, araç desteği.
6. **Güvenlik** — bellek güvenliği, saldırı yüzeyi.

---

## 3. Windows Ajanı (`windows-agent`)

### 3.1 Dil seçenekleri

| Ölçüt | **Go** ✅ | Rust | C# / .NET 8+ | C++ |
|---|---|---|---|---|
| Gecikme / performans | ★★★ (GC duraklamaları ekran döngüsünde ihmal edilebilir) | ★★★ | ★★☆ | ★★★ |
| Windows API erişimi | ★★☆ (`x/sys/windows`; COM/DXGI için sarmalayıcı gerekir) | ★★★ (`windows-rs` resmi, tam) | ★★★ (P/Invoke, WinRT, servis şablonu) | ★★★ |
| WebRTC olgunluğu | ★★★ **pion** — saf Go, yaygın üretim kullanımı | ★★☆ `webrtc-rs` (pion portu; bakım temposu düşük) | ★☆☆ SIPSorcery (saf C#, daha küçük topluluk); MixedReality-WebRTC arşivlendi | ★★★ Google libwebrtc (derlemesi çok ağır) |
| Dağıtım | ★★★ tek statik exe, bağımlılıksız | ★★★ tek exe | ★★☆ self-contained/AOT ile tek dosya ama büyük | ★★☆ CRT/DLL yönetimi |
| Geliştirme hızı | ★★★ | ★★☆ (öğrenme eğrisi, derleme süresi) | ★★★ | ★☆☆ |
| Güvenlik | ★★★ bellek güvenli | ★★★ bellek güvenli | ★★★ bellek güvenli | ★☆☆ |

**Karar: Go** ([ADR-0006](../adr/0006-go-for-windows-agent.md)). Belirleyici etken: ajanın en zor parçası WebRTC ve pion bu alanda Go'yu öne çıkarıyor; tek exe dağıtımı servis kurulumunu basitleştiriyor.
**Bedeli:** DXGI/D3D11 ve Core Audio COM arayüzleri Go'dan doğrudan çağrılamaz — ya syscall/COM sarmalayıcıları yazılır ya da (başlangıçta) FFmpeg alt süreci kullanılır.
**Ne zaman yeniden düşünülmeli:** Native yakalama/kodlama katmanı Go'da çok zahmetli olursa yalnızca o katman küçük bir C/C++ DLL'e (cgo) taşınabilir; ajanın geri kalanı Go kalır.

### 3.2 Süreç mimarisi seçenekleri

| Seçenek | Yeniden başlatma sonrası erişim | Ekran/giriş | Karmaşıklık | Güvenlik |
|---|---|---|---|---|
| A. Oturum açılınca Görev Zamanlayıcı ile tek süreç | ❌ oturum açılana kadar yok | ✅ | Düşük | İyi |
| **B. Servis (SYSTEM) + oturum yardımcısı** ✅ | ✅ | ✅ (yardımcı üzerinden) | Orta–yüksek | İyi (ağa tek kapı) |
| C. A + Windows otomatik oturum açma | ✅ | ✅ | Düşük | ❌ PC fiziksel olarak korumasız |
| D. Tek servis, ekranı SYSTEM olarak oturumun masaüstünde yakalar | ✅ | ✅ giriş ekranı dahil | Yüksek | Orta (tüm iş SYSTEM'de) |

**Karar: B** ([ADR-0005](../adr/0005-windows-agent-service-and-session-helper.md)). D, RustDesk gibi ürünlerin giriş ekranını gösterebilmek için yaptığıdır; B'den D'ye geçiş ileride yardımcının SYSTEM token'ıyla `winlogon` masaüstünde başlatılmasıyla mümkündür, bu yüzden B kapıyı kapatmaz.

**Servis ↔ yardımcı IPC seçenekleri:**

| Seçenek | Not |
|---|---|
| **Named pipe** (ACL: yalnız SYSTEM + oturum kullanıcısı) ✅ | Ağa açık değil, Windows'un yerel güvenlik modeli |
| localhost TCP | Ağ yığınına açılır; başka yerel süreçler bağlanabilir |
| gRPC (named pipe üstünde) | Tip güvenliği; Go'da ek bağımlılık ve kod üretimi — şimdilik gereksiz |

### 3.3 Ekran yakalama seçenekleri

| Yöntem | Gecikme | CPU | Not |
|---|---|---|---|
| GDI `BitBlt` | Yüksek | Yüksek | Basit ama 30 fps 1080p için yetersiz |
| **DXGI Desktop Duplication** ✅ | Düşük | Düşük (GPU) | Win8+; yalnız değişen bölgeler; SYSTEM bağlamında giriş masaüstüne de bağlanabilir |
| Windows.Graphics.Capture (WGC) | Düşük | Düşük | Win10 1803+; pencere bazlı yakalama da yapar; WinRT gerektirir, Go'dan kullanmak zahmetli; güvenli masaüstünü yakalamaz |
| FFmpeg `ddagrab` (alt süreç) | Düşük | Düşük | DXGI'yi FFmpeg içinden kullanır ve doğrudan donanım kodlayıcıya bağlar — **en hızlı başlangıç yolu** |

**Öneri:** Faz 5'te FFmpeg `ddagrab` → donanım H.264 kodlayıcı ile başla (makinede FFmpeg kurulu), çıktıyı pion'a ver. Gecikme veya dağıtım sorunu olursa native DXGI + Media Foundation'a geç. Bu karar Faz 5 başlarken ADR'ye dönüşür.

### 3.4 Video kodek seçenekleri

| Kodek | Donanım kodlama (PC) | Donanım çözme (telefon/PC) | WebRTC desteği | Not |
|---|---|---|---|---|
| **H.264** ✅ | Tüm GPU'lar | Tüm cihazlar | Evrensel | Düşük gecikme profili (baseline/constrained high) |
| VP8 | Yok (yazılım) | Kısmi | Evrensel | CPU maliyeti yüksek |
| VP9 | Yeni GPU'lar | Çoğu | İyi | Aynı kalitede daha düşük bit hızı |
| H.265 | Çoğu | Çoğu | Sınırlı | WebRTC'de taraflar arası uyum sorunlu |
| AV1 | Yalnız yeni GPU'lar | Yeni cihazlar | Artıyor | En verimli; donanım desteği henüz evrensel değil |

**Karar: H.264**; ileride yetenek takasıyla AV1/VP9 eklenebilir (protokolde `screen.*` codec müzakeresi bunun için yer bırakır).

### 3.5 Giriş enjeksiyonu

| Yöntem | Not |
|---|---|
| **`SendInput`** ✅ | Kullanıcı oturumunda yeterli; UIPI nedeniyle yüksek bütünlüklü (yönetici) pencerelere giriş için yardımcının da yükseltilmiş olması gerekebilir |
| Sanal HID sürücüsü | Güvenli masaüstü dahil her yerde çalışır; sürücü imzalama gerekir — kişisel proje için orantısız |

---

## 4. Android (`mobile-app`)

### 4.1 Ajan dili

| Ölçüt | **Kotlin** ✅ | Java | Saf Flutter/Dart |
|---|---|---|---|
| Platform API erişimi | ★★★ birinci sınıf | ★★★ | ★☆☆ servis, MediaProjection, Accessibility için yine native kod gerekir |
| Eşzamanlılık | ★★★ coroutines | ★★☆ | — |
| Geliştirme hızı | ★★★ | ★★☆ | — |

**Karar: Kotlin** ([ADR-0007](../adr/0007-kotlin-android-agent-in-single-apk.md)). Ajan, Flutter motorundan bağımsız bir foreground service'te çalışır; arayüz kapalıyken de yaşar.

### 4.2 Ekran yakalama + giriş mimarisi — en önemli Android kararı

| Seçenek | Kurulum | Ekran onayı | Yeniden başlatma sonrası | Giriş | Not |
|---|---|---|---|---|---|
| **A. MediaProjection + AccessibilityService** ✅ | İzinleri bir kez ver | Android 14+ **her oturumda** (ayarla kısmen hafifletilir, ADR-0013) | ✅ kendiliğinden çalışır | `dispatchGesture` (dokunma, kaydırma); metin `ACTION_SET_TEXT` | Mağaza dışı kişisel kullanımda en sorunsuz yol |
| B. scrcpy tarzı sunucu, **Shizuku** veya kablosuz ADB üzerinden | Geliştirici seçenekleri + kablosuz hata ayıklama + Shizuku | **Onay yok** (shell yetkisiyle yakalama) | ❌ Root yoksa her yeniden başlatmada Shizuku'yu yeniden başlatmak gerekir | `InputManager` enjeksiyonu — gerçek dokunma, çoklu dokunma, tuşlar | Ekran deneyimi daha iyi, ama kırılgan kurulum |
| C. Root | Root | Yok | ✅ | Tam | Kullanıcı root istemiyor — elendi |
| D. MediaProjection + özel ekran klavyesi (IME) | A + IME seçimi | A ile aynı | ✅ | Metin girişi IME ile daha güvenilir | A'ya eklenebilir |

**Karar: A** (ADR-0007, ADR-0013). **Öneri:** B'yi Faz 6 sonrasında **isteğe bağlı "gelişmiş mod"** olarak değerlendir — Android 14+ onay penceresi pratikte can sıkıcı olursa en etkili çözüm budur. (Açık konu §8-1.)

### 4.3 Android'de sunucu ve WebRTC

| Katman | Seçenekler | Öneri |
|---|---|---|
| TLS WebSocket + HTTPS sunucu | **Ktor (CIO motoru)**, NanoHTTPD, Java-WebSocket | Ktor: coroutine uyumlu, WebSocket + HTTP + TLS tek yerde |
| WebRTC | **Google libwebrtc Android derlemesi** (`ScreenCapturerAndroid`, donanım kodlayıcı fabrikası) | Tek ciddi seçenek; MediaProjection ile doğrudan entegre |
| Keşif | **`NsdManager`** | Sistem servisi, ek bağımlılık yok |
| Sır saklama | **Android Keystore** | Token ve TLS anahtarı donanım destekli depoda |

### 4.4 Arayüz katmanı

| Seçenek | Not |
|---|---|
| **Flutter** ✅ | Kumanda arayüzü masaüstüyle ortak (`rc_ui`) |
| Jetpack Compose | En "native" Android hissi, ama masaüstü arayüz ayrı yazılır (veya Compose Multiplatform'a geçilir, bkz. §5) |

---

## 5. Kumanda Arayüzü (`desktop-app`, `mobile-app`, `packages/rc_ui`)

### 5.1 Çatı seçenekleri

| Ölçüt | **Flutter** ✅ | Compose Multiplatform | .NET MAUI | Avalonia | Qt (C++/QML) | React Native |
|---|---|---|---|---|---|---|
| Windows + Android tek kod | ★★★ | ★★★ (masaüstü JVM üzerinde) | ★★★ | ★★☆ (Android desteği daha yeni) | ★★★ | ★☆☆ (Windows desteği zayıf) |
| Native derleme / performans | ★★★ AOT | ★★☆ masaüstünde JVM | ★★☆ | ★★☆ | ★★★ | ★★☆ |
| WebRTC alıcı | ★★★ `flutter_webrtc` (Windows + Android) | ★☆☆ masaüstünde hazır çözüm zayıf | ★☆☆ | ★☆☆ | ★★☆ (libwebrtc elle) | ★★☆ |
| Dağıtım boyutu | ★★☆ | ★☆☆ (JVM paketlenir) | ★★☆ | ★★☆ | ★★☆ | ★★☆ |
| Geliştirme hızı | ★★★ hot reload | ★★★ | ★★☆ | ★★☆ | ★☆☆ | ★★☆ |
| Lisans | BSD | Apache 2.0 | MIT | MIT | LGPL/ticari | MIT |

**Karar: Flutter** ([ADR-0003](../adr/0003-native-flutter-controllers.md)). Belirleyici etken: iki platformda çalışan, olgun bir WebRTC alıcısı. Compose Multiplatform en güçlü alternatif (Android ajanıyla aynı dil — Kotlin), ancak masaüstü tarafında WebRTC ve JVM dağıtımı zayıf.

### 5.2 Uygulama içi mimari (öneri)

```
desktop-app / mobile-app   →  yalnız başlatma, platforma özgü bağlama (platform kanalı, pencere)
        │
packages/rc_ui             →  ekranlar, widget'lar, giriş eşlemeleri, tema, l10n
        │
packages/rc_core           →  protokol, bağlantı yönetimi, eşleştirme, keşif, aktarım, WebRTC oturumu (UI yok)
```

| Konu | Seçenekler | Öneri |
|---|---|---|
| Durum yönetimi | **Riverpod**, Bloc, Provider, signals | **Riverpod** — test edilebilir, `rc_core` servislerini bağımlılık olarak enjekte etmeye uygun, kod üretimi zorunlu değil (Faz 1'de ADR) |
| Yerelleştirme | **gen-l10n (ARB)**, easy_localization | gen-l10n — Flutter'ın resmi yolu (Faz 0'da kuruluyor) |
| mDNS keşif | **bonsoir**, `multicast_dns` | bonsoir — Windows ve Android'de yayın + keşif; `multicast_dns` yalnız sorgu |
| Güvenli depolama | **flutter_secure_storage** (Windows DPAPI, Android Keystore) | Token ve sabitlenmiş parmak izleri için |
| QR okuma | **mobile_scanner** | Eşleştirme QR'ı (yalnız mobil) |

**Risk:** `flutter_webrtc` Windows'ta video çözmeyi büyük olasılıkla yazılımla yapar; yüksek çözünürlükte CPU maliyeti PC ↔ PC (Faz 8) senaryosunda hissedilebilir. Faz 6'da ölçülmeli.

---

## 6. Protokol ve Taşıma

### 6.1 Kontrol kanalı

| Seçenek | Artı | Eksi |
|---|---|---|
| **JSON-RPC benzeri / TLS WebSocket** ✅ | Okunabilir, her dilde hazır, test vektörleri kolay | Tip tutarlılığı elle (vektörler denetler) |
| gRPC (HTTP/2) | Güçlü tipler, akış | Flutter'da Windows + Android için gRPC ve TLS sabitleme zahmetli; WebRTC sinyalleşmesine fazla |
| Protobuf / WebSocket | Kompakt, tipli | Üç dilde kod üretim zinciri; hata ayıklama zor |
| MQTT | Yayın/abone | Bir aracı (broker) gerektirir — ADR-0004 ile çelişir |

### 6.2 Ekran / giriş taşıma

| Seçenek | Gecikme | Ağ uyarlaması | Karmaşıklık |
|---|---|---|---|
| **WebRTC + DataChannel** ✅ | ★★★ (UDP, jitter buffer) | ★★★ (tıkanıklık kontrolü, bit hızı uyarlama) | Orta–yüksek |
| H.264 / WebSocket | ★★☆ (TCP satır başı tıkanması) | ★☆☆ elle | Düşük |
| MJPEG / HTTP | ★☆☆ | ★☆☆ | Çok düşük — yalnızca hata ayıklama/yedek için anlamlı |
| Özel UDP + FEC | ★★★ | Elle | Çok yüksek |

**Not:** Faz 5'in ilk adımı olarak, WebRTC entegrasyonu tamamlanmadan önce uçtan uca hattı görmek için **geçici H.264/WebSocket prototipi** yapmak riski azaltır (atılacak kod).

### 6.3 Dosya aktarımı

| Seçenek | Not |
|---|---|
| **HTTPS + Range** ✅ | Kaldığı yerden devam, akış, işletim sisteminin TLS yığını |
| WebSocket parçaları | Kontrol kanalını tıkar |
| DataChannel | Ekranla bant genişliği paylaşır; Range mantığı elle |

---

## 7. Keşif ve Güvenlik

### 7.1 Keşif

| Seçenek | Not |
|---|---|
| **mDNS/DNS-SD** ✅ + elle ekleme | Standart; Windows, Android ve Flutter'da kütüphanesi var. VPN'de çalışmaz → elle |
| UDP yayını | Basit, ama standart dışı ve bazı ağlarda engellenir |
| Tailscale API | Tailscale'e bağımlılık; ADR-0004'ün "VPN şeffaf" ilkesine aykırı |

### 7.2 Kanal güvenliği

| Seçenek | Not |
|---|---|
| **Kendinden imzalı TLS + sertifika sabitleme + token** ✅ | CA gerekmez; ilk bağlantıda doğrulanan parmak izi sabitlenir |
| mTLS (karşılıklı sertifika) | Token yerine istemci sertifikası; daha güçlü, ama Flutter'da istemci sertifikası yönetimi zahmetli — ileride değerlendirilebilir |
| Noise protokolü | Modern ve hafif; WebSocket/HTTPS yerine özel çerçeveleme gerektirir |

### 7.3 Eşleştirme — önemli bulgu

Tasarımda iki eşleştirme yolu var:

- **QR (telefon PC'yi eşler):** QR, sertifika parmak izini içerdiği için **ortadaki adam (MITM) saldırısına karşı güvenli**.
- **Kodu elle girme (PC telefonu eşler):** Kumanda, sertifika parmak izini **önceden bilmiyor**. Aynı ağdaki kötü niyetli bir cihaz araya girerse, 6 haneli kod üzerinden basit bir doğrulama (ör. kodun HMAC'i) **çevrimdışı kaba kuvvetle** (10⁶ deneme, milisaniyeler) çözülebilir.

**Öneri:** Elle kod girişinde bir **PAKE** (parola ile doğrulanmış anahtar değişimi — örn. **SPAKE2** veya **CPace**) kullan. PAKE, kısa bir kodla bile çevrimdışı kaba kuvvete dayanıklıdır ve iki tarafın gördüğü TLS parmak izlerini kod ile bağlar. Go, Kotlin ve Dart için uyumlu uygulama seçimi Faz 1'de yapılır. Alternatif (daha basit): eşleştirme sonunda iki ekranda **kısa doğrulama kodu** (parmak izinden türetilen 6 karakter) gösterilip kullanıcıya "aynı mı?" diye sorulur. → **Karar: kısa doğrulama kodu (SAS) — [ADR-0017](../adr/0017-sas-pairing-for-manual-code-entry.md), 2026-12-11.**

---

## 8. Açık Konular (ADR adayları)

| # | Konu | Ne zaman | Seçenekler |
|---|---|---|---|
| 1 | Android "gelişmiş mod" (Shizuku/ADB ile onaysız ekran + tam giriş) | Faz 6 sonrası | Ekle / ekleme |
| 2 | Elle kod girişinde eşleştirme güvenliği | ✅ Karar: SAS (ADR-0017) | — |
| 3 | Flutter durum yönetimi | ✅ Karar: Riverpod (ADR-0018) | — |
| 4 | Windows yakalama/kodlama: FFmpeg alt süreci mi, native DXGI + Media Foundation mı | Faz 5 başı | Önce FFmpeg (öneri) |
| 5 | `flutter_webrtc` Windows'ta yazılım çözme maliyeti | Faz 6 ölçüm, Faz 8 öncesi karar | Kabul / native çözücü eklentisi |
| 6 | Yüksek bütünlüklü pencerelere giriş (UIPI) — `rc-session` yükseltilmiş mi çalışsın | Faz 5 | Yükseltilmiş yardımcı / kabul edilen sınırlama |

---

## 9. Sonuç

Seçilen yığın — **Go ajanı, Kotlin Android ajanı, Flutter kumanda, JSON/TLS WebSocket kontrol kanalı, WebRTC ekran** — kişisel, LAN + VPN odaklı bir uzaktan kontrol sistemi için iyi dengelenmiş bir yığın: her katmanda en olgun WebRTC çözümünü kullanıyor ve dağıtımı basit tutuyor. Kalan en büyük riskler (Android ekran onayı, elle eşleştirme güvenliği, Windows'ta video çözme maliyeti) yukarıdaki açık konularda, ilgili fazların başında karara bağlanmak üzere işaretlendi.
