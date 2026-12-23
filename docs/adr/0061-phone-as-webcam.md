# ADR-0061: Telefonu kamera yapma

- **Durum:** Önerildi (sürümü yapılırken kesinleşir)
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (özellik); ayrıntılar öneridir

## Bağlam
Kamerası olmayan bilgisayarda görüntülü görüşme için telefonun kamerası kullanılmak isteniyor.

## Karar
1. **İki adım:** 2.4.0'da görüntü PC uygulamasında, 2.4.1'de bütün uygulamalarda sanal kamera olarak.
2. **Yayın** ekran yayınıyla aynı yoldan gider: telefondan WebRTC, H.264, yalnız yerel ağ (ADR-0030). Ses gönderilmez.
3. **Kamerayı yalnız telefondaki kullanıcı başlatır.** Bilgisayar isteyebilir, açamaz. Yayın sırasında sürekli bildirim durur; bağlantı kopunca kamera kapanır.
4. **Sanal kamera** Windows 11'in `MFCreateVirtualCamera` desteğiyle yapılır: kurulum bir COM medya kaynağını kaydeder, kaldırma siler. Çekirdek sürücüsü yoktur; kamera yalnız o kullanıcıya görünür.
5. Windows 10'da sanal kamera sunulmaz, 2.4.0 çalışır.

## Değerlendirilen Alternatifler
- **DirectShow süzgeci:** Windows 10'da da çalışır, ama yeni uygulamaların bir bölümü göstermez.
- **Çekirdek sürücüsü ya da OBS Sanal Kamera:** imza ya da ayrı program kurulumu ister.

## Sonuçlar
- Olumlu: sürücü ve üçüncü taraf program gerekmez.
- Olumsuz: sanal kamera Windows 11 ister; medya kaynağı düşük yetkili hizmette çalıştığından görüntü aktarımı özel tasarım ister. En düşük Windows yapısı 2.4.1'de resmî belgeden doğrulanacak.
- Etkilenen projeler: `mobile-app`, `agent-core`, `rc_core`, `rc_ui`, `desktop-app`, `installer`, `protocol`.
