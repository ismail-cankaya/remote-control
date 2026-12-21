# ADR-0034: Bağlantı kopunca otomatik yeniden bağlanma

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-21
- **Karar veren:** Kullanıcı

## Bağlam
Kumandada (`rc_ui` → `desktop-app`, `mobile-app`) cihaz paneli ajana tek kalıcı bağlantı tutar (`AgentSessionNotifier`). Bağlantı koparsa durum hataya geçer ve kullanıcı "Yeniden bağlan"a basmalıdır; hatalar bilerek otomatik denenmiyordu, çünkü parmak izi uyuşmazlığında yeniden bağlanmak güvenlik uyarısını gizlerdi. Faz 7 kabul ölçütü: "bağlantı kopunca otomatik yeniden bağlanma; anlaşılır Türkçe hata mesajları". Kopmalar gerçek kullanımda sık: Wi-Fi geçişi, telefonun uykuya girmesi, VPN (Tailscale) yeniden bağlanması, PC'nin uykudan dönmesi.

## Karar
1. **Ne zaman:** yalnız geçici hatalarda — bağlantının beklenmedik kapanması (`RcConnectionClosedException`), ulaşılamama (`RcUnreachableException`), zaman aşımı (`RcTimeoutException`). **Denenmez:** parmak izi uyuşmazlığı (`RcPinMismatchException`), eşleştirmenin iptali (`RcPairingException`, örn. `revoked`), ajanın döndürdüğü yetki hataları (`RcRemoteException`), protokol uyuşmazlığı (`RcProtocolMismatchException`); bunlar bugünkü hata ekranında kalır.
2. **Nasıl:** artan aralıklar 1, 2, 4, 8, 16, 30 sn, sonra 30 sn'de sabit (±%20 sapma); cihaz ekranı açık olduğu sürece sınırsız. Uygulama ön plana dönünce ve kullanıcı "Şimdi dene"ye basınca bekleme beklemeden denenir. Kullanıcı panelden çıkınca denemeler durur.
3. **Arayüz:** panel içeriği son bilinen haliyle kalır, üstte "Yeniden bağlanıyor… (n. deneme)" şeridi ve "Şimdi dene" düğmesi; yeniden bağlanınca şerit kaybolur ve veriler tazelenir. Kalıcı hatalarda bugünkü hata ekranı.
4. **Ekran yayını:** bağlantı koptuğunda yayın açıksa, yeniden bağlanınca **bir kez** aynı monitör ve kaliteyle otomatik yeniden başlatılır. Yönetici onayı taşınmaz (yeniden istenir). Yeniden başlatma tutmazsa görünümde "Yayın kesildi" ve "Yeniden başlat" düğmesi. Ajan tarafında değişiklik gerekmez: kopan sahibin yayını `ConnClosed` ile kapanır, yeni `screen.start` "meşgul" almaz.
5. **Dosya aktarımları:** kopmada yarım kalan aktarımlar yeniden bağlanınca mevcut sürdürme (HTTP `Range` + `ETag`) ile bir kez otomatik sürdürülür; tutmazsa listede "Sürdür" düğmesi.
6. **Hata mesajları:** her `RcClientException` türü için tek yerde Türkçe, ne yapılacağını söyleyen metin (örn. "PC'ye ulaşılamıyor — aynı ağda mısınız, VPN açık mı?").

## Değerlendirilen Alternatifler
- **Bugünkü gibi elle:** kabul ölçütünü karşılamaz; kısa kopmalarda her seferinde düğmeye basmak gerekir.
- **Sabit aralıkla deneme (örn. 5 sn):** PC kapalıyken pili ve ağı gereksiz kullanır; kısa kopmada ise yavaş kalır.
- **Ağ değişikliği dinleme (`connectivity_plus`):** daha hızlı tepki verir ama yeni bağımlılık; uygulama ön plana dönüşü ve artan aralık yeterli. Gerekirse sonra eklenir.
- **Her hatada yeniden deneme:** parmak izi uyuşmazlığı uyarısını gizler; güvenlik ilkesine aykırı (ADR-0012).

## Sonuçlar
- Olumlu: kısa kopmalar kullanıcıya hissettirilmeden kapanır; ekran ve aktarım kaldığı yerden devam eder; güvenlik hataları yine durdurur.
- Olumsuz / maliyet: `rc_ui`'de bağlantı durum makinesi büyür (yeniden bağlanıyor durumu, sağlayıcıların yeniden kurulması); test için sahte saat ve kopma senaryoları gerekir.
- Etkilenen projeler: `packages/rc_ui` (oturum sağlayıcısı, panel, ekran görünümü, aktarımlar, l10n), `packages/rc_core` (gerekirse hata türlerinin ayrıştırılması), `desktop-app` ve `mobile-app` testleri.
