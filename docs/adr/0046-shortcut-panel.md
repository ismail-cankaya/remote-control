# ADR-0046: Kısayol paneli

- **Durum:** Kabul
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (panel, ara sürümlere bölme, serbest komut olmaması); ayrıntılar öneridir

## Bağlam
Kullanıcı sık yaptığı işleri tek dokunuşla yapmak istiyor: uygulama açma, medya, kilitleme, kendi tuş birleşimleri.

## Karar
1. **Yeni bölüm:** Windows cihazlarında **Kısayollar**. PC'deki Genel bakış'ta ilk sekiz düğme doğrudan çalışır.
2. **Üç tür düğme:** yüklü uygulama, hazır eylem (medya, ses, kilit), tuş birleşimi (1.5.1). Serbest komut, dosya yolu, bağımsız değişken ve metin yazma yoktur.
3. **Kayıt kumandadadır** (`AppPrefs.shortcuts`), cihaz başına sayfa listesi; her sayfada en çok 24 düğme. Ajan kısayolları bilmez, yalnız tek tek eylemi görür. Tanınmayan ya da bozuk düğme okunurken atlanır.
4. **Hazır düzen:** kullanıcı düzenlemediyse medya, ses ve kilit düğmeleri görünür.

5. **Tuş birleşimi** (1.5.1): Ctrl, Shift, Alt, Win ve bir tuş, en çok dört tuş. Ajanın yeni `input.keys` metodu yalnız bilinen tuş kodlarını kabul eder; basılanları hata olsa da bırakır. Kumanda ekran denetiminde aynı tuşları zaten gönderebildiği için ayrı izin yoktur. Yönetici pencereleri birleşimi almaz.

6. **Sayfalar ve sıra** (1.5.2): cihaz başına en çok sekiz adlandırılabilir sayfa; düğmeler sürüklenerek sıralanır. Tuş birleşimine hazır simgelerden biri seçilir; uygulama ve eylemler kendi simgesini kullanır.

## Değerlendirilen Alternatifler
- **Kısayolları PC'de saklamak:** bütün kumandalar aynı paneli görürdü; yeni protokol ve eşitleme gerekir, telefon ile PC'nin istediği düğmeler farklıdır.
- **Komut satırı düğmesi:** kullanıcı istemedi; çalınan bir telefonla her şeyi çalıştırır.

## Sonuçlar
- Olumlu: 1.5.0 için ajan ve protokol değişmez.
- Olumsuz: uygulama kaldırılıp yeniden kurulursa kimliği değişebilir; düğme yeniden eklenir.
- Etkilenen projeler: `rc_ui`; 1.5.1'de `windows-agent`, `rc_core`, `protocol`.
