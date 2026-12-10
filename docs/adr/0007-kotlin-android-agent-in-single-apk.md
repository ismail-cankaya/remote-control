# ADR-0007: Android ajanı Kotlin, kumandayla tek APK

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-10
- **Karar veren:** Öneri

## Bağlam
Android'de ekran yakalama (MediaProjection), giriş (AccessibilityService) ve foreground service native API'ler gerektirir.

## Karar
Ajan Kotlin ile `mobile-app/android/` içinde yazılır; Flutter kumanda ile aynı APK'dadır, platform kanallarıyla konuşur. Ajan foreground service olarak Flutter arayüzünden bağımsız çalışır. minSdk 29. Root yok. WebRTC: Google libwebrtc Android derlemesi.

## Sonuçlar
- Olumlu: Tek kurulum; telefon hem kontrol eden hem kontrol edilen.
- Olumsuz: Android 14+ ekran kaydı onayı ve üreticiye özel arka plan kısıtları (bkz. ADR-0013, ADR-0014).
