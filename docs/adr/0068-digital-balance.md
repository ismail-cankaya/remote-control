# ADR-0068: Dijital denge — kullanım sayacı ve süre sınırı

- **Durum:** Kabul (5.0.0 günlük sınır)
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
5. Uygulama adı ve pencere başlığı kaydedilmez. Kullanımın olduğu son 90 gün saklanır.

### Gün
1. Gün, kuralın konduğu andaki saat dilimine göre döner. Windows'ta standart kullanıcı saat dilimini değiştirebildiği için sonraki değişiklik günü değiştirmez.
2. **Sınırı olan hesapta gün geri gitmez.** Saat geri alınırsa sayaç aynı günde bekler ve ekranda yazar. Yönetici **Düzelt** ile günü bilgisayarın saatine getirir; ileri gün için sayılan süre bugüne eklenir, silinmez.
3. Saat 2 dakikadan çok kayarsa ve bilgisayarda sınır varsa günlüğe `balance.clock` yazılır ve açtıysa yöneticinin telefonuna uyarı gider.

### Sınır
1. Hesap başına bir günlük sınır (1 dakika – 24 saat) ve bir eylem vardır: **uyar** ya da **kilitle**.
2. 10 dakika ve 1 dakika kala, bir de süre dolunca bilgisayarda küçük bir pencere çıkar. Odağı almaz, uygulamayı kapatmaz.
3. **Eylem en az 60 saniye önceden haber verilmeden gelmez.** Kilidi açan kişi 60 saniye çalışabilir, sonra yeniden kilitlenir.
4. Kilit yardımcıyla yapılır. Yardımcı yoksa ya da 4 saniyede kilit görülmezse oturum Windows'un kendi bağlantı kesme çağrısıyla giriş ekranına düşer; programlar çalışmayı sürdürür.
5. Bilgisayarı kapatma hiçbir zaman engellenmez, uygulama zorla kapatılmaz.
6. **Bugün uygulama** kuralı yalnız sayılan gün için durdurur. Ertesi gün kendiliğinden geri gelir.

### Yönetici Modu koruması
1. Bilgisayarda sınır varken Yönetici Modu, ancak oturumu açık kişi **sınırsız bir Windows yöneticisi** ise kendi parolasıyla ya da ekrandaki onayla açılır. Değilse sınırsız bir Windows yönetici hesabının adı ve parolası gerekir. Bu, sınırlanan kişinin ikinci bir standart hesapla dolaşmasını da kapatır.
2. Sınır konunca yönetici hesabıyla açılmamış öteki yetkiler hemen düşer; sınırı koyanınki sürer.
3. Bu korumanın kapatma ayarı yoktur; son sınır kaldırılınca biter.
4. Sınır konmayan başka bir etkin Windows yönetici hesabı yoksa sınır konamaz (`no_other_admin`): yoksa sınırı kimse kaldıramazdı.
5. Yanlış hesap adı da yanlış parola gibi kilit sayacına girer.

## Değerlendirilen Alternatifler
- **Sayacı yardımcıda tutmak:** yardımcı kullanıcının oturumunda çalışır, Görev Yöneticisi'nden kapatılabilir.
- **Süreyi Windows olay günlüğünden çıkarmak:** boşta kalma ve ses bilgisi yoktur, saat değişince toplam bozulur.
- **Windows'un aile özellikleri:** Microsoft hesabı ve internet ister; ürün yerel ağda çalışır.

## Sonuçlar
- Olumlu: standart hesap yardımcıyı kapatarak, saati ya da saat dilimini değiştirerek, hizmeti durdurmayı deneyerek ya da kendi parolasıyla sınırı aşamaz.
- **Sınır:** Windows yöneticisi olan kişi hizmeti durdurabilir. Arayüz bunu sınır konurken yazar ve standart hesap önerir.
- **Sınır:** bilgisayarı başka bir sistemle açmak ya da BIOS saatini ileri almak engellenemez; ikincisi günlüğe düşer.
- **Sınır:** kendi oturumundaki yardımcıya kod yerleştirebilen biri "dokunulmuyor" bilgisini taklit edebilir.
- **Sınır:** kilidi art arda açan kişi her seferinde 60 saniye kazanır. Bu süre sayaca eklenir.
- Etkilenen projeler: `windows-agent`, `packages`, `desktop-app`, `mobile-app`, `protocol`.
