# ADR-0085: Güvenlik ağı köprüsü

- **Durum:** Kabul
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (plan onaylı); ayrıntılar öneri

## Bağlam
Seçilen siteleri kapatan motor [ayrı bir depoda](https://github.com/ismail-cankaya/network-guard) geliştirilir ve yalnız denetlenecek cihaza kurulur. Eşleşme, şifreli bağlantı, parola denetimi ve bildirimler ise burada zaten vardır; ikinci kez yazılmamalı.

## Karar
1. Ajan motora yerel bir kanaldan bağlanır ve `netguard.*` isteklerini iletir. İki depo birbirinin kodunu kullanmaz; aradaki sözleşme sürüm numaralıdır, örnek mesajlar `protocol/netguard/` altına belirli bir commit'ten kopyalanır ve köprünün testi onlarla koşar.
2. Kimliği (`from`) hep ajan yazar; kumandanın gönderdiği kimliğe ve cihaz adına bakılmaz.
3. Windows'ta kanalın sunucusu SYSTEM değilse bağlantı kesilir. Ağa yeni kapı açılmaz.
4. Kurallara erişmek bağlantı başına kanıt ister: ebeveyn parolası, yoksa Windows yöneticisinin parolası, ya da telefonun parmak iziyle açılan onay anahtarı (ADR-0076). 10 dakika kullanılmayınca biter. Açık Yönetici Modu yetmez; beş yanlışta beklemeyi mevcut sayaç uygular.
5. İlk yönetici cihazın başında parolayla seçilir, görevi yönetici devredebilir. Eşleşmesi kaldırılan kumandanın görevi biter.
6. Sürümler uyuşmazsa istek iletilmez, motorun eski kuralları çalışır, durum hangisinin güncelleneceğini söyler.
7. Motor 90 saniye bulunamazsa ya da kaldırılırsa yöneticinin telefonuna bildirim gider. Bunun için ajan yalnız yöneticilerin kimliğini `netguard.json`'da tutar; kurallar bu tarafta saklanmaz.
8. Denetim günlüğüne site adı yazılmaz: günlüğü yönetici olmayan da okuyabilir.

## Değerlendirilen Alternatifler
- **Motoru ajanın içine koymak:** sorunu olan bir DNS denetimi uzaktan kontrolü de düşürürdü; istemeyen de indirmiş olurdu.
- **Kumandanın motora doğrudan bağlanması:** ikinci bir eşleşme, sertifika ve ağ kapısı gerekirdi.
- **Kanıt yerine Yönetici Modu:** bilgisayarı yönetmek için açılan kip, kuralları da açardı.

## Sonuçlar
- Olumlu: motor güncellenince ajanın güncellenmesi gerekmez; bilinmeyen alanlar olduğu gibi geçer.
- **Sınır:** SYSTEM yetkisi olan bir program kanala bağlanabilir; Windows yöneticisi zaten motoru da kaldırabilir.
- **Sınır:** durdu bildirimi ajan çalışırken gider; ikisi birden kapatılırsa telefon yalnız bilgisayara ulaşamadığını görür.
- Etkilenen projeler: `windows-agent`, `mobile-app` (bildirim), `protocol`.
