# ADR-0113: Dijital denge siteleri de görür

- **Durum:** Kabul (7.5.2)
- **Tarih:** 2026-12-31
- **Karar veren:** Kullanıcı (Dijital denge siteleri de görsün); yöntem öneri

## Bağlam
Sitelerin nasıl okunduğu ve sayıldığı [digital-balance ADR-0012](https://github.com/ismail-cankaya/digital-balance/blob/feature/1.7.0-browser-sites/docs/adr/0012-browser-sites.md)'dedir. Burada uzaktan kontroldeki karşılığı ve Güvenlik ağıyla ayrımı yazar.

## Karar
1. Site, protokolde `site:<ad>` kimlikli bir uygulamadır. Yeni metot yoktur, ajan içeriği çözmez.
2. Kumanda yalnız motor `sites` bildirirse site aratır.
3. **Dijital denge süreyi, Güvenlik ağı erişimi yönetir.** Dijital dengede site kapatmak ekranı karartır. Güvenlik ağı siteyi bütün uygulamalarda ağdan keser. İki liste ayrı kalır.
4. 7.5.2 yalnız bilgisayar içindir. Telefonda günlük süre siteleri ayırmaz.

## Değerlendirilen Alternatifler
- **Güvenlik ağının kayıtlarından süre çıkarmak:** arka plandaki istekleri de sayardı, o eklenti kurulu olmayabilir.
- **İki listeyi birleştirmek:** biri ev ağına, öteki kişiye göre çalışır.

## Sonuçlar
- **Sınır:** motor 1.7.0 gerekir.
- **Sınır:** önceden konmuş oyun, video ve sohbet sınırları motor güncellenince siteleri de saymaya başlar.
