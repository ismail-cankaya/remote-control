# ADR-0036: Arayüz gezinmesi, temalar ve kumanda tercihleri

- **Durum:** Kabul (kullanıcı, 2026-12-22)
- **Tarih:** 2026-12-22
- **Karar veren:** Tasarım: Kullanıcı

## Bağlam
Cihaz paneli özellikleri üst sekmelerde gösteriyor; yeni özellikler (uygulamalar menüsü, gamepad, güvenlik ağı) sığmaz. PC uygulaması telefon ekranlarını geniş pencerede kullanıyor. Ayarlar dağınık (üç nokta menüsü, "Bu cihaz", izinler ekranı) ve tema seçilemiyor. Onaylanan tasarım: [arayüz yenileme planı](../design/2026-12-22-ui-redesign-plan.md).

Kısıtlar: cihaz oturumu yalnız dinleyeni varken yaşar (`autoDispose`); "Bu cihaz" sayfası kapanırsa eşleştirme onayı sorulamaz; `rc_ui` iki uygulamada ortaktır.

## Karar
1. **Tek gezinme durumu.** Açık sayfa, seçili cihaz ve bölüm `rc_ui`'de tek bir Riverpod durumunda (`NavState`) tutulur. Telefon ve PC kabukları aynı durumu farklı yerleşimle çizer. Pencereler ve tam ekran uzaktan görünüm bugünkü gibi `Navigator` ile açılır.
2. **Tek bölüm listesi.** Cihaz bölümleri tek listede tanımlanır: ad, simge, gereken yetenek, sayfa. Kutular ve menü bu listeden üretilir. Ajanın `unsupported` dediği bölüm görünmez; geçici olarak kullanılamayan bölüm nedeniyle birlikte pasif görünür. Yapılmamış özellik listeye eklenmez.
3. **Kabuklar.** Telefon: alt menü ve tam ekran menü. PC: tamamen kapanabilen yan menü. Üst sayfalar canlı kalır; eşleştirme onayı her sayfada sorulur.
4. **Aynı anda bir cihaz oturumu.** Başka cihaz seçilince veya Cihazlar listesine dönülünce önceki oturum kapanır. Aktarımlar ayrı bağlantı kullandığı için sürer. Aktarımlar, Bu cihaz ya da Ayarlar sayfasına geçmek oturumu kapatmaz.
5. **Tema.** Mod (Sistem, Aydınlık, Karanlık) ve tema (Klasik, Grafit, Gece, Orman, Kehribar) ayrı seçilir. Varsayılan Sistem + Klasik; Klasik'in karanlık zemini siyahtır. Renkler `ThemeExtension` ile verilir, ekranlara sabit renk yazılmaz. Manrope yazı tipi uygulamaya gömülür.
6. **Tercihlerin yeri.** Kumanda tercihleri tek JSON kaydı olarak bugünkü güvenli depoda tutulur; yeni bağımlılık eklenmez. Bozuk veya okunamayan kayıt varsayılanlara döner ve uygulamanın açılmasını engellemez. Bu cihaza erişim ayarları ajanda kalır ve yalnız cihazın kendisinden değişir.
7. **Ajan eki.** `admin.settings.get` iki salt okunur alan daha döner: `port` ve `appVersion`. Protokol sürümü artmaz; alanları bilmeyen eski ajanda satırlar gizlenir.
8. **Günlük dışa aktarma (yalnız PC).** Günlük klasörü SYSTEM ve yöneticilere açıktır; bu değişmez. Uygulama `rc-service.exe`'yi yönetici onayıyla (UAC) çalıştırır, o da günlükleri yeni bir zip dosyasına kopyalar. Dosya hiçbir yere gönderilmez.

9. **Yeniden bağlanma tercihi (ADR-0034'e ek).** Otomatik yeniden bağlanma varsayılan açık kalır, kullanıcı kapatabilir. Kapalıyken kopan bağlantı hata ekranına düşer ve "Yeniden bağlan" ile sürer.

10. **Alt menü ve orta tuş (6.6.0, madde 3'e ek; İsmail'in seçimi, 2026-12-30).** Telefonda Cihazlar, Dosyalar, ortada menü tuşu, Denge, Ayarlar; bilgisayarda aynı sekmeler yan menüde. Dosyalar ve Denge ayrı sayfa değil, seçili cihazın bölümüdür: oturum ve geri tuşu tek yerden yürür. Aktarımlar Dosyalar'ın, Bu cihaz Ayarlar'ın içindedir. Sekmesi olan bölüm cihaz desteklemese de açılır ve nedenini yazar (madde 2'nin istisnası).

## Değerlendirilen Alternatifler
- **Sekmeleri koruyup yalnız görünümü yenilemek:** daha az iş; yeni özellikler yine sığmaz.
- **Her bölüm için `Navigator` sayfası:** telefonda doğal; PC'de menü ile içeriğin eşzamanlı kalması ve cihaz değiştirme zorlaşır.
- **`go_router`:** derin bağlantı ve web adresi gerekmiyor; yeni bağımlılık.
- **Birden çok cihaz oturumunu açık tutmak:** cihazlar arası geçiş hızlanır; pil, ağ ve durum karmaşası artar. Gerekirse sonra eklenir.
- **`shared_preferences`:** tercihler için uygundur; depoda çalışan bir çözüm varken ikinci depo getirir.
- **Günlükleri yönetim kanalından vermek:** UAC gerekmez; PC'de oturum açan her kullanıcıya bugün kapalı olan günlükleri açar.

## Sonuçlar
- Olumlu: yeni özellik tek listeye eklenir, kutusu ve menü satırı iki uygulamada da oluşur; ayarların yeri tek olur.
- Olumsuz / maliyet: sekmelere göre yazılmış testler uyarlanır; geri tuşu davranışı elle yönetilir; yazı tipi uygulama boyutunu artırır; başka cihaza geçişte yeniden bağlanma süresi kalır.
- Etkilenen projeler: `packages/rc_ui`, `packages/rc_core`, `desktop-app`, `mobile-app`, `windows-agent` (madde 7 ve 8), `protocol` (madde 7).
