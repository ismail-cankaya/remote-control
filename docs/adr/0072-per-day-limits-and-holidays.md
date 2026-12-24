# ADR-0072: Güne göre süre ve tatiller

- **Durum:** Kabul (5.6.3)
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (her güne ayrı süre, okul gecesi, hafta sonu ve tatil düzeni); ayrıntılar öneridir

## Bağlam
[ADR-0068](0068-digital-balance.md) her güne aynı süreyi veriyordu; gün seçimi yalnız "uygulanmaz" demekti. Kullanım saatleri güne göre ayrılabiliyor, ama okul gecesi düzeni elle kuruluyor ve tatilde her yer yeniden değiştiriliyordu.

## Karar
1. Günlük sınırda (bilgisayarın tamamı ve uygulama) her günün kendi süresi olabilir. Süresi olmayan gün kuralın genel süresini kullanır; "Sınır yok" bugünkü "uygulanmayan gün"dür.
2. Arayüzde üç seçim vardır: **Her gün aynı**, **Hafta içi ve hafta sonu**, **Her güne ayrı**.
3. Okul gecesi, kullanım saatlerinin pazar – perşembe dilimidir. Ayrı bir kavram eklenmez; hazır düzen düğmesi saatleri doldurur (pazar – perşembe 20:30, cuma ve cumartesi 22:00), kullanıcı değiştirir.
4. **Tatiller** tarih aralığıdır, bilgisayardaki bütün hesaplara ortaktır: en çok 20 tatil, biri en çok 120 gün, çakışamaz. Geçmiş tatiller kaydederken atılır.
5. Tatil haftanın gününü değiştirir, kural eklemez: tatil **cumartesi**, ertesi günü okul olan tatil **pazar**, ertesi günü tatil olan okul günü **cuma** gibi sayılır. Hafta sonu da okul günü sayılmaz.
6. Eski uygulama yeni alanları göndermez; bilgisayar o zaman günlerin süresini korur. `minutes` alanı kalır, `todayMinutes` bugünün süresini söyler.

## Değerlendirilen Alternatifler
- **Tatile ayrı süre ve saat:** en esneği, ama her uygulama sınırı için bir kez daha doldurulurdu. Cumartesi gibi saymak istenenin neredeyse tamamını verir.
- **Resmî tatilleri kendiliğinden almak:** internet kaynağı ister, okulun ara tatilini bilmez. Elendi.
- **Hesap başına tatil:** kardeşlerin okul tatili aynıdır; iki kez yazmak hata getirir.

## Sonuçlar
- Olumlu: hafta içi, hafta sonu ve tatil bir kez ayarlanır.
- **Sınır:** çalışma saatleri cumartesiye bağlı bir yetişkin hesabında da tatil geçerlidir.
- **Sınır:** bilgisayarın saati ileri alınırsa başka günün süresi geçer; saat değişince telefona uyarı gider (ADR-0068).
- Etkilenen projeler: `windows-agent`, `rc_core`, `rc_ui`, `protocol`.
