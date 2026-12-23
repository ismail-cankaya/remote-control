# 2.6.0 — Cihaz adresleri

- **Dal:** `feature/2.6-device-addresses` (`main` üzerinden); 2.5.0 ile `release/2.6.0` dalında birleşir
- **Durum:** 👀 Gözden geçirmede; cihaz denemesi açık
- **Karar:** [ADR-0062](../adr/0062-kept-device-addresses.md)

## Adımlar
- [x] **1.** Elle eklenen adreslerde sınır yok, kendiliğinden silinmezler; öğrenilenlerin son 5'i tutulur
- [x] **2.** Cihaz listesinde durum; adresler ayrı sayfada türü ya da adıyla
- [x] **3.** Sürüm 2.6.0+65, kılavuz, kod açıklamaları
- [x] **4.** 2.5.0 ile `release/2.6.0` dalında birleştirme; birleşmiş hâlde bütün testler
- [ ] **5.** Windows kurulumu ve imzalı APK

## Gerçek cihazda denenecekler
- [ ] 6 adres ekle, uygulamayı yeniden aç: hepsi duruyor. Güncellemeden önceki adresler de duruyor.
- [ ] Bir adrese ad ver: cihaz sayfasında IP yerine ad görünür.
- [ ] Kapalı adresler varken fotoğraf yedeği ve bilgisayar uyarıları gecikmeden çalışır.
