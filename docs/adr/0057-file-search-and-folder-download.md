# ADR-0057: Dosya arama ve klasör indirme

- **Durum:** Kabul
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (özellik ve 2.0 kapsamı); ayrıntılar öneridir

## Bağlam
Dosyalar bölümünde yalnız klasör klasör gezilebiliyor, klasör indirilemiyordu ([ADR-0022](0022-file-transfer-protocol.md) bunu v1 dışında bırakmıştı). 2.0'da bilgisayardaki dosyalar adıyla aranacak ve bir klasör tek seferde inecek; telefondan ve bilgisayardan bilgisayara çalışacak. Eski sürümlü karşı tarafla uyum korunmalı.

## Karar
**Arama**
1. Yeni metot `fs.search {path?, query, showHidden?}` → `{entries: [Girdi + path], truncated}`. `path` yoksa bütün bilgisayar: önce kullanıcının klasörü, sonra yerel diskler.
2. Yalnız **ad** aranır. Büyük/küçük harf ve Türkçe `İ/I/ı/i` ayrımı yok; boşlukla (ya da `*` ile) ayrılan parçaların hepsi adda geçmelidir (`rapor 2026`, `*.pdf`).
3. Dizin tutulmaz: arama o an, yukarıdan aşağı (enine) gezer. En çok **500 sonuç** ve **20 saniye**; sınır dolunca bulunanlar `truncated: true` ile döner. Aynı bağlantıdan yeni arama öncekini durdurur, bağlantı kapanınca arama biter.
4. Bağların içine girilmez (döngü). Yasak ve izin verilmeyen klasörler atlanır. Gizli klasörlere yalnız "Gizli dosyaları göster" açıkken girilir.
5. Yetenek `fs.search`; bildirmeyen ajanda (eski sürüm, Android) arama düğmesi görünmez. Bluetooth'ta öbür dosya işleri gibi kapalıdır. Aranan metin günlüğe yazılmaz.

**Klasör indirme**
6. Ajan ve protokol **değişmez**: kumanda klasörü `fs.list` ile gezer, dosyaları tek tek mevcut `/files/download` ile indirir. Eski ajanla ve Android ajanıyla da çalışır.
7. Aktarım listesinde klasör **tek satırdır** ("12 / 340 dosya"). Duraklatma, kopma, mobil veri kuralı ve kendiliğinden sürdürme dosya aktarımıyla aynıdır; sürdürünce kalınan dosyanın kalan baytlarından devam eder.
8. Dosyalar indirme klasöründe aynı alt klasör düzeniyle yeni bir klasöre iner; ad varsa `Ad (1)`. Telefonda yer `Download/RemoteControl/<klasör>`; Android gizli ad kabul etmediği için `.ad` orada `_.ad` olur.
9. Okunamayan ya da arada silinen öğe ve bağlar indirmeyi durdurmaz; atlananların sayısı satırda yazar. Klasörün kendisi yok olduysa (ör. çıkarılan disk) indirme hatayla durur ve sürdürülebilir. Boş klasörler oluşturulmaz. Gizli öğeler listedeki gibi, yalnız "Gizli dosyaları göster" açıkken iner.
10. Sınır **10.000 dosya**; fazlasında hiçbir şey inmez ve nedeni yazar. Doğrudan içinde ajanın tek mesajda listeleyemeyeceği kadar öğe olan klasör (1 MiB; ad uzunluğuna göre yaklaşık 6.500 öğe) de eksik inmesin diye hiç inmez; sayfalı liste sonraya kalır.
11. Karşıdan gelen adlar yerel yola yazılmadan önce temizlenir (ayırıcı, `..`, Windows'un kabul etmediği karakter ve adlar): kötü niyetli bir ajan indirme klasörünün dışına yazamaz.

Yeni izin ya da paylaşım yoktur; ikisi de `fs.read` ile zaten okunabilen dosyalarda çalışır.

## Değerlendirilen Alternatifler
- **Klasörü ajanda ZIP yapmak:** tek dosya, çok sayıda küçük dosyada daha hızlı; ama akışla üretilen ZIP yarıda kalınca sürdürülemez, eski ajanda çalışmaz, telefonda ayrıca açmak gerekir.
- **Windows Search dizini:** hızlı, ama yalnız dizine eklenen klasörleri bilir, kapalı olabilir ve servis hesabıyla kullanıcının dizinine erişmek ayrı iştir.
- **Kendi dizinimiz (NTFS USN günlüğü):** anında sonuç verir; sürekli çalışan bir bileşen ister, 2.0 kapsamına göre büyüktür.
- **Kumandanın `fs.list` ile araması:** eski ajanla da çalışırdı, ama her klasör için ağda bir tur atar; büyük diskte kullanılamaz.

## Sonuçlar
- Olumlu: Klasör indirme eski ajanla da çalışır ve kaldığı yerden sürer.
- Olumsuz: Büyük diskte bütün bilgisayarı aramak 20 saniyede bitmeyebilir; o zaman klasör içinde aramak gerekir. Binlerce küçük dosya ZIP'ten yavaş iner. Uygulama kapanınca klasör satırı kaybolur; yeniden indirme yeni klasöre baştan başlar. Tek dosya yerele kaydedilemiyorsa (ör. disk dolu) klasör orada durur; o dosyayı atlama seçeneği yok.
- Etkilenen projeler: `protocol`, `windows-agent`, `rc_core`, `rc_ui`, `desktop-app`, `mobile-app`.
