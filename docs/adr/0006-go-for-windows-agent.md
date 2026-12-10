# ADR-0006: Windows ajanı Go ile

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-10
- **Karar veren:** Öneri → Kullanıcı (Go ile Rust karşılaştırıldıktan sonra Go'yu onayladı, 2026-12-11)

## Bağlam
Ajan küçük, bağımlılıksız, servis olarak çalışabilen bir exe olmalı ve olgun bir WebRTC kütüphanesi gerektiriyor.

## Karar
`windows-agent` Go ile yazılır. WebRTC: `pion/webrtc`. Windows API'leri `golang.org/x/sys/windows` ile. Ekran yakalama/kodlama yöntemi uygulayıcıya bırakılmıştır (önerilen başlangıç: FFmpeg `ddagrab` + donanım kodlayıcı alt süreç, sonra native).

## Değerlendirilen Alternatifler
- **C#/.NET:** Windows API'lerine erişim kolay, ama WebRTC kütüphaneleri daha az olgun; çalışma zamanı bağımlılığı.
- **Rust:** `windows-rs` ile Windows API erişimi (DXGI, Media Foundation, Core Audio) Go'dan belirgin şekilde güçlü. Ancak `webrtc-rs` daha az olgun (alternatif LiveKit libwebrtc bağlamaları ağır bir C++ bağımlılığı getirir); async/ownership öğrenme eğrisi ve derleme süreleri geliştirmeyi yavaşlatır. Projenin en riskli parçası WebRTC olduğu için Go seçildi; Windows COM API açığı FFmpeg veya küçük bir C eklentisiyle sınırlandırılır.

## Sonuçlar
- Olumlu: Tek statik exe; pion ile güçlü WebRTC; kolay çapraz derleme.
- Olumsuz: Düşük seviye Windows API'leri (DXGI, Core Audio) için syscall/cgo sarmalayıcıları gerekebilir.
