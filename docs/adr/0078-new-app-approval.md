# ADR-0078: Yeni uygulama onayı

- **Durum:** Kabul (5.6.9)
- **Tarih:** 2026-12-24
- **Karar veren:** Öneri (plan onaylı)

## Bağlam
Yalnız izinliler (ADR-0077) büyük çocuk için dar, yalnız engelliler yeni kurulan oyuna karşı açıktır. Aradaki durum: bugünküler açılsın, sonradan geleni ebeveyn onaylasın.

## Karar
1. Listede olmayan uygulamalar için üçüncü durum: `approve`. Seçildiği anda yüklü olan (Başlat menüsü, Steam, Epic) ve daha önce kullanılmış uygulamalar bilinenlere yazılır ve açılır. Kalanı kapalıdır, ADR-0077'deki gibi karartılır.
2. Uygulama listesi okunamıyorsa durum **seçilmez**: boş listeyle bütün uygulamalar kapanırdı.
3. Kararan ekranda **İzin iste** düğmesi vardır. İstek kendiliğinden gitmez, çocuk basar. Yalnız izinliler durumunda da istenebilir. Ebeveynin engellediği uygulama için istenemez.
4. İstek telefona ek süre isteğinin bildirimiyle (`ask`, `what: "app"`) gelir. Yanıt Yönetici Modu ister: izin izinlilere, ret engellilere yazar.
5. İstekler veritabanındadır, yanıtlanana kadar kalır. Hesap başına en çok 20.

## Değerlendirilen Alternatifler
- **Kurulumu engellemek:** standart hesap kendi klasörüne program koyabilir; kurulum değil açılış denetlenir.
- **Her yeni programı kendiliğinden bildirmek:** kurulum araçları ve güncelleyiciler çok bildirim üretirdi.

## Sonuçlar
- Olumlu: listeyi elle kurmadan yeni oyunlar onaya düşer.
- **Sınır:** yüklü uygulama listesi o an oturumu açık olan hesaptan okunur. Yalnız çocuğun hesabına kurulu ve hiç kullanılmamış bir uygulama, ebeveynin oturumundayken seçilirse sonradan izin isteyebilir.
- **Sınır:** Başlat menüsünde ve oyun kitaplıklarında olmayan taşınabilir program, daha önce kullanılmadıysa izin ister.
- **Sınır:** tarayıcı oyunları kapsam dışıdır.
- Etkilenen projeler: `windows-agent`, `mobile-app`, `rc_core`, `rc_ui`, `protocol`.
