# ADR-0093: İngilizce arayüz

- **Durum:** Kabul
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (özellik); ayrıntılar öneri

## Bağlam
Bütün ekranlar metinlerini zaten `rc_tr.arb`'den alıyordu, ama uygulama ekranı dışında da yazı var: Android bildirimleri ve ana ekran aracı, Windows tepsisi, ajanın karartma, süre, onay ve görüşme pencereleri. Yalnız ekranları çevirmek iki dilin karışmasına yol açar.

## Karar
1. **Seçim:** Ayarlar → Görünüm → **Dil**: Türkçe (varsayılan) ya da English. Telefonun ve Windows'un dilinden bağımsızdır, her cihazda ayrı seçilir (`AppPrefs.language`).
2. **Android:** metinler `values-en`'de; `Context.localized()` seçili dildekini okur. Servis ve pencerelerin bağlamı değiştirilmez. Dil, uygulama kapalıyken çıkan bildirimler için de saklanır. Android'in kendi gösterdiği adlar (erişilebilirlik ve bildirim erişimi sayfaları, hızlı ayar düğmeleri, araç listesi) telefonun dilini izler.
3. **Windows ajanı:** dil `config.json`'daki `language` alanıdır; bilgisayarın bütün hesapları için tektir. Uygulama değişikliği yerel kanaldaki `admin.language.set` ile yazar. Hiçbir izni değiştirmediğinden Yönetici Modu istemez; uzaktan değiştirilemez. İki Windows hesabı ayrı dil seçerse son yazan geçerlidir.
4. **Ajandan gelen hata metni** Türkçedir; İngilizce arayüzde onun yerine hata türünün genel metni gösterilir. Ajanın Türkçe gönderdiği klasör adları (Belgeler, Yerel Disk) arayüzde çevrilir.
5. **Türkçe kalanlar:** günlükler, denetim ayrıntıları, komut satırı, kurulum programı, belgeler; dijital dengede kullanıcının yazdığı her şey. Fotoğraf yedeğinin varsayılan klasörü "Telefon yedeği" değişmez; değişseydi yedek ikiye bölünürdü.
6. Güvenlik ağı ekranları ayrı depodadır; uygulamanın dilini 5.12.1'den beri `guardLanguage` ile alır.

## Değerlendirilen Alternatifler
- **Sistemin dilini izlemek:** varsayılan Türkçe istendi; dili İngilizce olan bir Windows'ta arayüz kendiliğinden değişirdi.
- **Android'in uygulama başına dil ayarı:** Android 13 gerektirir, Flutter arayüzüyle iki ayrı kaynak olurdu.
- **Hata metinlerini protokolle iki dilde göndermek:** bütün ajan metodlarını değiştirir; kazancı az.
- **Dili `admin.settings.set`'e eklemek:** o metot Yönetici Modu ister; dil için parola sorulurdu.

## Sonuçlar
- Yeni metin iki ARB'ye, Android metni iki `strings.xml`'e, ajan metni `lang.T(tr, en)` ile yazılır. `language_test.dart` eksik anahtarı ve farklı yer tutucuyu yakalar.
- Etkilenen projeler: hepsi.
