# ADR-0076: Telefondan hızlı işlemler ve işlem başına onay

- **Durum:** Kabul (5.6.7)
- **Tarih:** 2026-12-24
- **Karar veren:** Öneri (plan onaylı)

## Bağlam
Ebeveyn istek beklemeden ara vermek, devam ettirmek ve süre vermek istiyor. Yönetici Modu bir süre açık kalır; o sırada telefon çocuğun elindeyse çocuk kendine süre verebilir.

## Karar
1. **Ara ver** hesabın ekranını hemen karartır, süre işlemez, programlar kapanmaz. **Devam et** ile, ekranda ebeveyn şifresiyle ya da gece yarısı biter; hizmet yeniden başlasa da sürer. Yalnız sınırı olan, ortak ya da çocuk hesabında.
2. **Süre ver** 15, 30 ya da 60 dakikayı günlük sınıra, şu an kapalıysa kullanım saatine de ekler. Bekleyen istek düşer.
3. **Açık Yönetici Modu yetmez.** Her işlem kendi kanıtını taşır ve bunu bilgisayar doğrular: ebeveyn şifresi (konmamışsa Windows yöneticisinin şifresi) ya da telefonun imzası.
4. **Parmak izi** isteğe bağlıdır, Yönetici Modu'yla açılır. Telefon Android Keystore'da P-256 anahtar üretir; anahtar her imzada parmak izi ya da ekran kilidi ister ve telefondan çıkmaz. İmza bilgisayarın kimliğini, bir kez kullanılan sayıyı ve işlemin tamamını kapsar. Şifre telefonda saklanmaz.
5. Eşleşme kaldırılınca anahtar silinir. Telefona yeni parmak izi eklenince Android anahtarı geçersiz kılabilir; o zaman şifre sorulur.
6. Her işlem ve reddedilen deneme Yönetici günlüğüne yazılır.

## Değerlendirilen Alternatifler
- **Parmak izini yalnız telefonda sormak:** değiştirilmiş bir istemci atlayabilir; bilgisayar farkı göremez.
- **Şifreyi telefonda saklayıp parmak iziyle açmak:** şifrenin kopyası çoğalır.
- **Yalnız Yönetici Modu:** çocuğun elindeki telefonda koruma sağlamaz.

## Sonuçlar
- Ara yalnız çocuk, ortak ya da sınırı olan hesapta sürer; hesap bunlardan çıkınca kendiliğinden biter. Yoksa tek hesaplı bilgisayarda kararan ekranı açacak parola kalmıyordu (102. derleme).
- Olumlu: telefon kilitsiz bırakılsa da süre verilemez.
- **Sınır:** çocuğun parmak izi telefonda kayıtlıysa ya da ekran kilidini biliyorsa onay onun da elindedir; arayüz bunu yazar.
- **Sınır:** Android 10'da onay yalnız parmak iziyledir. Keystore ve parmak izi penceresi gerçek telefonda denenmedi.
- **Sınır:** açık Yönetici Modu'yla sınırın kendisi değiştirilebilir; bu işlem başına onay istemez.
- Etkilenen projeler: `windows-agent`, `mobile-app`, `rc_core`, `rc_ui`, `protocol`.
