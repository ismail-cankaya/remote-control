# ADR-0065: Uzaktan cihaz ayarları ve sıkı mod

- **Durum:** Kabul (3.2.0)
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (plan); ayrıntılar öneridir

## Bağlam
Ayarlar yalnız bilgisayarın başında değişiyordu. Yönetici Modu (ADR-0063) uzaktan değiştirmeyi güvenli kılıyor. Bazı ayarlar ise bilgisayardaki kişinin haberi olmadan gevşetilmemeli.

## Karar
1. Uzaktan, Yönetici Modu ile: pano, Bluetooth, boşta kalma süresi, otomasyonlar, eşleşmeyi kaldırma.
2. **Yalnız bilgisayardan:** yeni eşleştirme, göstergeyi gizleme, sesi sormadan dinleme, Ctrl+Alt+Del izni, onay yöntemi, sıkı mod. Denetim serviste, çözülmüş alanlara göre yapılır.
3. Sıkı mod da yalnız bilgisayardan değişir: uzaktan kapatılabilseydi parolayı bilen biri korumayı kaldırabilirdi.
4. Sıkı modda serbest metotlar bir listededir. **Yeni metot listeye yazılmadıkça yetki ister.**
5. Sıkı modda Yönetici Modu kapanınca süren yayın, oyun kolu ve aktarımlar da biter.
6. Günlüğe değişen ayarın adı yazılır, değeri yazılmaz. Sıkı modda yalnız sonuç doğuran işlemler yazılır; fare ve liste istekleri yazılmaz.
7. Değişiklik olayla bütün yöneticilere ve bilgisayardaki uygulamaya gider.

## Değerlendirilen Alternatifler
- **Dış kanal için ayrı metot adları:** aynı işin iki biçimi olurdu.
- **Sıkı modda süren yayını açık bırakmak:** izleme parolasız sürerdi.

## Sonuçlar
- Olumlu: bilgisayarın başına gitmeden yönetim; istenirse parolasız hiçbir işlem yok.
- Olumsuz: sıkı modda film izlerken de süre dolunca yayın biter; süre 60 dakikaya kadar uzatılabilir.
- Etkilenen projeler: `windows-agent`, `packages`, `protocol`.
