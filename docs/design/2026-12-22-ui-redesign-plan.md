# Arayüz Yenileme Planı

**Durum:** Tasarım kabul edildi (kullanıcı, 2026-12-22). Teknik kararlar: [ADR-0036](../adr/0036-ui-navigation-and-theming.md) (kabul). Uygulama planı: [Faz 9](../phases/phase-9-ui-redesign.md).
**Düzenlenebilir taslaklar:** <https://claude.ai/artifact/Rog8V1WfoXT1E75hh6tC3k> (yalnız sahibi görür)

## 1. İstek

- Modern ve kapsamlı görünüm; yeni özellikler (gamepad, güvenlik ağı, uygulamalar menüsü) eklenebilsin.
- Uygulama Cihazlar sayfasıyla açılsın. Alt menü ve yan menü kullanılabilir.
- Cihaz seçilince özellikler üst sekme yerine kutularda dursun; kutuya tıklanınca o işleme gidilsin.
- Cihazlar ve süreçler yan menüden de kontrol edilebilsin.
- Aydınlık ve karanlık mod.
- PC tasarımı kendine özgü ve daha kapsamlı olsun.

**İlk taslaklardan sonra istenen düzenlemeler (2026-12-22):**
- "Planlanan" bölümü olmasın; özellikler yapıldıkça eklensin.
- Karanlık modun varsayılan arka planı siyah olsun; Ayarlar'da tema seçenekleri bulunsun.
- Telefonda menü tam ekran açılsın; sola kaydırınca veya menü düğmesine yeniden basınca kapansın.
- PC'de yan menüyü kapatan bir düğme olsun.
- Ayarlar kapsamlı olsun: uygulama, bağlantı, cihaz, tema, hakkında ve benzeri ayarlar bu sekmeden yönetilsin. İleride hesap gelebilir.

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

**Telefon:** Alt menü: Cihazlar, Aktarımlar, Bu cihaz, Ayarlar. Cihaz içinde sol üstteki düğme menüyü **tam ekran** açar: seçili cihazın bölümleri, diğer cihazlar ve genel sayfalar. Menü düğmesi aynı yerde kalır; yeniden basınca, sola kaydırınca veya geri tuşuyla menü kapanır. Kaydırırken menü parmağı izler, yarıda bırakılırsa en yakın duruma gider. Android geri tuşu bölümden kutulara, oradan Cihazlar'a döner.

**PC:** Yan menüde cihazlar, seçili cihazın bölümleri, altta Aktarımlar, Bu cihaz, Ayarlar bulunur. Üstündeki düğme (önerilen kısayol `Ctrl+B`) menüyü tamamen kapatır; içerik genişler ve aynı düğme başlığın soluna geçer. Durum hatırlanır. Dar pencerede menü kapalı başlar ve içeriğin üzerine açılır.

**Ekran görünümü** tam ekran açılır; menüler gizlenir. Faz 8'in üst çubuğu ve klavye yakalama davranışı korunur, yalnız renk ve simgeler uyarlanır.

## 5. Ekranlar

![Telefon, aydınlık](ui-redesign/mobile-light.png)
![Telefon, karanlık](ui-redesign/mobile-dark.png)
![Diğer temalar](ui-redesign/themes.png)
![PC, aydınlık](ui-redesign/desktop-light.png)
![PC, karanlık](ui-redesign/desktop-dark.png)

- **Cihazlar:** tür simgesi, ağ durumu, Ekran ve Dosyalar kısayolu; altta eşleşmemiş cihazlar.
- **Genel bakış:** en büyük kutu Ekran. Telefonda dört kutu daha; PC'de kutular canlı çalışır (işlem sonlandırma, ses, güç doğrudan kutudan).
- **İşlemler:** telefonda liste, PC'de tablo. Sonlandırma onayı kalır.
- **Ayarlar:** yedi bölüm; ayrıntısı aşağıda.
- **Android hedefi:** İşlemler yerine Telefon tuşları; Ses kutusunda zil kipi.
- Cihazın desteklemediği özellik kutu olarak görünmez; geçici olarak kullanılamayan kutu gerekçesiyle pasif görünür (bugünkü yetenek mantığı).

Taslaktaki adlar ve sayılar örnektir. Ekran kutusundaki resim bir çizimdir, canlı önizleme değildir. Yapılmamış özellikler arayüzde hiç görünmez.

### Ayarlar

![Telefon ayarları, karanlık](ui-redesign/settings-mobile-dark.png)
![Telefon ayarları, aydınlık](ui-redesign/settings-mobile-light.png)
![PC ayarları, karanlık](ui-redesign/settings-desktop-dark.png)
![PC ayarları, aydınlık](ui-redesign/settings-desktop-light.png)

Telefonda bölüm listesi, seçilince bölüm sayfası; Cihazlar'da önce cihaz seçilir. PC'de bölümler solda, içerik sağda. Değişiklik hemen kaydedilir; kaydedilemezse eski değere döner ve neden gösterilir.

**Var:** bugün çalışıyor, yalnız yeri değişir. **Yeni:** yenilemeyle birlikte yapılması gerekir; yapılmayan satır arayüzde görünmez.

| Bölüm | Var | Yeni |
|---|---|---|
| **Görünüm** | – | Mod ve tema seçimi |
| **Uygulama** | Kumandanın adı | Açılış sayfası (varsayılan Cihazlar); varsayılan sıralama; PC'de indirme klasörü (bugün hep İndirilenler) |
| **Bağlantı** | Port değeri (sabit, yalnız gösterilir) | Otomatik yeniden bağlanmayı kapatma (bugün hep açık); ağda aramayı kapatma; bu cihazın adresini gösterme; telefonda mobil veri uyarısı |
| **Ekran ve kontrol** | Sağ Ctrl ile klavyeyi bırakma (sabit, yalnız gösterilir) | Varsayılan kalite, dokunma şekli ve tam ekran tercihini hatırlama; yayın bilgisini gizleme |
| **Cihazlar** (her biri için) | Adresler, cihazı kaldırma, gizli dosyaları gösterme | Elle ek adres; görünen adı değiştirme; cihaza özel kalite |
| **Bu PC'ye / telefona erişim** | Eşleştirme, kumanda iptali. PC: yönetici onayı yöntemi, Ctrl+Alt+Del, gösterge gizleme. Telefon: uzaktan kontrol anahtarı, izinler, ekran paylaşımı | – |
| **Hakkında** | Sürüm bilgisi (ekranda gösterilmiyor) | Sayfanın kendisi, hizmet durumu, kılavuz, lisanslar, günlüğü dışa aktarma |

- **Bu cihaz sayfası** kısa durum ve eşleştirme sayfası olarak kalır; ayarların yeri yalnız "Bu PC'ye / telefona erişim" olur. Aynı ayar iki yerde durmaz.
- **Güvenlik:** başka cihazların bu cihaza erişimini belirleyen ayarlar yalnız cihazın kendisinden değişir; uzaktan değiştirilemez (bugünkü kural).
- **Günlük dışa aktarma (yalnız PC):** günlükler yöneticiye açık olduğu için Windows onayı istenir. Dosya kullanıcının seçtiği yere kaydedilir, hiçbir yere gönderilmez.
- **Saklama:** kumanda tercihleri uygulamada, erişim ayarları bugünkü gibi ajanda tutulur.
- **Hesap:** bugün taslakta yok. Gelirse Ayarlar'ın en üstüne eklenir. Hesap bir sunucu gerektirebilir; bu, "aracı sunucu yok" kararını (ADR-0004) etkileyeceği için önce ayrı bir ADR gerekir.

## 6. Görsel dil

Görünüm ve tema ayrı seçilir; her temanın aydınlık ve karanlık hâli vardır. Varsayılan: Sistem + Klasik.

| Tema | Karanlık zemin / vurgu | Aydınlık zemin / vurgu |
|---|---|---|
| **Klasik (varsayılan)** | siyah `#000000` / mavi `#6FA8FF` | `#F2F5F8` / `#1E6FD9` |
| Grafit | koyu gri `#1A1A1C` / beyaz `#ECECF0` | `#F4F4F5` / `#2B2B30` |
| Gece | koyu lacivert `#0D1218` / mavi `#6FA8FF` | `#F1F4FA` / `#3654C8` |
| Orman | siyah `#000000` / yeşil `#5FCB92` | `#F2F6F3` / `#1D7A4C` |
| Kehribar | siyah `#000000` / sarı `#F5B14C` | `#F7F5F1` / `#9A5B00` |

- Yazı tipi Manrope; uygulamaya gömülür, internetten indirilmez.
- Kutu köşesi 20, düğme köşesi 12 px. Dokunma alanı en az 44 px (PC'deki sık listelerde 32 px).
- Durum yalnız renkle anlatılmaz: dolu veya boş nokta ve yazı birlikte kullanılır.
- Kontrol edilen metin ve zemin renk çiftleri her temada en az 4,5:1 karşıtlıkta.
- Bağlı ve tehlikeli renkleri her temada aynıdır.
- Bütün renk değerleri: [`palettes.json`](ui-redesign/palettes.json).

## 7. Teknik etki

- **`rc_ui`:** renk ve ölçüler tek tema dosyasında; ortak kutu, durum ve menü bileşenleri; bölümleri tanımlayan tek liste (ad, simge, gereken yetenek, ekran). Kutular ve yan menü bu listeden üretilir.
- **`mobile-app` / `desktop-app`:** ekran içerikleri ortak, kabuk ve Genel bakış yerleşimi ayrı.
- **`rc_core`:** `PairedAgent` için isteğe bağlı platform ve işletim sistemi alanı. Eski kayıtlar ilk bağlantıda tamamlanır.
- **Ağ durumu:** mDNS'ten gelir. "Ağda görünmüyor" kapalı demek değildir: VPN'de mDNS çalışmaz, bu yüzden bağlanma her zaman denenebilir.
- **Protokol ve ajanlar:** Windows ajanı Ayarlar için port ve sürümünü bildirir, günlükleri dışa aktarma komutu eklenir (ADR-0036). Protokol sürümü değişmez.
- **Testler:** sekmelere göre yazılmış widget testleri yeni gezinmeye uyarlanır; davranış testleri korunur.

## 8. Uygulama sırası

Faz 8 merge edildikten sonra önerilen `phase-9-ui-redesign` dalında, önce gezinme kararı için ADR ile:

1. Tema, yazı tipi, ortak bileşenler ve Ayarlar'da görünüm/tema seçimi
2. Bölüm listesi, telefon ve PC kabukları
3. Cihazlar sayfası, platform bilgisi ve ağ durumu
4. Telefon Genel bakış ve bölüm sayfaları
5. PC Genel bakış ve İşlemler tablosu
6. Dosyalar, Aktarımlar, Bu cihaz, cihaz ekleme ve hata ekranları
7. Ayarlar: önce var olanların taşınması, sonra yeni satırlar
8. Ekran görünümü çubuğunun uyarlanması
9. Klavye, ekran okuyucu, büyük yazı ve dar pencere kontrolü; iki temada görsel testler; demo

Her adım sonunda uygulama çalışır durumda kalır.

## 9. Sonraki özellikler (ayrı fazlar)

Bunlar yalnız planda durur; arayüze yapıldıklarında eklenir.

| Özellik | Yapılınca arayüzdeki yeri | Önce netleşmesi gereken |
|---|---|---|
| Uygulamalar menüsü | Kutu + arama yapılan liste | Faz 10 olarak planlandı: [ADR-0037 önerisi](../adr/0037-apps-menu.md), [plan](../phases/phase-10-apps-menu.md) |
| Gamepad | Kutu + yatay tam ekran | Telefon dokunmatik gamepad mi olacak, fiziksel gamepad mi aktarılacak? Windows'ta sanal gamepad sürücüsü araştırılmalı |
| Hesap | Ayarlar'ın en üstü | Ne için kullanılacağı ve sunucu gerekip gerekmediği |
| Güvenlik ağı: bir cihazın hangi sitelere girip giremeyeceğini yönetmek | Kutu + yan menü satırı | Kullanıcı kararı (2026-12-22): ayrı bir projeye benziyor, şimdilik yalnız planda kalır; ayrıntısı sonra ele alınır |

## 10. Verilen kararlar (kullanıcı, 2026-12-22)

1. Ayarlar yedi bölümüyle ve "Yeni" satırlarıyla kabul edildi.
2. Beş temanın hepsi kalır; varsayılan Klasik.
3. Yenileme, Faz 8 birleştirildikten sonra Faz 9 olarak başlar.
