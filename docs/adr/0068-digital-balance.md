# ADR-0068: Dijital denge — kullanım sayacı ve süre sınırı

- **Durum:** Kabul (5.0.0 günlük sınır, 5.1.0 uygulama sınırı, 5.3.0 ek süre, 5.4.0 kullanım saatleri ve istisnalar)
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (plan); ayrıntılar öneridir

## Bağlam
Bilgisayarda geçen süre hesap hesap sayılmalı, süre dolunca uyarı ya da kilit gelmeli. Sınırlanan kişi bilgisayarın başındadır: hizmeti yeniden başlatmak, saati değiştirmek ya da kendi parolasıyla Yönetici Modu'nu açmak sınırı aşmaya yetmemeli.

## Karar
### Sayaç
1. **Sayacı servis tutar.** Oturum yardımcısı yalnız "kaç saniyedir dokunulmadı" ve "ses çalıyor mu" bilgisini verir. Yardımcı kapalıysa ya da yanıt vermiyorsa kişi kullanıyor sayılır; yardımcıyı kapatmak sayacı durdurmaz.
2. Oturumu açık ve kilitsiz her hesap sayılır, uzak masaüstü dahil. Kilit durumu okunamazsa kilitsiz sayılır.
3. 5 dakika dokunulmamışsa ve ses çalmıyorsa sayaç durur. İlk 5 dakika sayılmış kalır; ses kesildikten sonraki 60 saniye çalıyor sayılır.
4. Süre 5 saniyede bir, bilgisayarın uyanık geçirdiği süreyi veren sayaçla ölçülür. Duvar saati değişince ölçü değişmez, uyku sayılmaz. Toplamlar en geç 20 saniyede diske yazılır; 30 saniyeden uzun boşluk (hizmet kapalıydı) sayılmaz.
5. Pencere başlığı kaydedilmez, hiç okunmaz. Önde duran uygulamanın adı ve süresi 5.1.0'dan başlayarak kaydedilir. Kullanımın olduğu son 90 gün saklanır.

### Gün
1. Gün, kuralın konduğu andaki saat dilimine göre döner. Windows'ta standart kullanıcı saat dilimini değiştirebildiği için sonraki değişiklik günü değiştirmez.
2. **Sınırı olan hesapta gün geri gitmez.** Saat geri alınırsa sayaç aynı günde bekler ve ekranda yazar. Yönetici **Düzelt** ile günü bilgisayarın saatine getirir; ileri gün için sayılan süre bugüne eklenir, silinmez.
3. Saat 2 dakikadan çok kayarsa ve bilgisayarda sınır varsa günlüğe `balance.clock` yazılır ve açtıysa yöneticinin telefonuna uyarı gider.

### Sınır
1. Hesap başına bir günlük sınır (1 dakika – 24 saat) ve bir eylem vardır: **uyar** ya da **kilitle**.
2. 10 dakika ve 1 dakika kala, bir de süre dolunca bilgisayarda küçük bir pencere çıkar. Odağı almaz, uygulamayı kapatmaz.
3. **Eylem en az 60 saniye önceden haber verilmeden gelmez.** Kilidi açan kişi 60 saniye çalışabilir, sonra yeniden kilitlenir.
4. Kilit yardımcıyla yapılır. Yardımcı yoksa ya da 4 saniyede kilit görülmezse oturum Windows'un kendi bağlantı kesme çağrısıyla giriş ekranına düşer; programlar çalışmayı sürdürür.
5. Bilgisayarı kapatma hiçbir zaman engellenmez, uygulama zorla kapatılmaz. (7.10.0: istenirse ekran kararmışken şifre sorulur, [ADR-0117](0117-password-for-shutdown.md).)
6. **Bugün uygulama** kuralı yalnız sayılan gün için durdurur. Ertesi gün kendiliğinden geri gelir.

### Yönetici Modu koruması
1. Bilgisayarda sınır varken Yönetici Modu, ancak oturumu açık kişi **sınırsız bir Windows yöneticisi** ise kendi parolasıyla ya da ekrandaki onayla açılır. Değilse sınırsız bir Windows yönetici hesabının adı ve parolası gerekir. Bu, sınırlanan kişinin ikinci bir standart hesapla dolaşmasını da kapatır.
2. Sınır konunca yönetici hesabıyla açılmamış öteki yetkiler hemen düşer; sınırı koyanınki sürer.
3. Bu korumanın kapatma ayarı yoktur; son sınır kaldırılınca biter.
4. Sınır konmayan başka bir etkin Windows yönetici hesabı yoksa sınır konamaz (`no_other_admin`): yoksa sınırı kimse kaldıramazdı.
5. Yanlış hesap adı da yanlış parola gibi kilit sayacına girer.

### Uygulama sınırı (5.1.0)
1. Süre yalnız **öndeki** uygulamaya yazılır; masaüstü ve görev çubuğu uygulama sayılmaz. Her adım tek uygulamaya gittiği için toplam, bilgisayar süresini aşamaz.
2. **Uygulama dosya adından tanınmaz.** Sırayla şunlara bakılır: Windows'un verdiği paket kimliği, Başlat menüsünde olan pencere kimliği ya da oyunun kurulum klasörü, .exe'nin içindeki sürüm bilgisi (şirket, ürün, özgün ad). Yalnız hiçbiri yoksa dosya adı kullanılır. Bir uygulamanın bütün bu adları kurala birlikte yazılır; biri tutarsa sınır uygulanır.
3. Pencerenin kendi bildirdiği kimlik yalnız yüklü bir uygulamanınkiyle eşleşiyorsa kullanılır; yoksa program başka bir uygulama gibi görünebilirdi.
4. Tarayıcıdan kurulan uygulama (ör. YouTube) ayrı sayılır, ama tarayıcının sınırı onu da kapsar.
5. Kilit yalnız o uygulama öndeyken gelir. Uyarıdan sonraki 60 saniye, uygulamanın önde durduğu süreyle ölçülür; başka pencereye geçip dönmek onu baştan başlatmaz. Kilit açılınca 60 saniye yeniden verilir.
6. Bilgisayar ve uygulama sınırı ayrı işler; önce dolan uygulanır. Aynı anda iki uyarı çıkarsa daha önemlisi gösterilir.
7. Aynı uygulama başka bir kısayoldan seçilirse ikinci kural açılmaz, var olan değişir.
8. Yardımcı yanıt vermezse son bilinen uygulama önde sayılır.

### Ek süre (5.3.0)
1. İstek uyarı penceresinden, tepsi menüsünden, karartma ekranından ya da uygulamanın **Dijital denge** sayfasından gönderilir. İstemek Yönetici Modu istemez; ama yalnız bilgisayarın kendisinden ve ekrandaki hesabın kuralı için istenir. Telefon istek gönderemez.
2. Uyarı penceresinin düğmesi servise kendisi yazmaz; servis 5 saniyede bir sorarken öğrenir. Yardımcıya servise istek açma yetkisi verilmez.
3. Yanıt Yönetici Modu ister: 15, 30, 60 dakika ya da ret. Verilen süre **yanıt anından** sayılır; süre dolduktan sonra geçen uyarı süresi ondan düşmez.
4. Yanıt ve eklenen süre tek işlemde yazılır. İlk yanıt geçerlidir, ikincisi `answered` alır. Süre yalnız o kurala ve o güne eklenir.
5. Kural başına tek bekleyen istek vardır; yanıttan sonra yenisi için 5 dakika beklenir.
6. Yanıtsız istek gün dönünce düşer. Gece yarısından sonra gelen onay süre eklemez.
7. İstek telefona `/alerts` ile gider ve yanıtlanana kadar durur: kapalı telefon açılınca görür. Servis yeniden başlarsa bekleyen istek yeniden bildirilir.
8. Yanıt bilgisayarda gösterilir; ekran kilitliyse açılınca. İstek ve yanıt denetim günlüğüne yazılır.

### Kullanım saatleri ve istisnalar (5.4.0)
1. **Kullanım saati**, seçilen günlerde bilgisayarın kullanılabildiği saatlerdir ve bilgisayarın tamamınadır. Dışında kuralın kendi eylemi uygulanır; uyarılar ve 60 saniye günlük sınırdaki gibidir. Seçilmeyen gün serbesttir.
2. Bitişi başlangıcından küçük aralık ertesi güne geçer ve başladığı günün sayılır. Bitişik aralıklar birleşir.
3. **Günlük sınır kullanım saatinin içinde de sayar ve uygulanır.** "Serbest saat"i sınırsız süre saymak daha gevşek olurdu; güvenli yorum seçildi.
4. **İstisnalar:** sınıra sayılmayan uygulama öndeyken süre sayılmaz ve hiçbir kural uygulanmaz. Günlük sınırın uygulanmadığı günler seçilebilir; o gün kullanım yine yazılır.
5. **İstisna, sınırdan daha sıkı eşleşir.** Uygulamanın yalnız asıl kimliğine bakılır: tarayıcıdan kurulan uygulamanın istisnası tarayıcıyı serbest bırakmaz. Yalnız dosya adından tanınan uygulama istisna olamaz. Yardımcı yanıt vermezken istisna tanınmaz; onu kapatmak süreyi serbest bırakmasın.
6. **Öncelik:** istisna, sonra kullanım saati, sonra günlük sınır. Aynı anda birden çok kural dolmuşsa eylemi en ağır olan uygulanır (kilitle, uyut, karart, uyar); eşitlikte bu sıra geçerlidir. Böylece yalnız uyaran bir kullanım saati, dolmuş günlük sınırın kilidini kaldırmaz.
7. **Ekrandaki "Şu an geçerli" satırı ve tepsi, uygulanan kararla aynı yerden üretilir.** Hiçbir kural dolmamışsa ilk dolacak olan yazılır.
8. Saatler, sınırın konduğu andaki saat dilimindedir; dilim değişince kaymaz.
9. Kullanım saatine verilen ek süre bitişe eklenir; bitmişse yanıt anından başlar. Eklendiği günün sonunu aşmaz. Günlük sınırın ek süresi kullanım saatini uzatmaz, tersi de geçerlidir.

Birleşimler (`internal/balance/schedule_test.go`, `TestRulePriority`; kullanım saatinin eylemi karartma, günlük sınırınki kilit):

| Kullanım saati | Günlük sınır yok | Kaldı | Doldu | Uygulanmayan gün | Bugün uygulama |
|---|---|---|---|---|---|
| Yok | sınır yok | günlük sınır | günlük sınır, **kilit** | bugün uygulanmıyor | bugünlük durduruldu |
| Açık | kullanım saati | önce dolacak olan | günlük sınır, **kilit** | kullanım saati | kullanım saati |
| Kapalı | kullanım saati, **karart** | kullanım saati, **karart** | günlük sınır, **kilit** (ağır olan) | kullanım saati, **karart** | kullanım saati, **karart** |
| Seçilmemiş gün | bugün uygulanmıyor | günlük sınır | günlük sınır, **kilit** | bugün uygulanmıyor | bugünlük durduruldu |
| Bugün uygulama | bugünlük durduruldu | günlük sınır | günlük sınır, **kilit** | bugünlük durduruldu | bugünlük durduruldu |

Uygulama sınırı, uygulama öndeyken bu tabloya aynı kuralla katılır: eylem ağırlığı, eşitlikte son sıra. Sınıra sayılmayan uygulama öndeyken bütün satırların sonucu "sınıra sayılmıyor"dur ve eylem yoktur.

## Değerlendirilen Alternatifler
- **Sayacı yardımcıda tutmak:** yardımcı kullanıcının oturumunda çalışır, Görev Yöneticisi'nden kapatılabilir.
- **Süreyi Windows olay günlüğünden çıkarmak:** boşta kalma ve ses bilgisi yoktur, saat değişince toplam bozulur.
- **Windows'un aile özellikleri:** Microsoft hesabı ve internet ister; ürün yerel ağda çalışır.

## Sonuçlar
- Olumlu: standart hesap yardımcıyı kapatarak, saati ya da saat dilimini değiştirerek, hizmeti durdurmayı deneyerek ya da kendi parolasıyla sınırı aşamaz.
- **Sınır:** Windows yöneticisi olan kişi hizmeti durdurabilir. Arayüz bunu sınır konurken yazar ve standart hesap önerir.
- **Sınır:** bilgisayarı başka bir sistemle açmak ya da BIOS saatini ileri almak engellenemez; ikincisi günlüğe düşer.
- **Sınır:** kendi oturumundaki yardımcıya kod yerleştirebilen biri "dokunulmuyor" bilgisini taklit edebilir.
- **Sınır (5.1.0):** sürüm bilgisi olmayan bir programın adını değiştirmek ya da sürüm bilgisini bir araçla değiştirmek uygulama sınırını aşar. Bilgisayarın toplam sınırı bundan etkilenmez.
- **Sınır (5.1.0):** yardımcıyı sürekli kapatan kişi, süreyi son uygulamaya yazdırır. 5.2.0'da öndeki uygulamayı SYSTEM yetkili bir süreç de okur ([ADR-0069](0069-dim-and-sleep-actions.md)).
- **Sınır (5.1.0):** Java ya da Python ile çalışan programlar aynı .exe'yi kullanır ve birlikte sayılır.
- **Sınır (5.4.0):** aynı .exe ile çalışan programlardan birini (ör. Java) istisna yapmak ötekilerini de kapsar. Sürüm bilgisini bir istisnanınkiyle değiştiren program da istisna sayılır.
- **Sınır (5.4.0):** bilgisayarın saatini değiştirebilen (Windows yöneticisi olan) kişi kullanım saatini kaydırabilir; değişiklik günlüğe düşer ve bildirilir.
- **Sınır:** kilidi art arda açan kişi her seferinde 60 saniye kazanır. Bu süre sayaca eklenir.
- Etkilenen projeler: `windows-agent`, `packages`, `desktop-app`, `mobile-app`, `protocol`.
