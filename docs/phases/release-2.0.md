# 2.0.0 — Dosya arama ve klasör indirme

- **Dal:** `feature/file-search-and-folder-download` (`release/1.15.3` üzerinden)
- **Durum:** 🚧 Devam ediyor
- **Karar:** [ADR-0057](../adr/0057-file-search-and-folder-download.md)

## Amaç
Bilgisayardaki dosyaları adıyla aramak ve bir klasörü tek seferde indirmek; telefondan ve bilgisayardan bilgisayara.

## Adımlar
- [x] **1.** ADR ve plan
- [ ] **2.** `windows-agent`: `fs.search` (gezme, eşleşme, sınırlar, yetenek), protokol belgesi ve vektörler
- [ ] **3.** `rc_core` ve `rc_ui`: arama sayfası
- [ ] **4.** `rc_ui`, `desktop-app`, `mobile-app`: klasör indirme
- [ ] **5.** Sürüm 2.0.0, kılavuz, kod açıklamaları, tam test, paketler
- [ ] **6.** Bağımsız inceleme ve düzeltmeler

## Gerçek cihazda denenecekler
- [ ] Telefondan bir klasörün içinde ve bütün bilgisayarda arama; sonuçtaki dosya açılıyor, klasöre gidiliyor.
- [ ] Telefona alt klasörlü bir klasör iniyor; `Download/RemoteControl/<klasör>` altında düzeni aynı.
- [ ] Klasör inerken Wi-Fi kesilip gelince kaldığı yerden sürüyor.
- [ ] Bilgisayardan bilgisayara arama ve klasör indirme.
- [ ] 1.15.3 ajanına bağlanınca arama düğmesi yok, klasör indirme çalışıyor.

## İlerleme Notları
