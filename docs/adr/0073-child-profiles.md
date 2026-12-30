# ADR-0073: Çocuk profilleri ve önerilen ayarlar

- **Durum:** Kabul (5.6.4); arayüzdeki adı 7.0.0'da **Denetlediklerim** oldu ([ADR-0101](0101-supervised-people.md))
- **Tarih:** 2026-12-24
- **Karar veren:** Öneri (plan onaylı); çocukların yaşı ve sayısı kullanıcıdan gelince önerilen değerler gözden geçirilir

## Bağlam
Süre ve sınır Windows hesabına bağlıydı. Aynı hesabı kullanan iki kardeşin süresi birbirinden düşüyordu. Ebeveyn, her çocuk için süre ve saatleri baştan düşünmek zorundaydı.

## Karar
1. **Çocuk profili**, Windows hesabı olmayan bir hesaptır (`child:<n>`): kendi süresi, sınırları, istisnaları ve kullanım kaydı vardır. En çok 10 profil.
2. Windows hesabı bir profile **bağlanır**; o hesapta geçen süre profile yazılır, yalnız profilin sınırları uygulanır. İki hesap aynı profile bağlanabilir; süre ortaktır.
3. **Profili ebeveyn seçer.** Bağlamak Yönetici Modu ister. "Şimdi çocuk kullanıyor" kapalıyken açan kişi çocuğu seçer (açık bırakmaktan iyidir, süreyi yalnız azaltır); açıkken başka çocuğa geçmek Yönetici Modu ister. Böylece kardeşinin adını seçerek süre kazanılamaz. *(6.6.3)* Hesap bir profile bağlıysa açarken sorulmaz, bağlı çocuk kullanılır; tepsi menüsü de sayfayı açmaz.
4. Profilde yalnız uyarı ve karartma vardır (ADR-0070'teki ortak hesapla aynı). Ortak hesapta ya da ebeveyn şifresi konduysa ekran şifreyle açılır.
5. Bir hesabı profile bağlamak ona sınır koymak gibidir: başka sınırsız yönetici yoksa önce ortak hesap yapılır; kimse dışarıda kalmaz.
6. **Yaş aralığı** (2-4, 5-7, 8-12, 13-17) isteğe bağlıdır ve yalnız önerilen ayarları seçer; sınır koymaz. Doğum tarihi istenmez.
7. **Önerilen ayarlar** uygulamadadır, gösterilip onaylanmadan yazılmaz ve sonra değiştirilir:

| Yaş | Hafta içi | Hafta sonu | Saatler (cuma ve cumartesi bitişi) |
|---|---|---|---|
| 2-4 | 30 dk | 1 sa | 09:00 – 18:30 |
| 5-7 | 1 sa | 1 sa 30 dk | 08:00 – 19:30 (20:00) |
| 8-12 | 1 sa 30 dk | 2 sa | 08:00 – 20:30 (21:30) |
| 13-17 | 2 sa | 3 sa | 08:00 – 21:30 (22:30) |

2-4 yaş için üst sınır Dünya Sağlık Örgütü'nün "günde en çok 1 saat" önerisidir. Bitiş saatleri, CDC'nin uyku süreleri ve yatmadan en az 30 dakika önce cihazı kapatma önerisine göre seçildi. Öteki süreler bu projenin başlangıç önerisidir, resmî sınır değildir; ekranda da böyle yazar.

## Değerlendirilen Alternatifler
- **Yalnız ayrı Windows hesabı:** en sağlamı ve rehberde önerilen budur, ama küçük çocukta hesap değiştirmek zahmetlidir.
- **Çocuğun kendi adını seçmesi ya da PIN'i:** kardeşinin adını seçmek ya da PIN'ini öğrenmek kolaydır.
- **Önerilen ayarları kendiliğinden uygulamak:** ebeveynin kararını alırdı.

## Sonuçlar
- Olumlu: kardeşlerin süresi karışmaz.
- **Sınır:** telefondaki **Çocuk kullanıyor** karosu ve `profile` göndermeyen eski uygulama son seçilen çocuğu kullanır.
- **Sınır:** ebeveyn yanlış çocuğu seçerse süre ona yazılır; bilgisayar kimin oturduğunu bilemez.
- Eski uygulama profili bir hesap gibi gösterir; sınırı ve isteği çalışır.
- Etkilenen projeler: `windows-agent`, `rc_core`, `rc_ui`, `protocol`.
