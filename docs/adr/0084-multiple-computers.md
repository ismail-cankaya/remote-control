# ADR-0084: Birden çok bilgisayar ve ortak süre

- **Durum:** Kabul — özet (5.6.15); ortak süre yalnız araştırıldı, yapılmadı
- **Tarih:** 2026-12-24
- **Karar veren:** Öneri (plan onaylı)

## Bağlam
Evde iki bilgisayar varsa her birinin sayacı ve sınırı ayrıdır. Çocuk birinde süresi dolunca ötekine geçer; ebeveyn toplamı görmek için iki cihazı ayrı ayrı açar.

## Karar
1. Kumandada **Bütün bilgisayarlarda bugün** sayfası: eşleşmiş her bilgisayarda çocukların ve sınırı olan hesapların bugünkü süresi ve durumu. Cihazlar sayfasında, birden çok bilgisayar eşleşmişse görünür.
2. Özeti telefon toplar; bilgisayarlar birbirini tanımaz. Bilgisayar tarafında ve protokolde değişiklik yoktur, eski sürümlü bilgisayar da listelenir.
3. Aynı adlı hesaplar (büyük/küçük harf fark etmez) tek çocuk sayılıp toplanır. Adı farklı yazılanlar ayrı kalır.
4. Ulaşılamayan bilgisayar açıkça yazılır ve toplamın eksik olabileceği söylenir; eski değer gösterilmez.
5. Sayfa sınırların ayrı olduğunu yazar ve sürenin bilgisayarlar arasında bölünmesini önerir.

## Ortak süre araştırması
Hedef: iki bilgisayarda toplam 2 saat.

| Yol | Artısı | Eksisi |
|---|---|---|
| Telefon aracılık eder (toplamı okur, sınırları değiştirir) | Yeni eşleşme gerekmez | Telefon evde ve uyanık değilse çalışmaz; arka planda sürekli bağlantı pil harcar |
| Bilgisayarlar birbirine bağlanır | Telefon gerekmez | Bilgisayarlar arası eşleşme ve dar bir yetki gerekir; ağ kablosunu çekmek ya da öbür bilgisayarı kapatmak eşitlemeyi keser |
| İnternetteki bir sunucu | Ev dışında da çalışır | Çocuğun kullanım bilgisi dışarı çıkar, hesap ve ücret ister; projenin yerel kalma ilkesine aykırı |
| Süreyi bölmek (1 + 1 saat) | Bugün çalışır, bağlantı kesmek süre kazandırmaz | Kullanılmayan pay öbürüne geçmez |

**Sonuç:** şimdilik süre bölünür. Gerekirse ikinci yol seçilir ve ayrı bir ADR yazılır. O ADR şunları çözmelidir:
- Bağlantı yokken ne olacağı. Öneri: her bilgisayar kendi payını verir, ortak kalan yalnız bağlantı varken kullanılır; böylece ağı kesmek süre kazandırmaz.
- Yalnız kullanılan süreyi okuyan, ekran ya da dosya yetkisi vermeyen bir eşleşme türü.
- Aynı çocuğun iki bilgisayarda aynı anda sayılması ve saatleri farklı bilgisayarlarda gün dönümü.

## Sonuçlar
- Olumlu: öbür bilgisayara geçmek görünür olur; yeni saldırı yüzeyi açılmaz.
- **Sınır:** sayfa açıkken her bilgisayara ayrı bağlantı kurulur; kapanınca kesilir.
- **Sınır:** iki bilgisayarda aynı anda geçen süre iki kez toplanır.
- Etkilenen projeler: `rc_ui`.
