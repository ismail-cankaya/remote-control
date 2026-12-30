# ADR-0071: "Şimdi çocuk kullanıyor"

- **Durum:** Kabul (5.6.2)
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (düğme olsun, kendi süresi sayılmasın); ayrıntılar öneridir

## Bağlam
[Ortak hesapta](0070-shared-account-and-parent-password.md) çocuk ve ebeveyn aynı Windows hesabını kullanır. Sayaç kimin oturduğunu bilemez; ebeveynin süresi çocuğun hakkından gidiyor.

## Karar
1. Ortak hesapta **Benim sürem sayılmasın** açılabilir; varsayılan kapalıdır. Açılınca hesapta "ebeveyn kullanıyor" sayılır: süre işlemez, hiçbir sınır ve kullanım saati uygulanmaz.
2. **Şimdi çocuk kullanıyor** açılınca süre işler. Açmak bir kısıttır, Yönetici Modu istemez (sıkı modda telefondan ister). Kapatmak Yönetici Modu ister.
3. Uygulamadan, tepsi menüsünden ve telefonun hızlı ayarlar düğmesinden açılır. Tepsi ve telefon düğmesi kapatmaz: tepsi sayfayı açar, parola orada sorulur.
4. Durum saklanır: yeniden başlatma, kilit ve uyku değiştirmez. Çocuk bilgisayarı yeniden başlatarak kurtulamaz.
5. Kararan ekranda **Ben kullanıyorum** seçilirse kapanır; 30 dakikalık sınır (ADR-0070 §12) bu hesapta geçmez.
6. Açılınca bilgisayarın başında açılmış Yönetici Modu kapanır; telefonunki sürer.
7. Ortaklık kalkınca kip de kalkar.
8. *(6.6.3)* Arayüzdeki adı **Kardeşime verdim**, kapatmanınki **Geri aldım**. **Bu hesabı kardeşim de kullanıyor** ayarı ortak hesabı, bu kipi ve profil bağını tek adımda kurar; kurallar değişmedi. *(7.0.0)* Adlar **Birine ver**, **Geri al** ve **Bu hesabı başkası da kullanıyor** oldu ([ADR-0101](0101-supervised-people.md)).

## Değerlendirilen Alternatifler
- **Her kilit açılışında "Kim kullanıyor?" sormak:** unutulmaz ama ebeveyni günde defalarca durdurur ve çocuk "ebeveyn" diyebilir; parola sorulursa her kilitte parola yazılır. Elendi.
- **Kamera ya da yazma biçiminden tanımak:** gizli izlemeye yaklaşır, yanılır. Elendi.
- **Belirli süre sonra kendiliğinden kapanmak:** çocuk bekleyerek sınırdan çıkardı. Elendi.

## Sonuçlar
- Olumlu: ebeveynin süresi çocuğun hakkından gitmez.
- **Sınır:** açmak unutulursa çocuğa sınır uygulanmaz; ayarın altında yazar. Unutma riski yoksa özellik kapalı bırakılır ve süre hep işler.
- Etkilenen projeler: `windows-agent`, `rc_core`, `rc_ui`, `desktop-app`, `mobile-app`, `protocol`.
