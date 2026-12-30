# ADR-0102: Bilgisayarı kişi seçerek verme

- **Durum:** Kabul (7.1.0)
- **Tarih:** 2026-12-30
- **Karar veren:** Kullanıcı (kişi seçerek verme, dört yer); ayrıntılar öneri

## Bağlam
[ADR-0101](0101-supervised-people.md) ile kişiler adıyla eklendi. Verme düğmesi hesabın kendi sayfasındaydı ve hesap önce ayrı bir anahtarla kurulmalıydı.

## Karar
1. **Birine ver** Dijital dengenin ilk sayfasında, en üsttedir. Ekrandaki hesap verilebiliyorsa görünür. Denetlenen kişinin kendi hesabı açıkken görünmez.
2. Dokununca kişiler listelenir. Seçilen kişinin süresi hemen başlar.
3. Listede sınırı olan Windows hesapları da vardır. Seçilince ne taşınacağı yazar ve hesap önce kişiye çevrilir.
4. İlk verişte ebeveyn parolası sorulur ve hesap o anda kurulur. Sonraki verişler parola istemez.
5. Başkasındayken başka kişiye geçmek Yönetici Modu, geri almak parola ister. Kural motorda zaten böyledir.
6. Tepside kişiler alt menüdedir. Hesap hiç kurulmadıysa satır görünmez, ilk veriş uygulamadan yapılır.
7. Telefonun hızlı ayar düğmesi küçük bir pencere açar. Tek kişi varsa sormadan verir, birden çok kişi varsa sorar. Flutter başlatılmaz.

## Değerlendirilen Alternatifler
- **Düğmenin uygulamayı açması:** daha az kod, ama bir dokunuşluk iş için uygulama açılırdı.
- **Son seçilen kişiye sormadan verme:** yanlış kişinin süresi işleyebilirdi.

## Sonuçlar
- Motor değişmedi, 1.3.0 yeterli.
- **Sınır:** verirken dokunulmazsa sınır uygulanmaz. Kartta yazar.
