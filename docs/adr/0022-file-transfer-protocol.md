# ADR-0022: Dosya işlemleri ve devam ettirilebilir aktarım sözleşmesi

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-16
- **Karar veren:** Öneri (kullanıcı kabul etti, 2026-12-16)

## Bağlam
Faz 3 telefondan PC dosyalarında gezinme, indirme/yükleme (≥ 2 GB, kesilirse kaldığı yerden), silme, yeniden adlandırma ve klasör oluşturmayı getirir. [ADR-0009](0009-tls-websocket-json-control-protocol.md) çerçeveyi belirledi: komutlar `wss://…/ws` üzerinde `fs.*`, akış `https://…/files/…` (Range, `Authorization: Bearer`). Açık kalanlar: yolun nasıl taşındığı, yüklemenin nasıl devam ettirileceği, çakışma ve kimlik doğrulama ayrıntıları. Faz 4'te Android ajanı **aynı sözleşmeyi** uygulayacak; bu yüzden Windows'a özgü olmamalı.

## Karar
- **Komutlar (`/ws`, yalnız eşleşmiş bağlantı):** `fs.roots {}` → sürücüler ve kısayollar (Masaüstü, Belgeler, İndirilenler; [ADR-0023](0023-file-system-access-scope.md)); `fs.list { path }` → `{ entries: [ { name, type: file|dir|link, size, modified, hidden, readOnly } ] }` (sıralama kumandada); `fs.stat { path }`; `fs.mkdir { path }`; `fs.rename { path, newName }` (yalnız aynı klasörde ad değişimi; taşıma v1'de yok); `fs.delete { paths: [..], permanent: bool }`.
- **Yol biçimi:** Ajanın yerel mutlak yolu, UTF-8 dize (`C:\Users\…`; Android'de `/storage/emulated/0/…`). Kumanda yolu kendisi kurmaz; `fs.roots`/`fs.list`'ten gelen yolları ve `name`'i birleştirmek için yanıttaki `separator` alanını kullanır. Ajan her yolu normalleştirir; göreli yol, `..` bileşeni, `\\?\` / UNC öneki → `invalid_params`.
- **İndirme:** `GET /files/download?path=<yüzde kodlu>`; `Range: bytes=N-` → `206`; `ETag` = boyut + değişiklik zamanı özeti; devam ederken kumanda `If-Range` gönderir — dosya değişmişse ajan `200` ile baştan verir, kumanda yarım dosyayı atar. Klasör indirme v1'de yok.
- **Yükleme (devam ettirilebilir):** `PUT /files/upload?path=<hedef>&size=<toplam>&overwrite=<bool>` gövde = baştan veya `Content-Range: bytes S-E/T` ile kalan kısım. Ajan hedefin yanında gizli `<ad>.rcpart` dosyasına yazar; `HEAD /files/upload?path=…` → `Upload-Offset: <alınan bayt>`. Son bayt gelince boyut doğrulanır ve `.rcpart` hedefe atomik taşınır. Hedef varsa ve `overwrite=false` → `409` (arayüz "Üzerine yazılsın mı?" sorar). 24 saattir dokunulmayan `.rcpart` dosyaları ajan başlarken ve günde bir silinir.
- **Kimlik doğrulama:** Kontrol kanalındaki eşleştirme token'ı `Authorization: Bearer` ile; her istekte `PairedStore.FindByToken` (iptal edilen cihaz hemen reddedilir → `401`). TLS ve parmak izi sabitlemesi kontrol kanalıyla aynı. Aynı istemciden en fazla **4** eşzamanlı aktarım (fazlası `429`).
- **Hata eşlemesi:** WebSocket'te protokol hata kodları (`invalid_params`, `permission_denied`, `not_found` yeni, `conflict` yeni, `unavailable`); HTTP'de `400/401/403/404/409/416/429/500` ve gövdede aynı `{ code, message }`.
- **Bütünlük:** TLS kanal bütünlüğünü sağlar; aktarım sonunda boyut denetlenir. Uçtan uca özet (SHA-256) v1'de yok.

## Değerlendirilen Alternatifler
- **Aktarımı WebSocket ikili çerçeveleriyle yapmak:** Tek bağlantı, ama kontrol mesajlarını bloklar, akış/geri basınç ve devam ettirme elle yazılır; HTTP Range bunları hazır verir.
- **Yolu URL yolunda taşımak (`/files/C:/Users/...`):** `:` ve `\` kodlaması platformlar arasında kırılgan; sorgu parametresi tek kuralla kodlanır.
- **tus protokolü:** Devam ettirilebilir yükleme için standart, ama ek bağımlılık ve kişisel kullanım için fazla kapsamlı; yukarıdaki `HEAD` + `Content-Range` onun küçük bir alt kümesi.
- **Aktarım başına kısa ömürlü bilet (`fs.ticket`):** Token'ın HTTP başlığında dolaşmasını önler, ama TLS + sabitleme altında ek güvenlik getirmez; bir tur ve süre yönetimi ekler.

## Sonuçlar
- Olumlu: Büyük dosyalar kesintiden sonra devam eder; Android ajanı aynı sözleşmeyi uygular, `rc_core` tek aktarım istemcisi yazar.
- Olumsuz / maliyet: Yarım `.rcpart` dosyaları kullanıcının klasöründe geçici olarak görünür (gizli öznitelikli); klasör indirme ve taşıma sonraya kalır.
- Etkilenen projeler: `protocol`, `windows-agent`, `packages/rc_core`, `packages/rc_ui`, `mobile-app` (Faz 4'te ajan tarafı).
