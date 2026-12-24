# ADR-0086: Güvenlik ağı ekranları sabit sürümle alınır

- **Durum:** Kabul
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (plan onaylı); ayrıntılar öneri

## Bağlam
Güvenlik ağının ekranları kurallarıyla birlikte network-guard deposunda değişir ([oradaki ADR-0012](https://github.com/ismail-cankaya/network-guard/blob/feature/0.3-management-screens/docs/adr/0012-screens-package.md)). Uygulama onları çalışırken indiremez.

## Karar
1. `rc_ui`, `netguard_ui` paketini git'ten tam commit kimliğiyle alır. Dal adı yazılmaz: aynı kaynak her zaman aynı uygulamayı üretir.
2. `rc_ui` yalnız üç şey verir: isteği ileten bağlantı, telefonun onay anahtarı (ADR-0076) ve bildirim önerisi. İçeriği `rc_core` çözmez.
3. Bölüm, cihaz `netguard` yeteneğini bildirince görünür; motor kurulu değilse hiçbir yerde görünmez. Yöneticiyi seçme bilgisayarın Ayarlar → Bu PC'ye erişim sayfasındadır.
4. Sayfa kapanınca kanıt bırakılır; her açılış parmak izi ya da parola ister. Sıkı mod bölümü kapatmaz, çünkü bölüm kanıtını kendisi sorar.

## Değerlendirilen Alternatifler
- **git alt modülü:** derleyen herkesin ayrıca indirmesi gerekirdi.
- **Kopyalamak:** iki kopya birbirinden uzaklaşırdı.

## Sonuçlar
- **Sınır:** uygulamayı derlemek için GitHub'a bir kez erişmek gerekir.
- **Sınır:** yeni ekranlar, commit burada yükseltilince gelir.
- Etkilenen projeler: `rc_core`, `rc_ui`, `desktop-app`.
