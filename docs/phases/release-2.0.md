# 2.0.0 — Dosya arama ve klasör indirme

- **Dal:** `feature/2.0-file-search-and-folder-download` (`release/1.15.3` üzerinden)
- **Durum:** ✅ Tamamlandı; İsmail cihazda denedi, sorunsuz dedi (2026-12-24)
- **Karar:** [ADR-0057](../adr/0057-file-search-and-folder-download.md)

## Amaç
Bilgisayardaki dosyaları adıyla aramak ve bir klasörü tek seferde indirmek; telefondan ve bilgisayardan bilgisayara.

## Adımlar
- [x] **1.** ADR ve plan
- [x] **2.** `windows-agent`: `fs.search` (gezme, eşleşme, sınırlar, yetenek), protokol belgesi ve vektörler
- [x] **3.** `rc_core` ve `rc_ui`: arama sayfası
- [x] **4.** `rc_ui`, `desktop-app`, `mobile-app`: klasör indirme
- [x] **5.** Sürüm 2.0.0, kılavuz, kod açıklamaları, tam test, paketler
- [x] **6.** Bağımsız inceleme ve düzeltmeler

## Gerçek cihazda denenecekler
İsmail cihazda denedi, sorunsuz dedi (2026-12-24). Aşağıdaki adımların hangilerinin denendiği ayrıca yazılmadı.

- [ ] Telefondan bir klasörün içinde ve bütün bilgisayarda arama; sonuçtaki dosya açılıyor, klasöre gidiliyor.
- [ ] Telefona alt klasörlü bir klasör iniyor; `Download/RemoteControl/<klasör>` altında düzeni aynı.
- [ ] Klasör inerken Wi-Fi kesilip gelince kaldığı yerden sürüyor.
- [ ] Bilgisayardan bilgisayara arama ve klasör indirme.
- [ ] 1.15.3 ajanına bağlanınca arama düğmesi yok, klasör indirme çalışıyor.

- [ ] Telefonda `.vscode` gibi noktayla başlayan alt klasör `_.vscode` olarak iniyor.

## İlerleme Notları
- **2026-12-24 —** İsmail cihazda denedi, sorunsuz dedi (2026-12-24). `test` ve `main` dallarına alındı.
- **2026-12-23 — Kodlandı ve bağımsız incelendi.** Düzeltilenler: kilitli dosya bütün klasörü durduruyordu; kesik liste tamamlandı görünüyordu; dosya biterken gelen duraklatma ve mobil veri bekletmesi kayboluyordu; kaynak disk çıkınca kalanlar atlanıp "tamamlandı" yazıyordu; aynı dosya iki satırdan inince yarım dosya paylaşılıyordu; aramada ağ paylaşımına giden bağ süreyi aşabiliyordu. Gerçek cihazda **denenmedi**.
