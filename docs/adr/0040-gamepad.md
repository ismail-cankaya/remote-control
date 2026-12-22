# ADR-0040: Telefonu PC'de oyun kolu olarak kullanma

- **Durum:** Kabul
- **Tarih:** 2026-12-22
- **Karar veren:** Kullanıcı (2026-12-22: önce VIIPER, yedek ViGEmBus; Uçuş ve Dövüş / klasik profilleri de var; makro yok; PC'deki sürücü denemesi kodlamadan sonra)
- **Güncelleme:** 7. maddenin yerine [ADR-0044](0044-gamepad-driver-setup.md) geçti: sürücü isteğe bağlı olarak kurulumda ya da ayarlardan kurulur.

## Bağlam
Kullanıcı Faz 13 için gamepad'i seçti ("Gamepad'e geçelim"); ardından güncel bir sürücü sordu ve "pc remote uygulamasındaki gibi oyunlara özel kontroller olsun gamepad eyme direksiyon vb gibi" dedi. Beklenti şöyle yorumlandı: PC'nin ya da televizyonun karşısındaki kullanıcı, telefonun dokunmatik ekranını oyun kolu olarak kullanır ve oyun onu gerçek bir kol gibi görür.

**Sürücü gerekiyor mu?** Pratikte evet. Oyunların çoğu kolu XInput'tan okur ve Windows dışarıdan sanal XInput kolu eklemek için desteklenen bir arayüz sunmaz ([libvirtualhid](https://github.com/LizardByte/libvirtualhid): "Microsoft does not provide a supported public virtual-XInput driver API"). Sürücüsüz iki yol var:

- **Klavye ve fareye çevirmek:** sürücü istemez, bugünkü giriş koduyla yapılabilir. Ama çubuk ve tetik kademesi, titreşim yoktur; oyun kol görmez, yalnız klavyeyle oynanan oyunlarda ve oyun başına eşlemeyle işe yarar.
- **Windows `InputInjector`:** sanal kol ekleyebilir, ama kısıtlı `inputInjectionBrokered` yetkisini uygulama paketi bildirimiyle ister ([belge](https://github.com/MicrosoftDocs/winrt-api/tree/docs/windows.ui.input.preview.injection)). Uygulamamız paketli değil (ADR-0032). XInput oyunlarının bu kolu görüp görmediği belgede yazmıyor.

**Kendi sürücümüz** uygun değil: Windows'un sanal HID çatısı çekirdek sürücüsü yazmayı ([VHF](https://github.com/MicrosoftDocs/windows-driver-docs/blob/staging/windows-driver-docs-pr/hid/virtual-hid-framework--vhf-.md)), Microsoft imzası da ücretli sertifikalı bir geliştirici hesabını gerektirir ([imza şartları](https://github.com/MicrosoftDocs/windows-driver-docs/blob/staging/windows-driver-docs-pr/dashboard/code-signing-reqs.md); ADR-0015 ile çelişir).

**Hazır sürücüler** (22 Aralık 2026'da bakıldı):

| | [ViGEmBus](https://github.com/nefarius/ViGEmBus) 1.22.0 | [usbip-win2](https://github.com/vadimgrn/usbip-win2) 0.9.8.1 + [VIIPER](https://github.com/Alia5/VIIPER) 0.10.1 | [libvirtualhid](https://github.com/LizardByte/libvirtualhid) / Virtual HID Driver |
|---|---|---|---|
| Bakım | **Yok.** Kasım 2023'te arşivlendi; neden marka anlaşmazlığı, açık değil | Sürüyor (Eylül ve Aralık 2026) | Sürüyor |
| Tür | Çekirdek | Çekirdek, genel amaçlı USB aktarımı | Kullanıcı kipi |
| İmza | Microsoft imzalı olduğu bildiriliyor (WHQL; 1.22.0 için kaynağından doğrulanamadı) | Microsoft imzalı; sürüme göre değişiyor | Yayımlanan kurulumunki doğrulanamadı |
| Lisans | BSD-3; istemci MIT | Sürücü BSD-2; VIIPER sunucusu GPL-3, TCP üzerinden kullanan uygulama GPL olmak zorunda değil (libVIIPER'a bağlanan zorunda) | Kitaplık MIT; sürücü kendi lisansıyla ve **ücretli**: yaklaşık 15 $/yıl ya da 50 $ tek sefer, kol açılırken internetten lisans denetimi |
| Xbox 360 kolu, titreşim | Var | Var | Xbox 360 var; titreşime bakılmadı |
| Bilinen sorun | Yeni Windows sürümü bozarsa düzeltilmez. 1.21.442 ve öncesinin güncelleyicisi artık geliştiricinin olmayan adreslere bağlanıyor | Son sürümlerde bellek bozulması ve mavi ekran hataları çıktı, düzeltildi ([sürüm notları](https://github.com/vadimgrn/usbip-win2/releases)). 0.9.8.1 notları yeni hata olasılığını söylüyor; Windows 10 22H2'de çalışmadığını bildiren açık kayıt var ([#218](https://github.com/vadimgrn/usbip-win2/issues/218)). Kurulum yönetici izni ve yeniden başlatma ister | İnternetsiz evde çalışmayabilir |

**VIIPER nasıl çalışır:** ayrı bir `viiper.exe` sunucusudur; uygulama ona TCP ile kol durumu yollar, o da kolu usbip-win2 sürücüsüyle USB aygıtı gibi bağlar. Veri akışı kesilince kolu yaklaşık 5 saniyede kendisi kaldırır ([API](https://github.com/Alia5/VIIPER/blob/main/docs/api/overview.md)). Varsayılan adresleri `:3241` ve `:3242`'dir; bu yazım bütün ağ arayüzlerini dinlediği anlamına gelebilir.

HIDMaestro da var: kendi imzaladığı sertifikayı kullanır; bilgisayarın sertifika güvenini değiştirebileceği için önerilmez. Nefarius'un ticari ardılı VirtualPad'in fiyatı bulunamadı.

**Örnek uygulama: Monect PC Remote.** Resmî sayfaları bulut ortamından açılmadı. İkincil kaynaklara göre yarışta telefonu eğerek direksiyon, nişancı oyunlarında jiroskopla nişan ve kendi düzenini yapma var ([inceleme](https://www.tenorshare.com/reviews/monect-review.html), [makale](https://www.researchgate.net/publication/392462562_MONECT_PC_Remote_Gaming_Redefined_and_Shaping_the_Future_of_Gaming_Experience_with_Virtual_Remote_Layouts)). Yalnız fikir alınır; düzen dosyası, görsel ve ad kopyalanmaz.

**Hile korumaları.** Bazıları sanal kolu reddeder, bazıları sanal kol yapan program çalışırken oyunu açmaz ([x360ce](https://github.com/x360ce/x360ce/wiki/Help.v4)). Valorant'ın (Vanguard) ViGEmBus kuruluyken açılmadığını yalnız kaynaksız bir proje sayfası söylüyor; Riot, Epic veya FACEIT'in resmî açıklaması bulunamadı. Bu ADR hiçbir oyunun izin verdiğini varsaymaz.

**Doğrulanamayanlar:** VIIPER'ın ağda hangi arayüzü dinlediği, bir oyunda kolun göründüğü ve hile korumalarının VIIPER'a tepkisi doğrulanmadı. ViGEmBus'ın resmî kapanış açıklaması bulut ortamından açılmadı, yalnız arama özeti görüldü. ViGEmBus'ın ya da usbip-win2'nin Microsoft'un engellenen sürücüler listesinde olup olmadığına bakılamadı. İkisi de PC'de kurulumdan önce denetlenecek (plan Task 1).

## Karar
1. **Ne:** telefonda yatay, tam ekran dokunmatik kol. PC'de sanal **Xbox 360** kolu görünür: iki çubuk, yön tuşları, A/B/X/Y, LB/RB, LT/RT, çubuk basma, Start/Back. Oyunun titreşimi telefona gelir. Ekran yayını açılmaz; oyun PC'nin kendi ekranında oynanır.
2. **Oyunlara özel profiller.** Hepsi aynı Xbox kolunu sürer, yalnız telefondaki yüzey değişir; böylece her oyunda ayrı PC desteği gerekmez:
   - **Genel:** bütün düğmeler.
   - **Yarış:** telefonu direksiyon gibi eğmek sol çubuğun yatay eksenidir; gaz ve fren parmağı kaydırdıkça artan pedallar (RT/LT), vites ve el freni düğmeleri. En büyük açı, ölü bölge ve **ortala** düğmesi.
   - **Nişancı:** telefonu çevirmek sağ çubuğu oynatır; yalnız nişan düğmesi basılıyken ya da hep açık seçilir. Dikey ve yatay hassasiyet, ters eksen.
   - **Uçuş:** iki eksende eğme ve bırakılınca yerinde kalan gaz kolu.
   - **Dövüş / klasik:** büyük yön tuşları ve altı büyük düğme.
3. **Kendi düzenin.** Hazır profil kopyalanır; düğmelerin yeri, boyutu, saydamlığı ve hassasiyeti değiştirilir, istenmeyen düğme gizlenir, düzen **oyun adıyla** kaydedilir. Hazır profiller silinmez, **ilk hâline döndür** vardır. Düzenler telefonda durur. Makro (tek dokunuşla tuş dizisi) yoktur: çevrim içi oyunlarda yaptırım riskini artırır.
4. **Hareket algılayıcı** Android'den kendi Kotlin kodumuzla okunur, yeni paket gerekmez. Yalnız kol ekranı açıkken çalışır. Algılayıcısı olmayan telefonda profil dokunmatik çubukla çalışır.
5. **Sürücü: önce VIIPER + usbip-win2, yedek ViGEmBus 1.22.0.** Gerekçe: birincisinin bakımı sürüyor. Bedeli: daha yeni ve daha geniş bir çekirdek sürücüsü, son sürümlerinde düzeltilmiş mavi ekran hataları. Sürücüye giden kod tek arayüzün (`gamepad.Backend`) arkasındadır; PC'de hangisi kuruluysa o kullanılır, ikisi de varsa VIIPER. İkisini birden kurmak gerekmez.
6. **VIIPER ile yalnız TCP üzerinden konuşulur**, libVIIPER'a bağlanılmaz ve GPL'li deposundan kod alınmaz; küçük istemciyi kendimiz yazarız. Sunucuyu biz başlatırız: ayrı kapılarda (47811, 47812) ve yalnız `127.0.0.1`'de. Kullanıcının VIIPER'ı oturum açılışında kendiliğinden başlatması gerekmez. Ağa açık kaldığı görülürse kol açılmaz ve nedeni yazılır.
7. **Sürücüyü biz kurmayız ve paketimize koymayız.** Kol sayfası sürücü yoksa bunu söyler ve resmî sayfanın adresini gösterir; kullanıcı PC'de kendisi kurar. Başka hiçbir özellik sürücüye bağlı değildir.
8. **Taşıma: görüntüsüz WebRTC.** Var olan WebSocket üzerinden kurulan, sırasız ve yeniden göndermesiz ayrı DataChannel. Her mesaj kolun **tam durumudur** ve sıra numarası taşır: kayıp paket sonrakiyle telafi edilir, eski paket atılır. Profil hesabı (eğme, hassasiyet) telefonda yapılır.
9. **Basılı kalma koruması:** telefon değişmese de durumu 100 ms'de bir yollar. 500 ms veri gelmezse PC bütün düğmeleri bırakır; sayfa kapanınca, telefon arka plana geçince ya da eşleştirme iptal edilince kol PC'den çıkar.
10. **Süreç:** WebRTC'nin bulunduğu `rc-service` seçilen sürücü katmanıyla konuşur. Oyunun kolu gördüğü ilk iş olarak PC'de denenir; olmazsa kol `rc-session`'a taşınır. VIIPER'ı kullanıcı hesabıyla çalışan `rc-session` başlatır ve kendisiyle birlikte kapatır: program kullanıcının yazabildiği klasörde durduğundan SYSTEM yetkili servis onu çalıştırmaz.
11. **Sayı:** her telefon bir kol, aynı anda en çok dört (XInput'un [sınırı](https://github.com/MicrosoftDocs/win32/blob/docs/desktop-src/xinput/getting-started-with-xinput.md)).
12. **Hile koruması aşılmaz.** Sanal kolu gizleyen hiçbir şey yapılmaz. Sayfada ve kılavuzda "bazı çevrim içi oyunlar sanal kolu reddedebilir ya da hesabınıza yaptırım uygulayabilir" uyarısı durur.
13. **Yetenek `gamepad.control`:** Windows ajanı `available`, Android ajanı `unsupported` bildirir. Sürücünün durumu `gamepad.status` yanıtındadır; böylece bölüm görünür ve nasıl kurulacağını anlatır.

## Değerlendirilen Alternatifler
- **Yalnız ViGEmBus** (bu belgenin ilk önerisi): daha küçük ve yıllardır değişmeyen sürücü, ama bakımsız. Kullanıcı güncel sürücü sorduğu için yedeğe alındı; VIIPER denemede sorun çıkarırsa ilk sıraya geçer.
- **libvirtualhid:** kullanıcı kipinde olduğu için hatası Windows'u çökertme olasılığı düşük ve bakımlı; ücretli ve internet denetimli. Ödeme sorun değilse en güncel seçenek.
- **Sürücüsüz klavye/fare eşlemesi:** yedek olarak eklenebilir; gerçek kol deneyimi vermediği için ilk sürümde yok.
- **Profil başına klavye/fare göndermek (nişancıda fareyle nişan):** daha hassas olabilir; ama birçok oyun kol ve fareyi birlikte kabul etmez. Sonraki adım.
- **PC'de açık oyuna göre profili kendiliğinden seçmek:** Uygulamalar menüsündeki pencere bilgisiyle yapılabilir; önce elle seçim denenir.
- **Telefona takılı fiziksel kolu aktarmak:** aynı altyapıyı kullanır, sonraki adım olabilir.
- **Kolu ekran yayınının üstünde göstermek (uzaktan oyun):** ekran gecikmesi hedefi 150 ms'dir (ADR-0010), hızlı oyunlara uygun değil; sonraya bırakılır.
- **Sürücüyü kurulum paketine koymak:** kurulumu kolaylaştırır; ama kullanmayanın bilgisayarına da bakımsız bir çekirdek sürücüsü girer ve bazı oyunları etkileyebilir.

## Sonuçlar
- Olumlu: kol desteği olan oyunlar ayar yapmadan çalışır; ek ücret ve bulut yok; dört kişiye kadar oynanır.
- Olumsuz / maliyet: kullanıcı PC'de bir sürücü kurar ve yeniden başlatır. Dokunmatik ekranda tuş hissi yoktur; hızlı oyunlarda gerçek kolun yerini tutmaz.
- Risk: çekirdek sürücüsündeki hata bütün Windows'u etkiler (mavi ekran). VIIPER sunucusu yerelde parolasız olduğundan aynı PC'deki başka bir program da sanal aygıt açabilir. ViGEmBus'ta bulunacak bir güvenlik açığı düzeltilmez.
- Etkilenen projeler: `windows-agent`, `mobile-app`, `protocol`, `packages/rc_core`, `packages/rc_ui`, `docs/`.
