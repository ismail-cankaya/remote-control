# ADR-0051: Bildirime bilgisayardan yanıt

- **Durum:** Kabul
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (yanıt ve diğer düğmeler); ayrıntılar öneridir

## Bağlam
ADR-0039 yanıtı sonraya bırakmıştı: düğmeler uygulamadan uygulamaya değişir ve yanlış kişiye yanıt riski vardır.

## Karar
1. **Ayrı izin:** telefonda **Bilgisayardan yanıt ve düğmeler** anahtarı, varsayılan kapalı. Bildirimleri görmek yanıt verme hakkı vermez. Kapalıyken düğmeler bilgisayara hiç gitmez ve istek reddedilir.
2. **Uygulamanın kendi yanıt düğmesi kullanılır** (`RemoteInput`); mesajı WhatsApp gibi uygulama kendisi gönderir. Yanıt düğmesi olmayan bildirime yanıt verilemez.
3. **Yanlış kişiye gitmemesi için** kumanda, gördüğü bildirimin kimliğini, başlığını ve düğmenin adını gönderir. Biri değişmişse telefon göndermez, bilgisayarda yazılan metin durur.
4. Uygulama kilitliyken kullanılamaz dediği düğmeyi (`isAuthenticationRequired`) telefon kilitliyken çalıştırmaz.
5. **Diğer düğmeler** (1.10.1): "Okundu", "Arşivle" gibi düğmeler aynı izinle gider. Telefonda ekran açan düğmeler gönderilmez (Android 12 ve sonrası; öncesinde ayırt edilemez).
6. Yanıt metni günlüğe ve diske yazılmaz.

## Değerlendirilen Alternatifler
- **Bildirim paylaşımıyla birlikte açmak:** tek anahtar kolaydır; ama okumakla sizin adınıza yazmak aynı yetki değildir.
- **Windows uyarısının içinde yanıt:** `Shell_NotifyIcon` metin kutusu göstermez (ADR-0039).

## Sonuçlar
- Olumlu: telefonu ele almadan yanıt verilir; protokol sürümü değişmez, eski sürümler `actions` alanını yok sayar.
- Olumsuz: gönderilip gönderilmediğini uygulama bildirmez; "gönderildi" uygulamaya teslim edildi demektir.
- Etkilenen projeler: `mobile-app`, `rc_core`, `rc_ui`, `protocol`.
