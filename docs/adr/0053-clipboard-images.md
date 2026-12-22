# ADR-0053: Panoda görsel

- **Durum:** Kabul
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (özellik ve sıra: önce bilgisayardan telefona); ayrıntılar öneridir
- **Dayandığı:** ADR-0038, ADR-0043

## Bağlam
Pano yalnız düz metin taşıyor. Ekran alıntısı gibi görseller için dosya göndermek gerekiyor.

## Karar
1. **Ayrı anahtar, başta kapalı.** Cihaz başına **Pano** kutusunda görsel anahtarı durur. Görsel, metinden çok daha fazla veri ve daha özel içerik olabilir.
2. **Metin varsa görsel sayılmaz.** Word ve Excel ikisini birden koyar; bugünkü davranış değişmez.
3. **Biçim:** Windows panosundaki `PNG`, yoksa `CF_DIB` (24 ve 32 bit) PNG'ye çevrilerek gider. Çevirme pano bırakıldıktan sonra yapılır. Sınır 16 MiB ve 8K çözünürlüktür.
4. **Taşıma:** var olan WebSocket üzerinden 512 KiB'lık parçalar (`clipboard.image`, `clipboard.setImage`). Yeni uç nokta ve yeni kimlik doğrulama yoktur. Bir kopyalama yardımcıda bir kez okunur; araya yenisi girerse `changed` döner.
5. **Haber:** `clipboard.changed` olayına `kind: "text" | "image"` eklenir. Eski kumanda görseli metin sanıp sorar, boş yanıt alır; panosu değişmez.
6. **İki yol:** telefondaki uygulama PC'den ister; masaüstü uygulaması kendi panosunu okuyup telefona yollar (telefon arka plandayken). İkisi aynı görseli getirirse ikincisi yazılmaz.
7. **Telefonda** görsel önbelleğe yazılır, panoya adresi konur. Yalnız son görsel saklanır; okuma iznini yapıştıran uygulamaya Android verir.
8. **Yetki:** var olan **Pano paylaşımı** izni görseli de keser. Gizli işaretli içerik aktarılmaz.
9. **Telefondan bilgisayara** (1.12.1): Android'in kuralı metindekiyle aynıdır; görsel ancak uygulama öndeyken okunur. PNG olduğu gibi, öbür türler JPEG olarak gider; bilgisayarda panoya `CF_DIB` (PNG ise ayrıca `PNG`) yazılır, fotoğrafın konum gibi ek bilgileri taşınmaz. Bir PC'nin masaüstü uygulaması kendi görselini öteki PC'ye de aynı yolla gönderir.

## Değerlendirilen Alternatifler
- **Yönetim kanalından okumak:** masaüstü uygulamasına C++ kodu gerekmezdi; ama aynı PC'deki başka Windows kullanıcısının uygulaması da içeriği görebilirdi (ADR-0043).
- **HTTPS uç noktası:** base64 yükü olmazdı; ama bu boyda kazancı küçük, yüzeyi büyüktür.

## Sonuçlar
- Olumlu: ekran alıntısı telefonda doğrudan yapıştırılır.
- Olumsuz: bir bilgisayardan ötekinin masaüstü uygulamasına görsel çekilmez. Bazı Android uygulamaları panodan görsel yapıştırmayı desteklemez.
- Etkilenen projeler: hepsi.
