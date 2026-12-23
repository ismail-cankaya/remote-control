# ADR-0057: Dosya arama ve klasör indirme

- **Durum:** Önerildi (sürümü yapılırken kesinleşir)
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (özellik); ayrıntılar öneridir

## Bağlam
Dosyalar bölümünde bir dosyayı bulmak için klasör klasör gezmek, bir klasörü almak için dosyaları tek tek indirmek gerekiyor.

## Karar
1. **Arama ajanda yürür ve parça parça okunur.** `fs.search` aramayı başlatıp kimlik döner; `fs.searchNext` yeni sonuçları, en çok 1 saniye bekleyerek verir; `fs.searchCancel` durdurur. Tek bir uzun istek 10 saniyelik yanıt sınırına takılırdı.
2. **Sınırlar:** bağlantı başına bir arama (yenisi eskisini durdurur), 1000 sonuç, 15 saniye okunmayan arama kendiliğinden durur, bağlantı kapanınca biter.
3. **Eşleşme** yalnız addadır: boşlukla ayrılan her sözcük adda geçmelidir; büyük/küçük harf ve `ı/i`, `İ/I` ayrımı yoktur.
4. **Yol denetimi `fs.list` ile aynıdır:** yasak klasörlere ve bağların içine girilmez, okunamayan klasör atlanır. Aranan sözcük günlüğe yazılmaz.
5. **Klasör indirmeyi kumanda yürütür:** ağacı var olan `fs.list` ile çıkarır, dosyaları sırayla indirir. Protokol değişmez, eski ajanla da çalışır.
6. Klasör, Aktarımlar'da tek satırdır. Kesilince biten dosyalar yeniden inmez; alınamayan dosyalar atlanır, sonda sayısı gösterilir ve yeniden denenebilir.
7. **Adlar denetlenir:** hedef sistemde geçersiz ad düzeltilir, hiçbir dosya hedef klasörün dışına yazılamaz.

## Değerlendirilen Alternatifler
- **Windows Arama dizini:** dizine alınmayan klasörleri bulmaz, hizmet kapalı olabilir, Android'de karşılığı yoktur.
- **ZIP akışı:** kesilince baştan başlar, telefonda ayrıca açmak gerekir, eski ajanla çalışmaz.
- **Her dosyayı ayrı aktarım yapmak:** binlerce satırlık liste kullanılamaz.

## Sonuçlar
- Olumlu: yeni izin gerekmez; klasör indirme eski sürümlü cihazlarla da çalışır.
- Olumsuz: bütün diskte arama uzun sürebilir; çok sayıda küçük dosya ZIP'e göre yavaş iner; Android'de boş klasör oluşturulmaz.
- Etkilenen projeler: `windows-agent`, `agent-core`, `rc_core`, `rc_ui`, `mobile-app`, `desktop-app`, `protocol`.
