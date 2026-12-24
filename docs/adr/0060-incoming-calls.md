# ADR-0060: Gelen arama

- **Durum:** Kabul
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (özellik); ayrıntılar öneridir

## Bağlam
Bildirim yansıtma ([ADR-0039](0039-notification-mirroring.md)) süren bildirimleri süzdüğü için gelen arama bilgisayarda görünmüyor. Kullanıcı arayanı görmek ve zili susturmak istiyor.

## Karar
1. **Arama, telefonun arama bildiriminden anlaşılır.** Rehber, arama kaydı ve telefon izni istenmez.
   - Android 12+ arama biçimi (`EXTRA_CALL_TYPE`) varsa türü kesindir: yalnız "gelen" çalar.
   - Yoksa `CATEGORY_CALL`, tam ekran isteği (izni reddedilmiş olsa da) ve süre sayacının olmaması birlikte aranır.
   - Çaldığı bilinen aramanın sadeleşen güncellemesi hâlâ çalıyor sayılır; süren görüşme biçimi, süre sayacı ya da telefonun ses kipi bitirir.
   - Bildirimi kalkan arama 1 sn beklenir (telefon uygulaması bildirimi yeniden kurabilir). Bitişi görülmeyen arama en çok 120 sn çalıyor sayılır.
2. **Ayrı anahtar:** telefonda **Gelen aramaları paylaş**; kapalı gelir, bildirim paylaşımından bağımsızdır. Android bildirim erişimi ikisi için ortaktır. Bildirimi kapatılmış uygulamaların ve gizli (`VISIBILITY_SECRET`) bildirimlerin araması da gitmez.
3. **Protokol** (§5.17): olaylar `call.incoming` ve `call.ended`, metotlar `call.subscribe` ve `call.silence`, yetenek `call.incoming`. Plana eklenen `call.subscribe`, olayları yalnız isteyene gönderir ve yeniden bağlanan kumandaya süren aramayı verir. Arayan günlüğe yazılmaz, diske saklanmaz.
4. **Susturma:** bildirim dinleyicisi sisteme "arama sesini kapat" der (`HINT_HOST_DISABLE_CALL_EFFECTS`) **ve** zil kipi normalse geçici olarak titreşime alınır; bunun için izin gerekmez. Sessiz kip kullanılmaz: Android onunla Rahatsız Etmeyin'i de açar ve bildirim erişimi arama sırasında geri alınırsa zil susuk kalır. Plan kipi yalnız sistem uymazsa değiştiriyordu; uyup uymadığı uygulamadan anlaşılamadığı için ikisi birlikte yapılır.
   - Son arama bitince eski kip geri gelir. Kip telefonda saklanır; süreç arada ölürse sonraki açılışta döner. Kullanıcı kipi arada kendi değiştirdiyse onunki kalır. Arama sırasında Rahatsız Etmeyin başladıysa ona dokunulmaz, kip o bitince döner.
   - Rahatsız Etmeyin zaten açıkken yalnız sisteme verilen istek işler; ona rağmen çalan bir arama susmayabilir, PC bunu anlayamaz.
   - Zil telefonun bütünü için susar: o sırada çalan ikinci arama da susturulmuş sayılır.
5. **PC'de** arama, açık sayfa ne olursa olsun pencerenin üstünde bir şeritte görünür; **Sustur** oradadır. Pencere önde değilse Windows uyarısı da çıkar; bu uyarı türü düğme gösteremediğinden tıklayınca pencere açılır. "Uyarıda içeriği gizle" açıksa uyarıda arayan yazmaz. Arama bitince ya da bağlantı kopunca ikisi de kalkar.
6. **PC'de ayrıca açmak gerekmez;** telefon başına kapatılabilir. PC paylaşımı var olan bir bağlantıda öğrenir (cihaz sayfası, pano, bildirimler) ve o telefona arka planda bağlı kalır. Paylaştığı bilinmeyen telefona yalnız bunun için bağlanmaz.
7. Yanıtlama, reddetme ve arama geçmişi yoktur. *(Yanıtlama ve reddetme 5.10.0'da eklendi: [ADR-0091](0091-answer-calls-from-pc.md).)*

## Değerlendirilen Alternatifler
- **Telefon durumu ve arama kaydı izinleri:** daha çok kişisel veriye erişir ve uygulama aramalarını görmez.
- **Varsayılan telefon uygulaması olmak:** `silenceRinger` için gerekir, kullanıcının telefon uygulamasını değiştirir.
- **Windows'un düğmeli bildirimi (WinRT toast):** Sustur'u uyarıya koyar; uygulama kimliği ve kısayol kaydı ister. Var olan uyarı yolu korunur.

## Sonuçlar
- Olumlu: yeni Android izni gerekmez; WhatsApp gibi uygulamaların aramaları da görünür.
- Olumsuz: bildirimin biçimi üreticiye bağlıdır. Sistem isteğe uymazsa telefon susturulunca titreşir. Windows, uyarıyı (arayanın adıyla) kendi bildirim geçmişinde tutabilir. Pano ve bildirim yansıtma kapalıysa PC, paylaşımı ancak telefonun sayfası bir kez açılınca öğrenir.
- İsmail cihazda denedi, sorunsuz dedi (2026-12-24).
- Etkilenen projeler: `mobile-app`, `agent-core`, `rc_core`, `rc_ui`, `desktop-app`, `protocol`.
