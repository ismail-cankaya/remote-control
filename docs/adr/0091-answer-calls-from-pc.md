# ADR-0091: Aramayı bilgisayardan yanıtlama ve reddetme

- **Durum:** Kabul
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (özellik); ayrıntılar öneri

## Bağlam
[ADR-0060](0060-incoming-calls.md) §7 yanıtlama ve reddetmeyi dışarıda bırakmıştı. Kullanıcı ikisini de istedi. Android'de aramayı uzaktan yönetmenin iki yolu var: arama bildiriminin kendi düğmeleri ve `ANSWER_PHONE_CALLS` izniyle sistemin arama hizmeti.

## Karar
1. **Önce bildirimin düğmesi:** Android 12+ arama biçimindeki yanıtla ve reddet işlemleri. İzin istemez, WhatsApp gibi uygulamalarda da çalışır.
2. **Yoksa arama hizmeti:** yalnız varsayılan telefon uygulamasının aramasında ve `ANSWER_PHONE_CALLS` verilmişse. İzin, anahtar açılınca istenir; reddedilirse birinci yol kalır.
3. **Ayrı anahtar:** telefonda **Bilgisayardan yanıtlama**; kapalı gelir, yalnız **Gelen aramaları paylaş** açıkken görünür.
4. **Protokol:** `Arama`ya isteğe bağlı `actions` alanı, `call.answer` ve `call.decline`. Bilgisayar yalnız telefonun bildirdiği düğmeyi gösterir; eski telefon ve eski bilgisayar değişmeden çalışır.
5. **Ses telefondadır.** Android başka uygulamaya görüşme sesini vermez; bilgisayar kulaklık yerine geçmez.
6. Sonuç, bildirimin değişmesinden anlaşılır (`call.ended`). Süren görüşmeyi kapatma, bekletme ve arama başlatma yoktur.

## Değerlendirilen Alternatifler
- **Yalnız arama hizmeti:** uygulama aramalarında çalışmaz, izni zorunlu kılar.
- **Düğmeyi adından bulmak ("Yanıtla"):** telefonun diline ve üreticiye göre değişir; yanlış düğmeye basabilir.
- **Bluetooth kulaklık (HFP) olmak:** sesi bilgisayara taşırdı; Windows'ta ayrı bir sürücü ve eşleştirme ister.

## Sonuçlar
- ADR-0060 §7'nin yanıtlama ve reddetme bölümü değişir; arama geçmişi yine yoktur.
- İki yol da olmayan telefonda düğmeler görünmez, yalnız **Sustur** kalır.
- Aynı anda iki arama varken arama hizmeti hangisinin yanıtlanacağını seçtirmez; bildirim düğmesi seçtirir.
- Etkilenen projeler: `mobile-app`, `agent-core`, `rc_core`, `rc_ui`, `protocol`.
