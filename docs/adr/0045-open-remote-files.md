# ADR-0045: Uzak dosyayı dokunarak açma

- **Durum:** Kabul
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (önbellek klasörü, 1 gün, fotoğraf/video uygulamada, diğerleri varsayılan uygulamada); ayrıntılar öneridir

## Bağlam
Dosyalar bölümünde dosyaya dokununca bir şey olmuyordu. Kullanıcı önce dosyanın inmeden açılmasını istedi, sonra tarifi netleştirdi: "tıkladığında dosya insin … bu dosyalar farklı klasöre insin ve işlem bitince belli bir günden sonra (mesela 1 gün) silinsin yani önbellek gibi olacak. … Genel olarak fotoğraf ve videolar uygulamada açılabilir diğer dosyalar telefondaki uygulamalardan açılsın."

## Karar
1. **Dokununca iner ve açılır.** Dosya İndirilenler'den ayrı bir önbelleğe iner: Windows'ta `%LOCALAPPDATA%\RemoteControl\view`, Android'de uygulamanın kendi önbelleğindeki `view`. İlerleme ve **İptal** görünür; yarım kalan silinir. Ajan ve protokol değişmez.
2. **Fotoğraf ve video uygulamanın içinde**, diğer bütün dosyalar cihazın varsayılan uygulamasında açılır. Uygulamanın gösteremediği fotoğraf ya da video biçimi de varsayılan uygulamaya gider.
3. **1 gün sonra silinir.** Süre son açılıştan sayılır; aynı dosya bu sürede yeniden inmez, cihazda değiştiyse yeniden iner. Temizlik uygulama açılınca ve açık kaldıkça saatte bir yapılır, yalnız uygulamanın bu klasörde kendi oluşturduğu alt klasörleri siler. Başka uygulamada açık olan dosya sonraki temizliğe kalır.
4. **Program açılmaz.** Çalıştırılabilir, betik, kurulum, kısayol ve makrolu Office türleri (`.exe`, `.ps1`, `.lnk`, `.apk`, `.xlsm` vb.) dokununca inmez ve açılmaz; yalnız **İndir** ile indirilebilir. Windows'ta önbellekteki dosya internetten gelmiş sayılır (`Zone.Identifier`), Office onu Korumalı Görünüm'de açar.
5. **Android** dosyayı `FileProvider` ile, yalnız okuma izniyle ve yalnız `view` klasöründen verir.
6. **Paketler:** `video_player` (Flutter ekibi), Windows için `video_player_win` (Media Foundation).

## Değerlendirilen Alternatifler
- **İndirmeden akışla açmak:** ilk taslaktı; kullanıcı önbelleği seçti.
- **Her türü uygulama içinde göstermek:** PDF ve Office için ek paket gerekir; kullanıcı kendi uygulamalarını istedi.
- **İzin listesi:** listede olmayan zararsız türler (ör. `.dwg`) açılmazdı.

## Sonuçlar
- Olumlu: İndirilenler dolmaz; bir gün içinde yeniden açmak beklemez.
- Olumsuz: büyük video tamamı inince başlar. Önbellekte yapılan değişiklik karşı cihaza yazılmaz ve silinir. Uygulama bir günden uzun kapalı kalırsa temizlik ilk açılışta yapılır.
- **Gerçek cihazda denenmedi:** videonun oynaması, varsayılan uygulamanın açılması.
- Etkilenen projeler: `rc_ui`, `desktop-app`, `mobile-app`.
