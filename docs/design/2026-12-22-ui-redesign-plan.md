# Arayüz Yenileme Planı (taslak)

**Durum:** Öneri, kullanıcı onayı bekliyor. Kod yazılmadı, faz açılmadı.
**Düzenlenebilir taslaklar:** <https://claude.ai/artifact/Rog8V1WfoXT1E75hh6tC3k> (yalnız sahibi görür)

## 1. İstek

- Modern ve kapsamlı görünüm; yeni özellikler (gamepad, güvenlik ağı, uygulamalar menüsü) eklenebilsin.
- Uygulama Cihazlar sayfasıyla açılsın. Alt menü ve yan menü kullanılabilir.
- Cihaz seçilince özellikler üst sekme yerine kutularda dursun; kutuya tıklanınca o işleme gidilsin.
- Cihazlar ve süreçler yan menüden de kontrol edilebilsin.
- Aydınlık ve karanlık mod.
- PC tasarımı kendine özgü ve daha kapsamlı olsun.

## 2. Bugünkü durum

| Bulgu | Yer | Etkisi |
|---|---|---|
| Uygulama zaten Cihazlar ile açılıyor, ama düz bir liste | `devices_screen.dart` | Durum, cihaz türü ve hızlı eylem görünmüyor |
| Her cihaz bilgisayar simgesiyle çiziliyor; `PairedAgent` platformu saklamıyor | `devices_screen.dart`, `paired_agent.dart` | Telefon ile PC ayırt edilemiyor |
| Eşleşmiş cihazın ağda olup olmadığı gösterilmiyor; mDNS sonucu yalnız adres güncellemede kullanılıyor | `providers.dart` | Dokunmadan bilinmiyor |
| Özellikler üst sekmelerde (Genel, Ekran, İşlemler, Dosyalar) | `device_panel_screen.dart` | Yeni özellik eklendikçe sığmaz |
| Genel sekmesi tek uzun sütun: bilgi, güç, ses, sistem | `general_tab.dart` | Sık işler aşağıda kalıyor |
| PC uygulaması telefon ekranlarını geniş pencerede gösteriyor | `desktop-app/lib/app.dart` | Boş alan, fazla tıklama |
| İki tema da var ama sistemi izliyor; seçim yok | `app.dart`, `theme.dart` | Kullanıcı değiştiremiyor |
| Cihaz oturumu panel kapanınca bırakılıyor (`autoDispose`) | `panel_providers.dart` | Cihazlar arası hızlı geçiş yeniden bağlanır |

## 3. Yaklaşımlar

| | Nasıl | Artı | Eksi |
|---|---|---|---|
| **A. Kutular + yan menü (öneri)** | Cihaz açılınca kutulu Genel bakış. PC'de kalıcı, telefonda açılır yan menü | İsteğe birebir; yeni özellik = yeni kutu + menü satırı | Yeni gezinme kabuğu gerekir |
| B. Yalnız görsel yenileme | Sekmeler kalır; renk, kart ve yazı değişir | En az iş | Sekme sorunu sürer, istenen kutular olmaz |
| C. Yalnız kutular | Yan menü yok, her geçiş kutulardan | Telefonda sade | PC'de her geçiş iki tıklama; menüden kontrol isteği karşılanmaz |

## 4. Gezinme

**Telefon:** Alt menü: Cihazlar, Aktarımlar, Bu cihaz, Ayarlar. Cihaz içinde sol üstteki düğme yan menüyü açar: cihazlar ve seçili cihazın bölümleri. Android geri tuşu bölümden kutulara, oradan Cihazlar'a döner.

**PC:** Yan menü hep açık: cihazlar, seçili cihazın bölümleri, altta Aktarımlar, Bu cihaz, Ayarlar. Dar pencerede yalnız simgelere iner.

**Ekran görünümü** tam ekran açılır; menüler gizlenir. Faz 8'in üst çubuğu ve klavye yakalama davranışı korunur, yalnız renk ve simgeler uyarlanır.

## 5. Ekranlar

![Telefon, aydınlık](ui-redesign/mobile-light.png)
![Telefon, karanlık](ui-redesign/mobile-dark.png)
![PC, aydınlık](ui-redesign/desktop-light.png)
![PC, karanlık](ui-redesign/desktop-dark.png)

- **Cihazlar:** tür simgesi, ağ durumu, Ekran ve Dosyalar kısayolu; altta eşleşmemiş cihazlar.
- **Genel bakış:** en büyük kutu Ekran. Telefonda dört kutu daha; PC'de kutular canlı çalışır (işlem sonlandırma, ses, güç doğrudan kutudan).
- **İşlemler:** telefonda liste, PC'de tablo. Sonlandırma onayı kalır.
- **Android hedefi:** İşlemler yerine Telefon tuşları; Ses kutusunda zil kipi.
- Cihazın desteklemediği özellik kutu olarak görünmez; geçici olarak kullanılamayan kutu gerekçesiyle pasif görünür (bugünkü yetenek mantığı).

Taslaktaki adlar ve sayılar örnektir. Ekran kutusundaki resim bir çizimdir, canlı önizleme değildir. "Planlanan" kutuları yalnız yer göstermek içindir; özellik bitmeden uygulamaya konmaz.

## 6. Görsel dil

| Rol | Aydınlık | Karanlık |
|---|---|---|
| Zemin | `#F2F5F8` | `#0D1218` |
| Kutu | `#FFFFFF` | `#161D26` |
| Yazı / ikincil yazı | `#131A24` / `#556273` | `#E9EEF5` / `#9CA9BA` |
| Vurgu | `#1E6FD9` (bugünkü renk) | `#6FA8FF` |
| Ekran kutusu | `#143D73` | `#17365F` |
| Bağlı / tehlikeli | `#1A7547` / `#B3372B` | `#5FCB92` / `#FF9D90` |

- Yazı tipi Manrope; uygulamaya gömülür, internetten indirilmez.
- Kutu köşesi 20, düğme köşesi 12 px. Dokunma alanı en az 44 px (PC'deki sık listelerde 32 px).
- Durum yalnız renkle anlatılmaz: dolu veya boş nokta ve yazı birlikte kullanılır.
- Tema seçimi: Sistem, Aydınlık, Karanlık. Varsayılan Sistem.

## 7. Teknik etki

- **`rc_ui`:** renk ve ölçüler tek tema dosyasında; ortak kutu, durum ve menü bileşenleri; bölümleri tanımlayan tek liste (ad, simge, gereken yetenek, ekran). Kutular ve yan menü bu listeden üretilir.
- **`mobile-app` / `desktop-app`:** ekran içerikleri ortak, kabuk ve Genel bakış yerleşimi ayrı.
- **`rc_core`:** `PairedAgent` için isteğe bağlı platform ve işletim sistemi alanı. Eski kayıtlar ilk bağlantıda tamamlanır.
- **Ağ durumu:** mDNS'ten gelir. "Ağda görünmüyor" kapalı demek değildir: VPN'de mDNS çalışmaz, bu yüzden bağlanma her zaman denenebilir.
- **Protokol ve ajanlar:** yenileme için değişiklik gerekmez.
- **Testler:** sekmelere göre yazılmış widget testleri yeni gezinmeye uyarlanır; davranış testleri korunur.

## 8. Uygulama sırası

Faz 8 merge edildikten sonra önerilen `phase-9-ui-redesign` dalında, önce gezinme kararı için ADR ile:

1. Tema, yazı tipi, ortak bileşenler ve tema seçimi
2. Bölüm listesi, telefon ve PC kabukları
3. Cihazlar sayfası, platform bilgisi ve ağ durumu
4. Telefon Genel bakış ve bölüm sayfaları
5. PC Genel bakış ve İşlemler tablosu
6. Dosyalar, Aktarımlar, Bu cihaz, Ayarlar, cihaz ekleme ve hata ekranları
7. Ekran görünümü çubuğunun uyarlanması
8. Klavye, ekran okuyucu, büyük yazı ve dar pencere kontrolü; iki temada görsel testler; demo

Her adım sonunda uygulama çalışır durumda kalır.

## 9. Sonraki özellikler (ayrı fazlar)

| Özellik | Arayüzdeki yeri | Önce netleşmesi gereken |
|---|---|---|
| Uygulamalar menüsü | Kutu + arama yapılan liste | Yalnız açma mı, kapatma ve sık kullanılanlar da mı? Ajan ve protokol işi gerekir |
| Gamepad | Kutu + yatay tam ekran | Telefon dokunmatik gamepad mi olacak, fiziksel gamepad mi aktarılacak? Windows'ta sanal gamepad sürücüsü araştırılmalı |
| Güvenlik ağı: bir cihazın hangi sitelere girip giremeyeceğini yönetmek | Kutu + yan menü satırı | Kullanıcı kararı (2026-12-22): ayrı bir projeye benziyor, şimdilik yalnız planda kalır; ayrıntısı sonra ele alınır |

## 10. Beklenen kararlar

1. Yaklaşım A uygun mu?
2. Görsel yön (mavi vurgu, sade kutular, Manrope) uygun mu?
3. Yenileme Faz 9 olarak Faz 8'den sonra mı başlasın?
