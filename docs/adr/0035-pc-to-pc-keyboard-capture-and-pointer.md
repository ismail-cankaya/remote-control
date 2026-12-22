# ADR-0035: PC'den PC'ye kontrol: klavye yakalama, imleç ve tam ekran

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-22
- **Karar veren:** Kullanıcı (2026-12-22)

## Bağlam
Faz 8'de masaüstü uygulaması başka bir Windows PC'yi kontrol edecek. Panel, dosyalar, ekran yayını ve fare/klavye eşlemesi platformdan bağımsız yazıldığı için büyük ölçüde hazır; ama iki PC arasında henüz denenmedi. Kullanıcının isteği (2026-12-22): kontroller **sanal makinedeki kontroller gibi** olsun (VirtualBox/VMware penceresi). Koddaki eksikler:

- **Sistem kısayolları yerelde kalıyor.** Tuşlar Flutter'ın odak sisteminden okunuyor. Win, Alt+Tab, Alt+Esc, Ctrl+Esc ve Alt+F4 önce yerel Windows'a gider.
- **Tam ekran masaüstünde pencereyi büyütmüyor.** `_setFull` yalnız `SystemChrome` çağırır; Windows penceresine etkisi yoktur.
- **İki imleç görünür.** Ajan imleci görüntüye çizer (`draw_mouse=1`), yerel imleç de üstünde durur.
- **Farenin yan düğmeleri (Geri/İleri) aktarılmıyor;** protokolde yalnız `left`, `right`, `middle` var.
- **PC, keşif listesinde kendini de görüyor.** Kendi ekranını kontrol ederse gönderilen her tuş yeniden yakalanıp gönderilir (sonsuz döngü).

## Karar
1. **Klavye yakalama:** `desktop-app/windows/runner` içinde C++ ile düşük seviyeli klavye kancası (`WH_KEYBOARD_LL`).
   - Kanca kendi iş parçacığında çalışır; Dart'ın ya da arayüzün takılması bütün PC'nin klavyesini yavaşlatmaz. Kancada yalnız "yut ve kuyruğa koy" kararı verilir; tuşlar bir platform kanalıyla Dart'a gider.
   - `rc_ui` yalnız soyut bir arayüz görür (`DesktopShell`: yakalama ve tam ekran; `desktop-app` sağlar, telefonda yoktur).
2. **Ne zaman etkin:** yalnız hedef Windows iken, yayın sürerken, pencere ön planda ve görüntü alanı odaktayken. Sanal makinedeki gibi **görüntüye tıklayınca** başlar (tıklama karşıya da gider); tam ekrana geçince kendiliğinden başlar.
   - Kanca, ön plandaki pencerenin bizim penceremiz olduğunu her tuşta kendisi de denetler.
   - Odak kaybında, pencere/iletişim kutusu açılınca, kopmada ve bırakmada karşıya `releaseAll` gider; takılı tuş kalmaz.
   - Uygulama kapanırsa ya da çökerse Windows kancayı kendiliğinden kaldırır.
3. **Bırakma (ana tuş):** **sağ Ctrl**'ye tek başına basıp bırakmak yakalamayı bırakır (VirtualBox'taki gibi); başka tuşla birlikte basılırsa normal sağ Ctrl olarak karşıya gider. Sağ Ctrl'si olmayan klavyeler için `Ctrl+Alt+Shift+K` aynı işi yapar. Üst çubukta durum simgesi, düğme ve "Bırakmak için sağ Ctrl" ipucu bulunur. Bırakma tuşu karşıya gönderilmez. VMware'in `Ctrl+Alt`'ı seçilmedi: Türkçe klavyede AltGr ile karışır. Yakalama kapalıyken bugünkü davranış geçerlidir: normal tuşlar gider, sistem kısayolları yerelde kalır.
4. **Tuş ayrıntıları:**
   - Türkçe düzende AltGr'nin ürettiği sahte sol Ctrl gönderilmez; karşı PC kendi AltGr'sini üretir.
   - Tuş tablosunda olmayan tuşlar (ses, medya, parlaklık) yerelde çalışmaya devam eder.
   - Ajanın `SendInput` girişine bir işaret (`dwExtraInfo`) konur; kanca işaretli tuşları yakalamaz ve göndermez. İki PC'nin birbirini izlediği durumda klavye döngüsünü önler. Bedeli: telefon → PC A → PC B zincirinde, yakalama açıkken telefonun tuşları B'ye geçmez.
5. **Yakalanamayanlar:** Ctrl+Alt+Del ve Win+L'yi Windows uygulamalara bırakmaz; ikisi de yerel PC'de çalışır. Sanal makinedeki gibi üst çubuğa iki düğme konur:
   - **Kilitle:** karşı PC'yi kilitler (mevcut eylem).
   - **Ctrl+Alt+Del gönder:** servis `SendSAS` çağırır. Windows bunu yalnız `SoftwareSASGeneration` ilkesi açıkken kabul eder; bu bir güvenlik ayarı olduğu için kontrol edilen PC'nin "Bu cihaz" ekranında, varsayılanı **kapalı** bir izinle açılır. İzin yoksa düğme nedenini söyler.
6. **İmleç:** görüntü alanında yerel imleç gizlenir, yalnız karşı PC'nin görüntüdeki imleci görünür. Yakalama kapalıyken yerel imleç geri gelir. Gecikme demoda rahatsız ederse aşağıdaki "imleç şekli" seçeneği ayrı bir iş olarak ele alınır.
7. **Yan düğmeler:** `button` olayına `back` ve `forward` eklenir. Tanımayan eski ajan ve Android sessizce yok sayar (protokol §10); sürüm artmaz.
8. **Tam ekran:** aynı yerel kanal pencereyi kenarlıksız olarak bulunduğu monitöre yayar ve eski boyutuna döndürür. PC'den kontrolde ekrandaki özel tuş çubuğu gösterilmez. Tam ekranda üst çubuk gizlenir, imleç ekranın üst kenarına gelince açılır (sanal makinedeki gibi).
9. **Kendine bağlanma engellenir:** masaüstü uygulaması yerel ajanın kimliğini yönetim kanalından alır (yeni alan), keşif listesinden çıkarır ve bu kimlikle ekran yayını başlatmaz.

## Değerlendirilen Alternatifler
- **Kancayı Dart FFI ile kurmak:** C++ gerekmez; ama kanca arayüzün iş parçacığına bağlanır ve uygulamadaki her takılma bütün sistemin klavyesinde hissedilir. Windows geciken kancayı sessizce kaldırabilir.
- **`RegisterHotKey`:** her birleşimi ayrı kaydetmek gerekir; Alt+Tab ve tek başına Win gibi sistemin ayırdığı kısayollar alınamaz.
- **Hazır paket:** yeni bağımlılık; odak, AltGr ve döngü kuralları yine bize kalır.
- **Yalnız tam ekranda yakalama:** pencere kipinde kısayolların nereye gideceği belirsizleşir; görünür durum simgesi yeterli.
- **İmleç şeklini ayrıca göndermek (yerel imleç uzaktakinin şeklini alır):** imleç hissi gecikmesiz olur; RDP benzeri araçların yolu. Ama ajan, yardımcı, protokol ve kumandada değişiklik ister. Önce gerçek gecikme görülecek.

## Sonuçlar
- Olumlu: karşı PC, başındaymış gibi klavyeyle kullanılabilir; ajan tarafındaki değişiklik sınırlı kalır; telefon kumandası etkilenmez.
- Olumsuz / maliyet:
  - `desktop-app` ilk kez kendi yerel C++ kodunu taşır; kancanın Windows'la etkileşimi elle denenir, karar mantığı ayrı ve testli tutulur.
  - Klavye kancası antivirüslere tuş kaydedici gibi görünebilir; bu risk zaten vardı ([ADR-0015](0015-no-paid-code-signing.md)).
  - `flutter_webrtc` görüntüyü büyük olasılıkla işlemciyle çözer; yüksek çözünürlükte maliyeti bu fazda ölçülür.
- Etkilenen projeler: `desktop-app` (runner, kanal), `packages/rc_ui` (ekran görünümü, keşif), `packages/rc_core` (yönetim kanalı), `windows-agent` (yan düğmeler, giriş işareti, kimlik alanı, Ctrl+Alt+Del ve izni), `protocol`.
