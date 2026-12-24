# ADR-0077: İzinli ve engelli uygulamalar

- **Durum:** Kabul (5.6.8)
- **Tarih:** 2026-12-24
- **Karar veren:** Öneri (plan onaylı)

## Bağlam
Süre sınırı bir uygulamayı hiç açtırmamak için yeterli değildi. Küçük çocukta yalnız seçilen uygulamaların, büyük çocukta istenmeyenler dışında hepsinin açılması isteniyor.

## Karar
1. Hesapta tek bir liste vardır; her uygulama **izinli** ya da **engelli**dir. Listede olmayanlar için iki durum: açılır (`open`) ya da açılmaz (`allow`). Engel her zaman geçerlidir.
2. Kapalı uygulama öne gelince ekran, uygulama sınırındaki gibi karartılır: uygulama kapanmaz, küçültülebilir, öteki uygulamaya geçince ekran açılır. Bu sırada süre işlemez. Uyarı süresi verilmez.
3. Ebeveyn şifresi ekranda o uygulamayı 30 dakika, 1 saat ya da bugünlük açar. İzin bellektedir, hizmet yeniden başlayınca biter.
4. **Her zaman açık olanlar:** masaüstü, Windows'un kendi klasörlerindeki programlar (Dosya Gezgini, Ayarlar) ve bu program. Dosyanın yerine bakılır; standart hesap o klasörlere yazamaz. Bunlar istenirse engellenebilir. Sınıra sayılmayan uygulamalar da izinli sayılır.
5. Uygulamanın yalnız asıl adına bakılır: tarayıcıdan kurulan bir uygulamaya izin vermek tarayıcıyı açmaz.
6. Kapalı uygulaması olan hesap sınırlı sayılır: Yönetici Modu'nu kendi şifresiyle açamaz. Tek yönetici hesabında önce ortak hesap istenir (ADR-0068, ADR-0070).

## Değerlendirilen Alternatifler
- **Programı başlatmamak (AppLocker, WDAC):** Home sürümünde yönetimi yok; yanlış kural bilgisayarı kullanılamaz yapabilir.
- **Programı kapatmak:** kaydedilmemiş iş kaybolur.

## Sonuçlar
- Olumlu: uygulama başına süre vermeden kapatılabilir.
- **Sınır:** kapalı uygulama arka planda çalışabilir ve ekran birkaç saniye içinde kararır; o arada uygulama görünür.
- **Sınır:** sürüm bilgisi olmayan bir program yalnız dosya adından tanınır; adı değişirse engelden kaçabilir. Yalnız izinliler açıkken kaçamaz ama izinli bir ad alabilir.
- **Sınır:** web siteleri ve tarayıcı oyunları kapsam dışıdır; kimliği okunamayan pencere açık kalır.
- Etkilenen projeler: `windows-agent`, `rc_core`, `rc_ui`, `protocol`.
