# ADR-0099: Dijital denge ayrı kurulan eklentidir

- **Durum:** Kabul
- **Tarih:** 2026-12-28
- **Karar veren:** Kullanıcı (ayrı depo, Güvenlik ağı kalıbında eklenti, 6.5.0); ayrıntılar öneri

## Bağlam
Dijital denge (ADR-0068 – 0084, 0090) ajanın ve uygulamanın içindeydi. Güvenlik ağı ([ADR-0085](0085-network-guard-bridge.md), [0086](0086-network-guard-screens.md)) ayrı depo, ayrı motor ve ayrı ekran paketiyle geliştiriliyor; aynı düzen isteniyor.

## Karar
1. Motor, ekranlar ve telefonun çocuk modu [digital-balance](https://github.com/ismail-cankaya/digital-balance) deposundadır; 6.4.3'teki hâl 1.0.0'dır. İki depo birbirinin iç kodunu kullanmaz, arada [sözleşme](../../protocol/digitalbalance/README.md) vardır.
2. **Ajanda kalan:** eşleşme, yetki, ebeveyn parolası, onay anahtarları, deneme sayacı (`internal/parent`), denetim günlüğü ve köprü (`internal/digitalbalance`). `balance.*` istekleri biçim değiştirmeden motora iletilir; eski kumandalar çalışır.
3. **Geçiş:** köprü ilk bağlantıda eski tabloları motora bir kez yollar. Buradaki kopya silinmez: 6.4.3'e dönülebilir. Parola yerinden oynamaz.
4. **Yönetici Modu koruması** (sınırlı kişinin kendi parolası yetmez) motor dursa da sürer: hesapların son durumu `balance-accounts.json`'da durur, taşınmadıysa eski tablolardan okunur. Motor kaldırılınca sınır da koruma da kalkar.
5. **Kurulum:** bilgisayarda Cihazlar → Dijital denge ya da Ayarlar → Bu PC'ye erişim → Dijital denge. Motor kurulu değilken de bölüm eşli cihazlarda görünür ve nasıl kurulacağını yazar (6.5.1); uzaktan kurulmaz. Sürüm, adres ve SHA-256 `driversetup/balance.go`'da sabittir.
6. **Ekranlar** `digital_balance_ui`, çocuk modu `digital_balance_phone` paketinden, sabit commit ile alınır. Ekranların `rc_ui`'ye bağları şöyle çözüldü:
   - Bağlantı, Yönetici Modu penceresi, onay anahtarı, hata metni, kurulum: paketin dar arayüzleri (`BalanceHost`, `BalanceInstaller`, `ChildModePhone`); `rc_ui` ve uygulamalar uygular.
   - Satır, kart, seçici gibi küçük parçalar pakete kopyalandı.
   - Renk ve yazı `Theme`'den, metinler paketin kendi dosyalarından gelir.
7. **Çocuk modu** erişilebilirlik hizmetini, veri klasörünü, parola kasasını ve dili uygulamadan ister (`RcChildMode`, adı manifestte). `child-mode.json` ve parola dosyası aynı yerdedir.

## Değerlendirilen Alternatifler
- **Paketi `rc_ui`'ye bağlamak:** döngüsel bağımlılık.
- **Motoru uygulamanın kurulumuna koymak:** istemeyene de inerdi; Güvenlik ağından farklı bir yol olurdu.
- **Çocuk modu için ayrı APK:** ikinci bir erişilebilirlik izni isterdi.

## Sonuçlar
- Olumlu: dijital denge kendi başına sürümlenir; motorun hatası ajanı düşürmez.
- **Sınır:** 6.5.0'a geçen bilgisayarda motor kurulana kadar sınırlar uygulanmaz; sayfa bunu yazar.
- **Sınır:** ajan iki dakikadan uzun durursa sayaç durur ve kararan ekran açılır.
- **Maliyet:** oturum, kanal ve klasör koruma kodu iki depodadır.
- ADR-0068 – 0084 ve 0090'daki davranış kararları geçerlidir; kodun yeri değişti.
- Etkilenen projeler: hepsi.
