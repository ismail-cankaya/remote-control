# ADR-0079: Uygulama kategorileri

- **Durum:** Kabul (5.6.10)
- **Tarih:** 2026-12-24
- **Karar veren:** Öneri (plan onaylı)

## Bağlam
Her oyuna ayrı süre koymak, çocuğun bir oyundan ötekine geçerek toplam süreyi aşmasını önlemiyordu.

## Karar
1. Dört kategori: oyun, video, sohbet, ders. Kategoriye konan süre, içindeki bütün uygulamalarda **ortaktır**.
2. Kategori sınırı, uygulaması `cat:<kategori>` olan bir uygulama kuralıdır. Günler, ek süre, istek ve karartma uygulama sınırındaki gibi çalışır; eski telefon onu "Oyunlar" adlı bir uygulama sınırı olarak görür.
3. Kategori önce tahmin edilir: Steam ve Epic'ten gelen her şey oyundur, kalanı bilinen adlardan bulunur. Emin olunmayan uygulama kategorisizdir. Tahmin listesi programın içindedir, internete sorulmaz.
4. Ebeveyn elle düzeltir; seçim bilgisayardaki bütün hesaplar içindir. Düzeltme o günün geçmiş süresine de uygulanır, çünkü süre uygulamanın kendisine yazılır.
5. Uygulamanın kendi sınırı ile kategorisininki birlikte geçerlidir; önce dolan işler. Sınıra sayılmayan uygulama kategorinin süresine de sayılmaz.

## Değerlendirilen Alternatifler
- **Mağaza kategorisini okumak:** masaüstü programlarında yok, internete uygulama listesi göndermek gerekir.
- **Kategoriyi izinli ve engelli listelerine koymak:** yanlış tahmin istenmeyen bir uygulamayı açabilir; listeler uygulama başına kalır.

## Sonuçlar
- Olumlu: "günde bir saat oyun" tek kuralla konur.
- **Sınır:** tarayıcıda açılan oyun ve videolar tarayıcının süresine sayılır.
- **Sınır:** tanınmayan bir oyun elle eklenene kadar ortak süreye girmez; yeni uygulama onayıyla (ADR-0078) birlikte kullanılması önerilir.
- Etkilenen projeler: `windows-agent`, `rc_core`, `rc_ui`, `protocol`.
