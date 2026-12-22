# ADR-0048: Sunum kumandası

- **Durum:** Kabul
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (slayt geçişi, süre sayacı, işaretçi); ayrıntılar öneridir

## Bağlam
Kullanıcı sunum yaparken telefonu kumanda olarak kullanmak istiyor.

## Karar
1. **Tuşlarla çalışır:** telefondaki yeni **Sunum** bölümü var olan `input.keys` ile PageDown, PageUp, F5, Shift+F5, B ve Esc gönderir. PowerPoint, Google Slaytlar, LibreOffice ve PDF görüntüleyicilerin ortak tuşlarıdır; belirli bir programa bağlanılmaz.
2. **Süre sayacı** telefondadır ve sayfadan çıkılsa da işler. Planlanan süre seçilirse kalan süre yazar, dolunca telefon titrer.
3. Sayfa açıkken telefonun ekranı kapanmaz.
4. **İşaretçi** (1.7.1): telefonda ekranın küçük karşılığına basılı tutulunca bilgisayarda en üstte, tıklamayı geçiren kırmızı bir nokta görünür. Fare imleci oynamaz, sunum programından bağımsızdır. PowerPoint'in sunucu görünümünde nokta konuşmacının değil izleyicinin ekranındadır. Hareket 2 saniye kesilirse gizlenir.

## Değerlendirilen Alternatifler
- **Telefonu havada oynatıp işaret etmek (jiroskop):** kayar, sık sık ortalamak gerekir.
- **PowerPoint otomasyonu (COM):** slayt önizlemesi ve notlar gösterirdi; yalnız PowerPoint'te çalışır.

## Sonuçlar
- Olumlu: 1.7.0 için ajan ve protokol değişmez.
- Olumsuz: tuşlar öndeki pencereye gider; sunum önde değilse başka program alır.
- Etkilenen projeler: `rc_ui`; 1.7.1'de `windows-agent`, `rc_core`, `protocol`.
