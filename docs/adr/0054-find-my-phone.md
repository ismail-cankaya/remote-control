# ADR-0054: Telefonumu bul

- **Durum:** Kabul
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (özellik); ayrıntılar öneridir
- **Dayandığı:** ADR-0024, ADR-0025

## Bağlam
Telefon evde kaybolunca bilgisayardan çaldırılmak isteniyor; zil çoğunlukla sessizdedir.

## Karar
1. **Yeni metot:** `android.ring` `{on?}` → `{ringing}`. `on` verilmezse yalnız durum döner; kumanda çalarken iki saniyede bir sorar.
2. **Ayrı anahtar, başta kapalı:** telefonda **Telefonumu bul**. Kapalıysa yetenek `no_permission`'dır, kumanda nereden açılacağını yazar.
3. **Ses:** alarm kanalı, en yüksek düzey, telefonun kendi hoparlörü ve titreşim. Zil kipi değiştirilmez. Eski alarm düzeyi saklanır ve susunca (uygulama kapandıysa sonraki açılışta) geri konur.
4. **Susma:** kilit açılınca, bildirime ya da **Sustur**'a dokununca, bilgisayardan ya da iki dakika sonra.

## Değerlendirilen Alternatifler
- **Zil kipini "normal" yapmak:** Rahatsız Etmeyin erişimi ister ve kullanıcının ayarını bozar.
- **Konum göstermek:** konum izni ve internet sunucusu gerektirir; sistem yerel ağda çalışır.

## Sonuçlar
- Olumlu: yeni Android izni gerekmez.
- Olumsuz: telefon kapalıysa, ağda değilse ya da uzaktan kontrol kapalıysa çalmaz. Rahatsız Etmeyin "tam sessizlik" kipinde alarmlar da kapalı olduğundan ses çıkmaz.
- Etkilenen projeler: `mobile-app`, `rc_core`, `rc_ui`.
