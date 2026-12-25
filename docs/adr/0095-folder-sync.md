# ADR-0095: Klasör eşitleme

- **Durum:** Kabul
- **Tarih:** 2026-12-25
- **Karar veren:** Kullanıcı (özellik; çakışma ve silme veri kaybettirmesin); ayrıntılar öneri

## Bağlam
Telefon ile bilgisayar arasında yalnız fotoğraf yedeği var ve o tek yönlü (ADR-0049). İstenen: seçilen bir klasör iki cihazda hep aynı kalsın. İki yönlü eşitlemenin asıl tehlikesi, bir yandaki hatanın (yanlış silme, takılı olmayan disk, yarım liste) öteki yanı da bozmasıdır.

## Karar
1. **Üç yönlü karşılaştırma.** Telefon, son eşitlemede iki yandaki dosyaların boyunu ve zamanını saklar. Dosya ancak o kayıtta varsa, bir yandan kaybolmuşsa ve öteki yanda hiç değişmemişse "silinmiş" sayılır. Kayıt yoksa ya da bozuksa hiçbir şey silinmez, iki yan birleştirilir.
2. **Hiçbir dosya kalıcı silinmez ya da ezilmez.** Silinenler ve değişen dosyaların eski hâli, klasörün içindeki `Silinenler (Remote Control)\<gün>` klasörüne taşınır; 30 gün sonra temizlenir. Adı görünürdür: kullanıcı dosyasını kendisi bulabilir.
3. **Çakışma:** iki yanda da değişen dosyanın içeriği aynıysa (SHA-256) benimsenir. Farklıysa bilgisayardaki adını korur, telefondaki `ad (telefondaki, tarih saat).uzantı` adıyla iki yanda da durur. Değişiklik silmeyi yener.
4. **Durup sorma:** tek seferde 10'dan çok dosya ve kayıttakilerin yarısından çoğu silinecekse ya da bir yan tamamen boşalmışsa eşitleme durur. Kullanıcı **Geri kopyala** ya da **Karşıda da çöpe taşı** der. Klasörün kendisi yoksa ya da bir alt klasör okunamıyorsa hiçbir şey yapılmaz; kök klasör kendiliğinden yeniden açılmaz.
5. **Son anda denetim:** her taşıma ve yazma, dosyanın listelendiği hâlinde olmasını koşul koşar (boy ve zaman). Arada değişen dosyaya dokunulmaz, sonraki eşitlemeye kalır.
6. **Yürüten telefondur** (Kotlin, `agent-core/sync`): uygulama kapalıyken de çalışır. Bilgisayarda yalnız dört uç vardır: `GET`/`DELETE /files/sync`, `GET /files/sync/hash` ve `/files/upload`'a `root`+`rel` (protokol §9). Yetenek adı `sync.folder`. Aynı eşleştirme token'ı, parmak izine sabitlenmiş TLS, dosya erişim sınırları (ADR-0023) ve sıkı mod geçerlidir.
7. **Ne zaman:** **Şimdi eşitle** her ağdan çalışır (mobil veride sorar). **Ev ağında kendiliğinden** varsayılan kapalıdır ve fotoğraf yedeğinin ev ağı kuralını kullanır: telefonda bir dosya değişince, uygulama açıkken dakikada bir, kapalıyken 15 dakikada bir.
8. **Sınırlar:** en çok 50.000 dosya. Boş klasörler, sembolik bağlar, `desktop.ini`, `Thumbs.db`, `~$…` kilitleri geçmez. Windows'ta olamayacak adlar atlanır ve sayısı yazılır. Sürücünün kökü, telefonun bütün deposu ve aynı bilgisayarla iç içe iki klasör seçilemez.

## Değerlendirilen Alternatifler
- **Yalnız zamana bakıp yeniyi seçmek:** iki yanda da değişen dosyada birini sessizce kaybeder.
- **Syncthing gibi hazır bir araç:** ikinci bir eşleştirme, ikinci bir açık kapı ve arka plan hizmeti ister.
- **Silmeleri hiç aktarmamak:** klasörler aynı kalmaz.
- **Windows Geri Dönüşüm Kutusu:** oturum açık değilken çalışmaz, telefonda karşılığı yok.

## Sonuçlar
- Olumlu: her adım geri alınabilir; yarıda kesilen eşitleme sonraki çalışmada kaldığı yerden sürer.
- Olumsuz: çöp 30 gün yer kaplar. Bilgisayardaki değişiklik uygulama kapalıyken 15 dakikaya kadar gecikebilir; Android pil tasarrufunda daha da geciktirebilir. İki telefon ya da iki bilgisayar arasında eşitleme yok.
- Etkilenen projeler: `windows-agent`, `mobile-app`, `rc_ui`, `rc_core`, `protocol`.
