# ADR-0115: Uzak ekranda imlecin yerini gönderme

- **Durum:** Kabul (7.8.1)
- **Tarih:** 2027-01-01
- **Karar veren:** Kullanıcı (görüntü fareyi takip etsin), yöntem öneri

## Bağlam
7.8.0 telefonda görüntüyü büyütür. Touchpad'de imleci telefon oynattığı için yerini bilir. Bilgisayarın başındaki biri fareyi oynatınca ya da yalnız izlerken telefon imlecin yerini bilmez, çünkü imleç görüntünün içinde çizili gelir.

## Karar
1. Kumanda `screen.cursor {active: true}` ile ister, bilgisayar yayın sürerken `screen.cursor {monitor, x, y}` olayları gönderir. `x` ve `y` o ekrana göre 0 ile 1 arasıdır.
2. Yalnız yer değişince ve saniyede en çok 20 kez gönderilir. Yayın bitince durur.
3. Yalnız yayını açan cihaza gider, misafire de. Yeni bir yetki vermez: görüntüde imleç zaten vardır. Görüntüsü gönderilmeyen güvenli masaüstünde yer de gönderilmez.
4. Telefon yalnız büyütülmüş görüntü imleci izlerken ister. Kendi dokunmasından sonraki yarım saniyede gelen yer gecikmeli olduğu için görüntüyü kaydırmaz.
5. Eski bilgisayar `unknown_method` döner, telefon 7.8.0'daki gibi davranır.
6. Büyütme yalnız izleyen cihazdadır. Görüntü tam boy gelmeye devam eder, bilgisayarın çözünürlüğü değişmez.

## Değerlendirilen Alternatifler
- **Büyütülecek yeri bilgisayarda kırpıp göndermek:** az bant kullanır ama her harekette yayını yeniden kurar ve kaydı bozar.
- **İmleci görüntüden bulmak:** güvenilmez ve pili yorar.

## Sonuçlar
- İkinci ekranda duran imlecin yeri de bilinir, telefon bunu söyler.
- Etkilenen projeler: windows-agent, rc_core, rc_ui.
