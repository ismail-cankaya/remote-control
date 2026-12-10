# ADR-0005: Windows ajanı = servis + oturum yardımcısı

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-10
- **Karar veren:** Kullanıcı (ihtiyaç) / Öneri (mimari)

## Bağlam
PC uzaktan yeniden başlatıldığında veya oturum kapatıldığında, kimse oturum açmadan da erişilebilir kalmalı. Ancak Windows servisleri Session 0'da çalışır ve kullanıcının masaüstünü yakalayamaz, girişi enjekte edemez.

## Karar
- `rc-service.exe`: LocalSystem Windows servisi, otomatik başlangıç. Ağa açılan tek kapı: dinleyici, mDNS, eşleştirme, kimlik doğrulama; güç, sistem bilgisi, işlemler, dosyalar.
- `rc-session.exe`: Servis tarafından aktif kullanıcı oturumunda başlatılır (`WTSQueryUserToken` + `CreateProcessAsUser`). Ekran yakalama/kodlama/WebRTC, `SendInput`, kilitleme, ses, tray simgesi. Ağa doğrudan açılmaz; servisle yalnızca servisin erişebildiği bir named pipe üzerinden konuşur.

## Değerlendirilen Alternatifler
- **Oturum açılınca Görev Zamanlayıcı ile tek süreç:** Basit, ama yeniden başlatmadan sonra PC'ye ulaşılamaz.
- **Windows otomatik oturum açma:** Basit, ama güvenliği zayıflatır.

## Sonuçlar
- Olumlu: Yeniden başlatma sonrası erişim; ileride giriş ekranı yakalama mümkün.
- Olumsuz: IPC katmanı, oturum değişikliği izleme, yardımcı yeniden başlatma mantığı; dosya işlemleri SYSTEM yetkisiyle çalışır (tüm diske erişim — kişisel PC için kabul).
