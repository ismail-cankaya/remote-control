# ADR-0109: Seçili işlevleri kilitleme

- **Durum:** Kabul (7.4.4)
- **Tarih:** 2026-12-31
- **Karar veren:** Kullanıcı (işlevler tek tek kilitlensin); yöntem öneri

## Bağlam
[Ayar kilidi](0105-settings-lock.md) yalnız ayarları kapatıyor. Kilitli cihazı kullanan kişi uygulamadan öbür cihazların ekranına, dosyalarına ve gücüne ulaşabiliyor.

## Karar
1. Yöneten cihaz altı işlevden istediğini seçer: Ekran, Dosyalar, Mesajlar, Kamera, Ses, Güç. Ayarlar her zaman kilitlidir.
2. Seçim onay penceresinde yazar. Sonraki değişiklikler onay istemez.
3. Seçimi cihazdaki servis saklar ve bildirir, **işlevi uygulama kapatır**. İstekler öbür cihaza doğrudan gittiği için kilitli cihazın servisi onları görmez.
4. Kapalı işlevin yetenekleri uygulama içinde `locked` sayılır. Böylece bölüm, kutular, sesli komut ve kısayollar tek yerden kapanır.
5. İzin, ebeveyn parolası ve kurtarma kodu işlevleri de ayarlarla birlikte açar.
6. Kilitli cihaza dışarıdan yapılan bağlantılar etkilenmez. Yöneten cihaz ekranı görmeye ve dosyalara bakmaya devam eder.

## Değerlendirilen Alternatifler
- **Öbür cihazların reddetmesi:** daha sağlam olurdu. Ama kilit bütün eşleşmiş cihazlara duyurulmalı, kapalı olan cihaz haberi geç alırdı.

## Sonuçlar
- **Sınır:** kilitli cihazın 7.4.3 ve öncesi uygulaması işlevleri kapatmaz, seçim o zaman görünmez.
- **Sınır:** süren dosya aktarımı, fotoğraf yedeği ve klasör eşitleme durmaz.
- Fare ve klavye, Uygulamalar ve Arama bu listede yok. Hepsi için uygulamanın tamamı kilitlenir (7.4.5).
