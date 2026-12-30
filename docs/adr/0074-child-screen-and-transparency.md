# ADR-0074: Çocuk ekranı ve "Ne görülüyor?"

- **Durum:** Kabul (5.6.5)
- **Tarih:** 2026-12-24
- **Karar veren:** Öneri (plan onaylı)

## Bağlam
Kalan süre yalnız tepside tek satırdı; kuralların tamamı ayarların içindeydi. Bilgisayardaki her hesap, **Dijital denge** sayfasında öteki hesapların kullanımını da görüyordu. Çocuk neyin kaydedildiğini hiçbir yerden okuyamıyordu.

## Karar
1. **Sürem ve kurallarım** sayfası: kalan süre, kurallar, ekranın neden karardığı, bugün kullanılanlar ve ek süre isteme. Tepsi menüsündeki kalan süre satırından ve Dijital denge sayfasından açılır; Yönetici Modu istemez, kural değiştirmez.
2. **Ne görülüyor?** aynı sayfadadır ve yalnız doğrulanmış bilgiyi yazar: uygulama adı ve süresi (90 gün), günlük (180 gün), eşleşmiş telefonun yapabildikleri; kaydedilmeyenler: mesajlar, yazılanlar, pencere başlıkları, sayfalar. Ürün aynı zamanda uzaktan kontrol olduğu için telefonun ekranı ve pencereleri açabildiği de açıkça yazılır.
3. **Herkes yalnız kendi kullanımını görür:** yerel kanalda Yönetici Modu kapalıyken `balance.get` ve öteki yanıtlar, ekrandaki kişinin hesabı (ya da çocuk profili) dışındakileri `private` olarak döner: ad, tür ve sınırı olup olmadığı. Süzme serviste yapılır; arayüzde gizlemek yetmezdi. Yönetici Modu penceresi de bu kadarını yazar (6.6.2): sınırı olan hesapların ve onaylayabilecek yöneticilerin adları; süre ve kullanım yazılmaz.
4. Eşleşmiş telefon ebeveynindir ve hepsini görür. Çocuğun telefonunu eşleştirmek ona da bunu verir; koruma rehberi (ADR-0075) bunu söyler.

## Değerlendirilen Alternatifler
- **Kaydı tamamen gizli tutmak:** çocuğa saydam olma kararına aykırıdır.
- **Çocuğa ayrı bir uygulama:** kurulum ve güncelleme yükü getirir.

## Sonuçlar
- Olumlu: çocuk ne kadar süresi kaldığını ve neden durduğunu kendisi görür.
- Olumsuz: ebeveyn bilgisayarda öteki hesabın sınırını görmek için önce Yönetici Modu'nu açar.
- **Sınır:** iki kişi aynı anda oturum açıksa (hızlı kullanıcı değiştirme) "ekrandaki" etkin oturumdur.
- Etkilenen projeler: `windows-agent`, `desktop-app`, `rc_core`, `rc_ui`, `protocol`.
