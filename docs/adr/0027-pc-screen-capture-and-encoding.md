# ADR-0027: PC ekran yakalama, kodlama ve WebRTC'nin yeri

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-17
- **Karar veren:** Kullanıcı (2026-12-17: FFmpeg ile başlanır, WebRTC serviste; gerekirse sonradan düzenlenir)

## Bağlam
Faz 5 kabul ölçütü: `rc-session` ekranı yakalar, H.264'e kodlar (donanım, yazılım yedeği) ve WebRTC ile gönderir; sinyalleşme servis üzerinden ([ADR-0010](0010-webrtc-for-screen-and-input.md)). Hedef LAN'da ~30 fps ve < 150 ms gecikme. Raporun açık konusu §8/4: yakalama ve kodlama FFmpeg alt süreciyle mi, native (DXGI Desktop Duplication + Media Foundation) mi yapılsın.

Kısıtlar:
- Ajan Go ile yazılıyor ([ADR-0006](0006-go-for-windows-agent.md)). Go'da DXGI ve Media Foundation COM arayüzleri için olgun bir kütüphane yok; her şey `syscall` ile elle yazılmalı.
- Donanım kodlayıcılar çeşitli: NVIDIA NVENC, Intel QSV, AMD AMF. Hiçbiri yoksa yazılım yedeği gerekir.
- [ADR-0005](0005-windows-agent-service-and-session-helper.md): `rc-session` ağa doğrudan açılmaz; servisle yalnız named pipe üzerinden konuşur.

## Karar
1. **Yakalama ve kodlama: FFmpeg alt süreci** (önce bu; native sonra ölçüme göre).
   - `rc-session` yayın başında `ffmpeg.exe`'yi başlatır:
     - yakalama `ddagrab` (DXGI Desktop Duplication, GPU'da; monitör `output_idx` ile seçilir);
     - kodlayıcı sırası `h264_nvenc` → `h264_qsv` → `h264_amf` → `h264_mf`. `h264_mf` Windows'un kendi Media Foundation kodlayıcısıdır; donanım yoksa yazılım MFT'sine düşer, bu yüzden ayrı bir yazılım kodlayıcı (libx264) gerekmez.
   - Düşük gecikme ayarları: B-kare yok, kısa GOP (2 sn) ve istekte anahtar kare, sabit kare hızı, kaliteye göre bit hızı (Düşük 2 / Orta 4 / Yüksek 8 Mbit/sn).
   - Çıktı stdout'a Annex-B H.264 olarak yazılır. Kodlayıcı açılamazsa sıradaki denenir ve seçilen kodlayıcı yetenek olarak raporlanır.
   - FFmpeg **LGPL** derlemesi kullanılır (NVENC/QSV/AMF/MF içerir, GPL bileşen yok). Sürümü ve SHA-256'sı `windows-agent/scripts/build.ps1`'de sabitlenir; `bin/` altına indirilir, depoya girmez.
2. **WebRTC servis tarafında (`rc-service`, pion/webrtc v4).**
   - `rc-session` kodlanmış akışı mevcut named pipe yanında açılan ayrı bir **medya pipe'ı** ile servise gönderir. Yaklaşık 1 MB/sn olduğu için yük önemsiz.
   - Servis akışı `h264reader` ile NAL birimlerine böler ve `TrackLocalStaticSample`'a yazar.
   - Gelen DataChannel giriş olayları servisten pipe ile `rc-session`'a gider; `SendInput` orada çalışır.
   - Böylece ADR-0005 bozulmaz: ağ (TCP 47800 + WebRTC UDP) yalnız servistedir, güvenlik duvarı kuralı yalnız `rc-service.exe` içindir.
3. **Sinyalleşme kontrol kanalında (`screen.*`).**
   - Metotlar: `screen.monitors`, `screen.start {monitor, quality}` → SDP offer, `screen.answer`, `screen.candidate` (her iki yönde olay), `screen.stop`, `screen.keyframe`.
   - DTLS parmak izi zaten kimliği doğrulanmış TLS kanalından geldiği için ayrıca doğrulama gerekmez.
   - ICE yalnız yerel adaylarla çalışır (STUN/TURN yok, [ADR-0004](0004-lan-and-vpn-only-networking.md)).
   - Aynı anda en fazla bir yayın vardır; ikinci istek `unavailable` alır.
4. **Giriş DataChannel'ı** (`input`, sıralı ve güvenilir): JSON olaylar.
   - Normalize (0–1) fare konumu, tuş ve tekerlek, klavye (`key` + `code`, metin için `text`).
   - Biçim `protocol/README.md`'de tanımlanır ve test vektörleriyle sabitlenir.
5. **Ölçüm:** kumanda istatistiklerden (`getStats`) fps ve gecikmeyi gösterir. Kabul ölçütündeki değerler faz sonunda not edilir; native yola geçiş kararı bu ölçüme göre verilir.

## Değerlendirilen Alternatifler
- **Native (DXGI + Media Foundation, Go `syscall`):**
  - Gecikme ve kontrol açısından en iyisi; masaüstü değişimini (UAC, kilit ekranı) kesintisiz yönetebilir.
  - Ama binlerce satır COM kodu gerektirir ve her GPU üreticisinin farklı davranışını ayrıca ele almak gerekir.
  - Faz 5'i büyük ölçüde uzatır. FFmpeg ölçümü yetmezse sonraki fazda yeniden değerlendirilir.
- **WebRTC `rc-session`'da:**
  - Pipe aktarımı olmazdı.
  - Ama yardımcı ağa açılır (ADR-0005'e aykırı), ikinci bir güvenlik duvarı kuralı gerekir ve yardımcı her oturum değişiminde ağ durumunu yeniden kurar.
- **GPL FFmpeg + libx264:** daha iyi yazılım kodlaması sağlar ama GPL bağlar; `h264_mf` yazılım yedeği yeterli görüldü.
- **gdigrab:** her GPU'da çalışır ama CPU'da kopyalar; 1080p'de 30 fps'i tutturmak zordur. Yalnız `ddagrab` açılamazsa yedek olarak düşünülür (ölçümle). **2026-12-23 (1.15.3), kullanıcı kararı:** yedek eklendi. `ddagrab` üst üste üç kez reddedilince devreye girer; 30 saniyede bir `ddagrab` denenir ve düzelince ona dönülür. Redlerin bulunan nedeni uyuyan ekrandır, bu yüzden her redde önce ekran uyandırılır.

## Sonuçlar
- Olumlu:
  - Hızlı ilerleme.
  - Donanım kodlayıcı çeşitliliği FFmpeg'e devredilir.
  - Ağ ve güvenlik sınırı tek süreçte kalır.
- Olumsuz / maliyet:
  - Yaklaşık 100 MB'lık `ffmpeg.exe` dağıtıma girer (Faz 7 paketlemesi).
  - Masaüstü değişiminde (UAC, kilit) FFmpeg yeniden başlar; kısa bir donma olur (bkz. [ADR-0028](0028-secure-desktop-and-uipi.md)).
  - Alt süreç yönetimi gerekir: çökme, kapanış, stderr günlüğü.
- Etkilenen projeler:
  - `windows-agent`: `rc-session` FFmpeg yönetimi ve `SendInput`; `rc-service` pion, `screen.*`, medya pipe'ı; `build.ps1`.
  - `protocol`: `screen.*`, giriş olayları, yetenekler `screen.view` / `screen.control`.
  - `packages/rc_core`: sinyalleşme istemcisi.
  - `packages/rc_ui`: ekran görünümü, giriş eşleme.
  - `mobile-app`: `flutter_webrtc`.
