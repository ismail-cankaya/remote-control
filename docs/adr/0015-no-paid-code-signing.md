# ADR-0015: Ücretli kod imzalama yok; Defender istisnası önerilir

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-10
- **Karar veren:** Öneri

## Bağlam
SYSTEM olarak çalışan, ekran yakalayıp giriş enjekte eden imzasız bir program Defender tarafından RAT olarak algılanabilir.

## Karar
Kişisel kullanım için ücretli sertifika alınmaz. Kurulum paketi, kurulum klasörü için Defender istisnası eklemeyi kullanıcı onayıyla önerir. APK kullanıcının kendi anahtarıyla imzalanır.

## Sonuçlar
- Olumsuz: SmartScreen uyarıları; başka bilgisayarlara dağıtım zahmetli.
