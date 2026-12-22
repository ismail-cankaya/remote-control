# ADR-0040: Telefonu PC'de oyun kolu olarak kullanma

- **Durum:** Öneri (kullanıcı onayı bekleniyor)
- **Tarih:** 2026-12-22
- **Karar veren:** Kullanıcı

## Bağlam
Kullanıcı Faz 13 için gamepad'i seçti ("Gamepad'e geçelim"). Beklenti şöyle yorumlandı: PC'nin ya da televizyonun karşısındaki kullanıcı, telefonun dokunmatik ekranını oyun kolu olarak kullanır ve oyun onu gerçek bir kol gibi görür.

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
| Lisans | BSD-3; istemci MIT | BSD-2; VIIPER GPL-3, istemci kitaplığı MIT | Kitaplık MIT; sürücü kendi lisansıyla ve **ücretli**: yaklaşık 15 $/yıl ya da 50 $ tek sefer, kol açılırken internetten lisans denetimi |
| Xbox 360 kolu, titreşim | Var | Var | Xbox 360 var; titreşime bakılmadı |
| Bilinen sorun | Yeni Windows sürümü bozarsa düzeltilmez. 1.21.442 ve öncesinin güncelleyicisi artık geliştiricinin olmayan adreslere bağlanıyor | Son sürümlerde bellek bozulması ve mavi ekran hataları çıktı, düzeltildi ([sürüm notları](https://github.com/vadimgrn/usbip-win2/releases)). Kurulum USB 3 hub'larını yeniden başlatır | İnternetsiz evde çalışmayabilir |

HIDMaestro da var: kendi imzaladığı sertifikayı kullanır; bilgisayarın sertifika güvenini değiştirebileceği için önerilmez. Nefarius'un ticari ardılı VirtualPad'in fiyatı bulunamadı.

**Hile korumaları.** Bazıları sanal kolu reddeder, bazıları sanal kol yapan program çalışırken oyunu açmaz ([x360ce](https://github.com/x360ce/x360ce/wiki/Help.v4)). Valorant'ın (Vanguard) ViGEmBus kuruluyken açılmadığını yalnız kaynaksız bir proje sayfası söylüyor; Riot, Epic veya FACEIT'in resmî açıklaması bulunamadı. Bu ADR hiçbir oyunun izin verdiğini varsaymaz.

**Doğrulanamayanlar:** ViGEmBus'ın resmî kapanış açıklaması bulut ortamından açılmadı, yalnız arama özeti görüldü. ViGEmBus'ın ya da usbip-win2'nin Microsoft'un engellenen sürücüler listesinde olup olmadığına bakılamadı. İkisi de PC'de kurulumdan önce denetlenecek (plan Task 1).

## Karar (öneri)
1. **Ne:** telefonda yatay, tam ekran dokunmatik kol. PC'de sanal **Xbox 360** kolu görünür: iki çubuk, yön tuşları, A/B/X/Y, LB/RB, LT/RT, çubuk basma, Start/Back. Oyunun titreşimi telefona gelir. Ekran yayını açılmaz; oyun PC'nin kendi ekranında oynanır.
2. **Sürücü: ViGEmBus 1.22.0, isteğe bağlı.** Tek işi kol olan, küçük, ücretsiz ve yaygın kullanılan seçenek. Bakımsız olduğu bilerek kabul edilir: sürücüye giden kod tek bir arayüzün (`gamepad.Backend`) arkasındadır; Windows onu bozarsa usbip-win2 ya da libvirtualhid ile değiştirilir.
3. **Sürücüyü biz kurmayız ve paketimize koymayız.** Kol sayfası sürücü yoksa bunu söyler ve resmî sürüm sayfasının adresini gösterir; kullanıcı PC'de kendisi kurar. Başka hiçbir özellik sürücüye bağlı değildir; istenmezse Windows'tan kaldırılır.
4. **Taşıma: görüntüsüz WebRTC.** Var olan WebSocket üzerinden kurulan, sırasız ve yeniden göndermesiz ayrı DataChannel. Her mesaj kolun **tam durumudur** ve sıra numarası taşır: kayıp paket sonrakiyle telafi edilir, eski paket atılır. WebSocket'te tek kayıp paket sonrakileri de bekletir.
5. **Basılı kalma koruması:** telefon değişmese de durumu 100 ms'de bir yollar. 500 ms veri gelmezse PC bütün düğmeleri bırakır; sayfa kapanınca, telefon arka plana geçince ya da eşleştirme iptal edilince kol PC'den çıkar.
6. **Süreç:** WebRTC'nin zaten bulunduğu `rc-service` sürücüyle doğrudan konuşur. Servisten açılan kolun kullanıcı oturumundaki oyunda göründüğü ilk iş olarak PC'de denenir; olmazsa kol `rc-session`'a taşınır.
7. **Sayı:** her telefon bir kol, aynı anda en çok dört (XInput'un [sınırı](https://github.com/MicrosoftDocs/win32/blob/docs/desktop-src/xinput/getting-started-with-xinput.md)).
8. **Hile koruması aşılmaz.** Sanal kolu gizleyen hiçbir şey yapılmaz. Sayfada ve kılavuzda "bazı çevrim içi oyunlar sanal kolu reddedebilir ya da hesabınıza yaptırım uygulayabilir" uyarısı durur.
9. **Yetenek `gamepad.control`:** Windows ajanı `available`, Android ajanı `unsupported` bildirir. Sürücünün kurulu olup olmadığı yetenekte değil `gamepad.status` yanıtındadır; böylece bölüm görünür ve nasıl kurulacağını anlatır.

## Değerlendirilen Alternatifler
- **usbip-win2 + VIIPER:** bakımı sürüyor, daha çok kol türü var. Ama uzak USB aygıtı bağlayan geniş bir çekirdek sürücüsü getirir ve son sürümlerinde mavi ekran hatası düzeltildi. ViGEmBus bozulursa ilk aday.
- **libvirtualhid:** kullanıcı kipinde olduğu için hatası Windows'u çökertme olasılığı düşük ve bakımlı; ücretli ve internet denetimli. Ödeme sorun değilse en güncel seçenek.
- **Sürücüsüz klavye/fare eşlemesi:** yedek olarak eklenebilir; gerçek kol deneyimi vermediği için ilk sürümde yok.
- **Telefona takılı fiziksel kolu aktarmak:** aynı altyapıyı kullanır, sonraki adım olabilir.
- **Kolu ekran yayınının üstünde göstermek (uzaktan oyun):** ekran gecikmesi hedefi 150 ms'dir (ADR-0010), hızlı oyunlara uygun değil; sonraya bırakılır.
- **Sürücüyü kurulum paketine koymak:** kurulumu kolaylaştırır; ama kullanmayanın bilgisayarına da bakımsız bir çekirdek sürücüsü girer ve bazı oyunları etkileyebilir.

## Sonuçlar
- Olumlu: kol desteği olan oyunlar ayar yapmadan çalışır; ek ücret ve bulut yok; dört kişiye kadar oynanır.
- Olumsuz / maliyet: kullanıcı PC'de bir sürücü kurar. Dokunmatik ekranda tuş hissi yoktur; hızlı oyunlarda gerçek kolun yerini tutmaz.
- Risk: çekirdek sürücüsündeki hata bütün Windows'u etkiler ve ViGEmBus'ta bulunacak bir güvenlik açığı düzeltilmez.
- Etkilenen projeler: `windows-agent`, `mobile-app`, `protocol`, `packages/rc_core`, `packages/rc_ui`, `docs/`.
