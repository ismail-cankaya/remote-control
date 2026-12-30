# ADR-0106: Kendi hesabını verirken kilit

- **Durum:** Kabul (7.4.1)
- **Tarih:** 2026-12-31
- **Karar veren:** Kullanıcı (verince kilitlenme, yönetici uyarısı); yöntem öneri

## Bağlam
[Ayar kilidi](0105-settings-lock.md) standart hesapları kilitliyor. Kullanıcı kendi hesabını da veriyor ([ADR-0102](0102-give-to-person.md)). O hesap hep kilitli kalırsa kendi ayarlarını da açamaz.

## Karar
1. **Birine ver** ile verilebilen hesap da seçilebilir. Kilidi yalnız hesap başkasındayken geçerlidir, ayrı bir düğmesi yoktur.
2. Hesabı kimin kullandığını Dijital denge söyler. Ajan son yanıtı saklar, motor durursa kilit son durumda kalır.
3. Hangi hesabın böyle kilitlendiği seçildiği anda yazılır. Hesap sonradan verilemez olursa kilit onda geçmez, kullanıcı kendi ayarlarının dışında kalmaz.
4. Hesap yönetici olsa da seçilebilir, ama sayfa uyarır ve standart hesap açmanın adımlarını yazar.
5. Kilitliyken geri almak da Yönetici Modu ister, onu ebeveyn parolası açar.

## Değerlendirilen Alternatifler
- **Yönetici hesabını hiç seçtirmemek:** çoğu kişinin kendi hesabı yöneticidir, özellik onlara hiç görünmezdi.
- **Verince her hesabı kendiliğinden kilitlemek:** kullanıcı istemeden parola sorulan bir duruma girerdi.

## Sonuçlar
- Motor değişmedi, 1.3.0 yeterli.
- **Sınır:** yönetici hesabındaki kişi servisi durdurabilir ya da programı kaldırabilir.
- **Sınır:** Birine ver'e dokunulmazsa kilit de başlamaz.
