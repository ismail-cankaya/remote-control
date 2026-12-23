# ADR-0056: Ekran yayını olmadan fare ve klavye

- **Durum:** Kabul
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (Bluetooth kumandasının ayrı sayfa olmaması, aynı özelliklerin Wi-Fi'de de çalışması); ayrıntılar öneridir

## Bağlam
Telefonun fare, klavye ve kol olması ayrı bir sayfadaydı ve yalnız Bluetooth'tan çalışıyordu ([ADR-0041](0041-bluetooth-input.md)). Wi-Fi'de fare ve klavye için ekran yayını açmak gerekiyordu. Kullanıcı bunların bilgisayarın birer özelliği olmasını, hangi yol varsa ondan çalışmasını istedi.

## Karar
1. Bilgisayarın sayfasında **Fare ve klavye** bölümü vardır (yalnız telefonda). Dokunmatik yüzey, tıklama düğmeleri ve yazı alanı Bluetooth'taki ile aynı arayüzdür; yalnız gönderim yolu değişir.
2. **Yol:** bağlantı açıkken olaylar yeni `input.send` metoduyla gider; oturum yardımcısı `SendInput` ile uygular. Bilgisayara ulaşılamıyorsa aynı bölüm ve oyun kolu Bluetooth'tan (HID) sunulur.
3. **Basılı kalmaz:** ajan basılı tuş ve düğmeleri izler. Bağlantı kapanınca ya da basılı tuş varken 3 saniye istek gelmezse hepsini bırakır; kumanda basılı tutarken saniyede bir haber verir.
4. **Metin** Unicode olarak gider; klavye düzeni sorulmaz. Yazılanlar günlüğe yazılmaz.
5. **Yetki değişmez:** eşleşmiş kumanda ekran yayınında zaten fare ve klavye kullanabiliyordu. Yardımcı kullanıcının yetkisiyle çalışır: kilit ekranına, yönetici onayı sorusuna ve yönetici olarak açılan pencerelere giremez. Bluetooth klavyesi oralarda çalışır; sayfadaki **Çalışmıyor mu?** bunu söyler.
6. **Tek liste:** Cihazlar açılınca eşli bilgisayarlar durumlarıyla görünür. Durum, sabitlenmiş parmak iziyle açılıp kapatılan kısa bir bağlantıyla 20 saniyede bir yoklanır; yalnız bilgisayarlar yoklanır (telefonu uyandırmak pil tüketir) ve uygulama arka plandayken yoklanmaz.

## Değerlendirilen Alternatifler
- **Ekran yayınının giriş kanalını yayınsız açmak:** WebRTC kurulumu ve SYSTEM yetkili yardımcı gerektirir; Bluetooth hattında çalışmaz.
- **SYSTEM yetkisiyle uygulamak:** yönetici pencerelerinde çalışırdı; ama ekranı görmeden ve onay almadan yönetici denetimi vermek olurdu ([ADR-0028](0028-secure-desktop-and-uipi.md)).

## Sonuçlar
- Olumlu: `input.send` sıradan bir istektir; bağlantı Bluetooth'tan yürüdüğünde de değişmeden çalışır.
- Olumsuz: gecikme ağın gidiş dönüşü kadardır; kayıplı Wi-Fi'de hareket takılabilir.
- Etkilenen projeler: `windows-agent`, `rc_core`, `rc_ui`, `mobile-app`, `protocol`.
