# ADR-0083: Görevle kazanılan süre

- **Durum:** Kabul (5.6.14)
- **Tarih:** 2026-12-24
- **Karar veren:** Öneri (plan onaylı)

## Bağlam
Ebeveyn "kitap okursan 20 dakika daha" diyor ama süreyi elle vermek zorunda. Bilgisayar görevin gerçekten yapıldığını bilemez.

## Karar
1. Ebeveyn görevi yazar: ad, 5–120 dakika, her gün ya da bir kez, sürenin ekleneceği sınır (günlük süre, uygulama ya da kategori). Hesap başına en çok 20 görev.
2. Çocuk bilgisayardaki sayfasında **Bitirdim** der. Süre **ancak ebeveyn onaylayınca** eklenir; kendiliğinden onay yoktur.
3. İstek telefona ek süre isteğiyle aynı yoldan gider (`ask`, `what: "task"`); onay ve ret bilgisayarda bildirimle gösterilir.
4. Ebeveyn, çocuk bildirmeden de onaylar: süresi dolup ekranı kararan çocuk düğmeye basamaz.
5. Görev günde bir kez onaylanır. Kazanılan süre yalnız o gün geçerlidir ve haftalık özette ek süre olarak görünür. Bir kezlik görev onaylanınca silinir.
6. Görev ve ek süre birlikte yazılır; elektrik kesilirse süre iki kez verilmez.
7. Reddedilen görev 5 dakika sonra yeniden bildirilebilir. Onaylamak ve düzenlemek Yönetici Modu ister, bildirmek istemez.

## Değerlendirilen Alternatifler
- **Kendiliğinden onay ya da ders uygulaması süresini ödüle çevirmek:** açık bırakılan uygulama süre kazandırırdı, reddedildi.
- **Biriken puan ve ertesi güne devir:** günlük sınırı anlamsızlaştırabilir; şimdilik yok.

## Sonuçlar
- Olumlu: süre pazarlığı görünür bir kurala bağlanır.
- **Sınır:** günlük süre, uygulama ya da kategori sınırı yoksa görev eklenemez; sınır sonradan kaldırılırsa onay açıklamayla reddedilir.
- **Sınır:** gece yarısından sonra onaylanan görev yeni günün süresine eklenir.
- **Sınır:** eski telefon uygulaması görev isteğini ek süre isteği gibi gösterir; yanıt için güncellenmelidir.
- Etkilenen projeler: `windows-agent`, `rc_core`, `rc_ui`, `mobile-app`, `protocol`.
