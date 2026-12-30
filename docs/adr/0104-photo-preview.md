# ADR-0104: Fotoğrafın önce küçük hali

- **Durum:** Kabul (7.2.1)
- **Tarih:** 2026-12-31
- **Karar veren:** Kullanıcı (önce küçük hali); yöntem öneri

## Bağlam
Dokunulan fotoğraf bütünüyle inene dek görünmüyordu ([ADR-0045](0045-open-remote-files.md)). Yavaş bağlantıda 5 MB'lık fotoğraf için uzun süre beklemek gerekiyordu.

## Karar
1. Ajan `GET /files/preview` ile fotoğrafı uzun kenarı 1280 noktaya küçültüp JPEG olarak verir. Asıl boyu başlıklarda gelir, böylece küçük hali tam yerine oturur.
2. Kumanda 256 KB'tan büyük fotoğrafta küçük halini ve aslını birlikte ister.
3. Aynı anda bir fotoğraf küçültülür, 60 milyon noktadan büyüğü açılmaz. Küçük hali saklanmaz.
4. Saydam resmin küçük hali verilmez, JPEG'de zemini yanlış görünürdü.
5. Yeni yetenek adı yok. Eski ajan 404 döner, kumanda eskisi gibi bekler.

## Değerlendirilen Alternatifler
- **Fotoğrafın içindeki EXIF küçük resmi:** 160 nokta, ekranda bulanık kalır.
- **Kumandanın yarım JPEG'i çizmesi:** çoğu fotoğraf yukarıdan aşağıya açılır, bütünü görünmez.

## Sonuçlar
- 12 milyon noktalık fotoğraf bilgisayarda yaklaşık 0,25 saniyede küçülür.
- **Sınır:** listelerde küçük resim yoktur, yalnız dokunulan fotoğraf için çıkarılır.
