# ADR-0118: Rehber ve Yardım resimleri uygulamada çizilir

- **Durum:** Kabul edildi
- **Tarih:** 2027-01-01
- **Karar veren:** Kullanıcı (sürüm 8 planındaki öneriler), yöntem öneri

## Bağlam
İlk açılış rehberi (8.0.0) ve Yardım (8.1.x) her adımda nereye dokunulacağını resimle gösterir. Resimler telefonda ve bilgisayarda, açık ve koyu temada, Türkçe ve İngilizce doğru görünmeli, internet istememelidir. Düğme adları değişince eski resim kalmamalıdır.

## Karar
- Resim bir veri nesnesidir (`HelpScene`): yan yana iki cihaz, ekranlarındaki satırlar ve düğmeler, dokunulacak yer. `HelpArt` bunu uygulamanın renkleriyle çizer.
- Resimdeki düğme adları uygulamanın kendi metinlerinden gelir.
- Ekran okuyucuya resmin kısa anlatımı okunur. Sistemde animasyonlar kapalıysa çerçeve oynamaz.
- Yardım metinleri `arb` dosyasında değil, kategori başına bir Dart dosyasında, iki dil yan yana durur. Arayüz metinleri `arb`'de kalır.
- Rehberi kabuğun dışındaki `FirstOpen` gösterir. Yalnız tercih kaydı hiç olmayan, cihazı olmayan ve başka cihazın yönetmediği kurulumda kendiliğinden açılır. Güncellenen kurulumlarda açılmaz.

## Değerlendirilen Alternatifler
- **Ekran görüntüsü:** her tema ve dil için ayrı çekilir, arayüz değişince eskir, kurulum dosyasını büyütür.
- **Video:** aynı sorunlar, ayrıca adım adım okunamaz.
- **Yardımı internetten açmak:** bağlantı sorunu yaşayan kişi yardıma ulaşamaz.
- **Metinleri `arb`'ye koymak:** bine yakın anahtar eklenir, bir konunun metni ve resmi ayrı yerlere dağılır.

## Sonuçlar
- Olumlu: Her temaya ve dile uyar, çevrimdışı çalışır, kurulum dosyası büyümez.
- Olumsuz / maliyet: Resimler gerçek ekranın sadeleştirilmiş hâlidir. Arayüzün akışı değişince ilgili konu elle güncellenir.
- Etkilenen projeler: `packages/rc_ui`, `desktop-app`, `mobile-app`
