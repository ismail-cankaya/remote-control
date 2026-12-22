# ADR-0039: Bildirim yansıtma (telefon bildirimleri PC'de)

- **Durum:** Kabul (2026-12-22, kullanıcı: "Onaylıyorum, başla")
- **Tarih:** 2026-12-22
- **Karar veren:** Kullanıcı

## Bağlam
Kullanıcı Faz 12 için bildirim yansıtmayı seçti. Beklenen: telefona gelen bildirimi bilgisayarda görmek.

Kısıtlar:
- **Android özel erişim ister.** Bildirimleri yalnız `NotificationListenerService` okur; kullanıcı erişimi Ayarlar'dan verir. İş profilinde çalışan ve Android 10 ve altındaki düşük bellekli telefonlardaki dinleyiciler çalışmaz ([NotificationListenerService](https://developer.android.com/reference/android/service/notification/NotificationListenerService)).
- **Android 15 doğrulama kodlarını gizler.** Tek kullanımlık kod bulunan bildirimin içeriği güvenilmeyen dinleyiciye verilmez ([Android 15 değişiklikleri](https://developer.android.com/about/versions/15/behavior-changes-all)). Daha eski sürümlerde kod gelir.
- **APK mağaza dışından kuruluyor.** Android'in bu tür uygulamalarda bildirim erişimini "kısıtlı ayar" diye engelleyip engellemediği doğrulanamadı: destek sayfası bulut ortamından açılmıyor. Telefonda denenecek.
- **Bağlantıyı PC kurar.** Telefondaki ajan kumandanın bağlanmasını bekler. Bugün masaüstü uygulaması yalnız açık cihaz sayfası için bağlantı tutar ve pencere kapanınca program biter. Bildirim almak için bağlantı arka planda sürmelidir.
- **Windows'ta gösterim.** Paketlenmemiş uygulamada zengin bildirim için Başlat menüsünde kimlikli kısayol gerekir ([AppUserModelID](https://learn.microsoft.com/windows/win32/shell/enable-desktop-toast-with-appusermodelid)). `Shell_NotifyIcon` için belgede böyle bir şart yoktur; görev çubuğunda simge ister, başlık 63, metin 255 karakterle sınırlıdır ([NOTIFYICONDATAW](https://learn.microsoft.com/windows/win32/api/shellapi/ns-shellapi-notifyicondataw)).

## Karar
1. **Yön: yalnız telefon → Windows PC.** Telefonun gerçek bildirimleri. PC bildirimlerini telefona, telefondan telefona yansıtma yoktur.
2. **İki anahtar, ikisi de başta kapalı.**
   - Telefonda **Bildirim paylaşımı**: Android erişim izniyle birlikte açılır; kapalıyken ajan hiçbir kumandaya bildirim vermez.
   - PC'de telefon başına **Bildirimleri bu PC'de göster**. Eşleşmiş ama istemeyen PC'ye bildirim gitmez.
3. **PC arka planda bağlı kalır.** Bir telefon için yansıtma açıksa masaüstü uygulaması bağlantıyı sürdürür (ADR-0034 aralıklarıyla). Pencere kapatılınca uygulama kapanmaz, bildirim alanına (saat yanı) iner; simgenin menüsünde **Aç** ve **Çıkış** vardır. Yansıtma kapalıyken pencere bugünkü gibi kapanır. **Windows açılınca başlat** ayrı ayardır, başta kapalıdır.
4. **İçerik:** uygulama adı ve simgesi, başlık, metin (en çok 4 KiB; fazlası "…" ile kesilir), zaman. Bildirimdeki resim ve düğmeler aktarılmaz.
5. **Süzme telefonda yapılır.** Gönderilmeyenler: uygulamanın "gizli" (`VISIBILITY_SECRET`) dedikleri, süren bildirimler (müzik, indirme, arama), grup özetleri ve kendi bildirimlerimiz. Sessiz bildirimler listede görünür, PC'de uyarı çıkarmaz. Telefonda **uygulama başına kapatma** listesi vardır.
6. **PC'den kapatma var, yanıtlama yok.** Bildirimin **Kapat** düğmesi onu telefonda da kapatır; telefonda kapatılan PC listesinden düşer. Mesaja PC'den yanıt vermek sonraki adıma bırakılır.
7. **Gösterim.** Windows uyarısı `Shell_NotifyIcon` ile çıkar; Rahatsız Etmeyin açıksa çıkmaz (`NIIF_RESPECT_QUIET_TIME`). Tıklayınca telefonun yeni **Bildirimler** bölümü açılır. Kısa sürede çok bildirim gelirse tek uyarıda toplanır. **Uyarıda içeriği gizle** ayarı yalnız uygulama adını gösterir.
8. **İçerik iz bırakmaz.** Bildirim metni günlüğe, hata iletisine ve diske yazılmaz. Geçmiş tutulmaz: liste telefonda o an açık olan bildirimlerdir.
9. **Protokol:** `notification.subscribe`, `notification.list`, `notification.dismiss`, `notification.icons`; olaylar `notification.posted` ve `notification.removed` yalnız abone olan bağlantıya gider. Yetenek `notification.read`; Windows ajanı `unsupported` bildirir, protokol sürümü artmaz.

## Değerlendirilen Alternatifler
- **PC servisinin bağlanması:** uygulama kapalıyken de çalışır; ama servis oturumsuz çalışır, telefonun anahtarı kullanıcı profilindedir ve bildirim oturumda gösterilmelidir. Ajan ile kumanda rolleri karışır.
- **Yalnız uygulama penceresi açıkken göstermek:** en az iş; ama pencere kapalıyken bildirim kaçar, özelliğin faydası azalır.
- **Zengin Windows bildirimi (toast):** uygulama simgesi ve düğme gösterir; kurulumda kimlikli kısayol ve WinRT kodu ister. İlk sürümde metin yeter, sonra geçilebilir.
- **PC'den yanıt:** bildirimin yanıt eylemi uygulamadan uygulamaya değişir; yanlış kişiye yanıt riski ayrıca tasarlanmalı.
- **Doğrulama kodlarını göstermek için eşlik eden cihaz ilişkisi (companion device):** Android'in koruma önlemini aşmak olur; önerilmez.

## Sonuçlar
- Olumlu: telefona bakmadan bildirim görülür; bulut kullanılmaz, var olan TLS bağlantısından geçer.
- Olumsuz / maliyet: telefonda yeni ve geniş bir izin gerekir. Masaüstü uygulaması arka planda çalışır. Açık bağlantının telefonun piline etkisi ölçülmelidir.
- Risk: Android 14 ve altında banka ve doğrulama kodları da PC'ye gelir. Bu yüzden iki anahtar başta kapalıdır, uygulama başına kapatma vardır.
- Etkilenen projeler: `mobile-app`, `desktop-app`, `protocol`, `packages/rc_core`, `packages/rc_ui`; `windows-agent` yalnız yeteneği bildirir.
