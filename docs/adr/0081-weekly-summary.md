# ADR-0081: Haftalık özet

- **Durum:** Kabul (5.6.12)
- **Tarih:** 2026-12-24
- **Karar veren:** Öneri (plan onaylı)

## Bağlam
Telefon yalnız bugünü gösteriyordu. Kuralın işe yarayıp yaramadığı bir haftaya bakınca anlaşılıyor.

## Karar
1. Özet **yedi gündür**: bugün biten yedi gün ve geriye doğru haftalar (kayıtlar 90 gün durur). Takvim haftası yerine yedi gün seçildi; hafta ortasında da önceki yedi günle karşılaştırılabilir.
2. Günlük toplam, verilen ek süreler, en çok kullanılan 15 uygulama ve kategoriler gösterilir. Yeni bir şey izlenmez; süre sınırının kayıtlarından çıkarılır. Yalnız verilen ek süreler bundan sonra gün gün saklanır.
3. **Eksik kayıt açıkça yazılır:** bilgisayar açıkken hizmetin kapalı kaldığı süre (ADR-0075) günün altında ve üstte görünür.
4. Özet telefondan istendiğinde hesaplanır, internete gönderilmez, bildirimle gelmez.
5. Çocuk kendi özetini bilgisayardan aynı biçimde görür. Bilgisayarın başındaki, Yönetici Modu kapalıyken başkasınınkini göremez (ADR-0074).

## Değerlendirilen Alternatifler
- **Her pazar bildirim:** istenmeyen bildirim olur; sayfa her zaman açılabilir.
- **Uygulama başına gün gün döküm:** çocuğu izlemeye yaklaşır; kural koymak için gereken toplam yeterli.

## Sonuçlar
- Olumlu: süre, ek süre ve boşluk tek sayfada.
- **Sınır:** 5.6.12'den önce verilen ek süreler özette yoktur. Kapalı kalma süresi yalnız sınır konmuş bilgisayarda ölçülür ve yaklaşık olarak günlere dağıtılır.
- **Sınır:** kategoriler bugünkü seçime göre hesaplanır, o günkine göre değil.
- Etkilenen projeler: `windows-agent`, `rc_core`, `rc_ui`, `protocol`.
