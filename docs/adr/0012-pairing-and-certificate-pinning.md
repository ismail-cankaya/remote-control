# ADR-0012: Eşleştirme kodu + sertifika sabitleme + token

- **Durum:** Kabul edildi — elle kod girişi yolu [ADR-0017](0017-sas-pairing-for-manual-code-entry.md) ile ayrıntılandırıldı
- **Tarih:** 2026-12-10
- **Karar veren:** Öneri

## Bağlam
Ağdaki eşleşmemiş hiçbir cihaz komut gönderememeli (anti-hedef).

## Karar
- Her ajan ilk çalıştırmada cihaz ID'si ve kendinden imzalı TLS sertifikası üretir.
- Eşleştirme: ajan 6 haneli, 5 dk geçerli tek kullanımlık kod + QR (adres, port, sertifika parmak izi, kod) gösterir; 5 hatalı denemede kod geçersiz.
- Başarıda kumanda için uzun ömürlü token üretilir; kumanda sertifika parmak izini sabitler.
- Eşleşmemiş bağlantı yalnızca `hello` ve `pairing.*`.
- Ajan tarafında eşleşmiş cihaz listesi ve iptal.
- Sırlar işletim sisteminin güvenli deposunda (Windows DPAPI, Android Keystore).

## Sonuçlar
- Olumlu: CA'sız, internetsiz güvenli kanal.
- Olumsuz: Sertifika yenilenirse yeniden eşleştirme gerekir.
