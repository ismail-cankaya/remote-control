# ADR-0090: Telefonda çocuk modu

- **Durum:** Kabul
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı ("yukarıdaki planların hepsini yap"; önceki plandaki şifre ya da parmak izi ve izinli uygulamalar); ayrıntılar öneri

## Bağlam
Telefon çocuğa kısa süre verildiğinde yalnız seçilen uygulamalar açılsın isteniyor. Uygulama cihaz sahibi değildir; Android'in kesin kilidi (kiosk) yalnız fabrika ayarlarından sonra cihaz sahibi olarak kurulan uygulamaya açıktır. Uygulamanın erişilebilirlik hizmeti zaten vardır.

## Karar
1. **Engelleme:** erişilebilirlik hizmeti öndeki uygulamanın adına bakar; izinli değilse üstünü tam ekran bir katmanla kapatır. Katman çocuğun ana ekranıdır: izinli uygulamalar, Telefon, kalan süre, çıkış. Bölünmüş ekranda izinli olmayan tek pencere de ekranı kapatır.
2. **Her zaman açık:** telefon uygulaması, arama ekranı ve acil arama; çalan aramada ve kilit ekranında katman çekilir. Süre dolunca da böyledir.
3. **Her zaman kapalı:** Uzaktan Kontrol'ün kendisi. Android ayarları izinli uygulama olarak seçilemez.
4. **Çıkış:** ayrı bir rakam parolası (4–12). Özeti `GuardVault` ile saklanır, beş yanlışta beş dakika beklenir. Parmak izi isteğe bağlıdır ve kapalı başlar; telefonun ekran kilidi kabul edilmez, çünkü çocuk onu biliyor olabilir.
5. **Süre** isteğe bağlıdır, yalnız ekran açıkken işler, telefonun saatinden bağımsızdır, yeniden başlatınca kaldığı yerden sürer.
6. **Gizli izleme yoktur:** hangi uygulamanın ne kadar kullanıldığı kaydedilmez, bilgisayara gönderilmez. "Kullanım erişimi" izni istenmez.
7. Pencere listesi yalnız mod açıkken okunur; içerik okunmaz.

## Değerlendirilen Alternatifler
- **Cihaz sahibi (kiosk):** kesin kilit, ama telefonun sıfırlanması gerekir.
- **Android ekran sabitleme:** tek uygulamayla sınırlı, çıkışı ekran kilidiyle.
- **Samsung Kids:** yalnız Samsung'da var ve bu modu gereksiz kılabilir; denenmedi, elle denenecekler listesinde.
- **Katman yerine etkinlik:** bölünmüş ekranı ve son uygulamaları kapatamaz.

## Sonuçlar
- Kesin bir kilit değildir: güvenli modda hizmet çalışmaz, uygulama kaldırılabilir. Arayüzde ve kılavuzda yazar. Unutulan parolanın çıkışı da budur.
- İzinli bir uygulamanın açtığı başka uygulama (tarayıcı gibi) izinli değilse kapanır.
- Hızlı ayarlar açılabilir; oradan açılan ayar ekranı kapatılır.
- Etkilenen projeler: `mobile-app` (`agent-core/child`, `mobile/child`), `rc_ui` metinleri.
