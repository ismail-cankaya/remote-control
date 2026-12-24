# ADR-0087: Android'de Güvenlik ağı köprüsü

- **Durum:** Kabul
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (plan onaylı); ayrıntılar öneri

## Bağlam
Telefon da denetlenebilsin istendi. Motor ayrı bir APK'dır ([network-guard ADR-0020](https://github.com/ismail-cankaya/network-guard/blob/feature/0.7-android-engine/docs/adr/0020-android-engine.md)). Windows'taki köprünün (ADR-0085) dayandığı üç şey telefonda yok: yönetici hesabı, denetim günlüğü ve uyarı yolu.

## Karar
1. Köprü `agent-core`'dadır ve Windows'takiyle aynı davranır: aynı metotlar, aynı hatalar, on dakikalık kanıt, 90 saniye sonra "durdu".
2. Motora Binder ile bağlanılır. Motor çağıranın, uygulama motorun imzasını denetler; ikisi aynı anahtarla imzalanır.
3. **Parola:** ilk kez telefonun başında, Güvenlik ağı sayfasında konur (`netguard.password`, yalnız yerel). Tuzlu özeti saklanır. Beş yanlışta beş dakika beklenir; ajanı yeniden başlatmak ya da saati değiştirmek beklemeyi kısaltmaz. Değiştirince kayıtlı parmak izi anahtarları silinir.
4. **Unutulan parola:** motor kaldırılınca parola da silinir. Yöneticiye "kaldırıldı" bildirimi gittiği için gizlice yapılamaz.
5. **Denetim günlüğü:** kural, yönetici ve parola işlemleri telefonda tutulur, sayfadan okunur (`netguard.audit`). Site adı yazılmaz. Yazılamıyorsa işlem yapılmaz.
6. **Bildirim:** Android ajanı da `/alerts` verir, yalnız `guard` türü ve yalnız yöneticilere.
7. Gönderilmeyi bekleyen değişiklikler ve ortak cihazlar kumandada şifreli depoda durur.

## Değerlendirilen Alternatifler
- **Telefonun ekran kilidini parola saymak:** çocuk kendi telefonunun kilidini bilir.
- **Bildirimi bildirim yansıtmayla yollamak:** o paylaşım telefonda kapatılabilir ve yöneticiye özgü değildir.

## Sonuçlar
- **Sınır:** uzaktan kontrol kapatılırsa telefona ulaşılamaz ve bildirim gitmez; motor kuralları uygulamayı sürdürür.
- **Sınır:** yönetici bir bilgisayarsa bildirim gelmez, durum sayfada görünür.
- Etkilenen projeler: `mobile-app`, `rc_ui`, `protocol`.
