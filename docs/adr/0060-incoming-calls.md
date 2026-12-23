# ADR-0060: Gelen arama

- **Durum:** Önerildi (sürümü yapılırken kesinleşir)
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (özellik); ayrıntılar öneridir

## Bağlam
Bildirim yansıtma sürekli bildirimleri süzdüğü için gelen arama bilgisayarda görünmüyor. Kullanıcı arayanı görmek ve zili susturmak istiyor.

## Karar
1. **Arama, telefonun arama bildiriminden anlaşılır** (`CATEGORY_CALL`, tam ekran isteği ya da gelen arama biçimi). Rehber, arama kaydı ve telefon izni istenmez.
2. **Ayrı anahtar:** "Gelen aramaları paylaş", kapalı gelir ve bildirim paylaşımından bağımsızdır.
3. `call.incoming` arayan adını ve uygulamayı taşır, `call.ended` bildirimi kaldırır. İçerik günlüğe yazılmaz, saklanmaz.
4. **Susturma** (`call.silence`) önce bildirim dinleyicisinin sisteme "arama sesini kapat" isteğidir (`HINT_HOST_DISABLE_CALL_EFFECTS`). Sistem uymazsa ve Rahatsız Etmeyin erişimi varsa zil kipi geçici değişir. Arama bitince eski durum geri gelir.
5. Yanıtlama ve reddetme yoktur.

## Değerlendirilen Alternatifler
- **Telefon durumu ve arama kaydı izinleri:** daha çok kişisel veriye erişir ve uygulama aramalarını görmez.
- **Varsayılan telefon uygulaması olmak:** `silenceRinger` için gerekir, kullanıcının telefon uygulamasını değiştirir.

## Sonuçlar
- Olumlu: yeni Android izni gerekmez; WhatsApp gibi uygulamaların aramaları da görünür.
- Olumsuz: bildirimin biçimi üreticiye bağlıdır; susturma isteğini sistem yok sayabilir. Gerçek aramayla denenmelidir.
- Etkilenen projeler: `mobile-app`, `agent-core`, `rc_core`, `rc_ui`, `desktop-app`, `protocol`.
