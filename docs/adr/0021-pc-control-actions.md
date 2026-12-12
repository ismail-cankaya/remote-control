# ADR-0021: PC kontrol eylemlerinin uygulanışı (güç, işlemler, yetenekler)

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-11
- **Karar veren:** Kullanıcı (işlem sonlandırma kapsamı: tüm işlemler; "zorla kapat": seçenek, varsayılan kapalı) / Öneri (geri kalanı)

## Bağlam
Faz 2 telefondan PC'yi kapatma/yeniden başlatma/uyku/hazırda bekletme/oturumu kapatma/kilitleme, işlem sonlandırma ve sistem bilgisini getirir. PC çoğu zaman başında kimse yokken kontrol edilir; eylemler SYSTEM yetkisiyle çalışır ([ADR-0005](0005-windows-agent-service-and-session-helper.md)). Tasarım §5.5: hassas eylemler **kumandada** onaylanır, ajan ek onay istemez.

## Karar
- **Kapat / yeniden başlat:** `InitiateSystemShutdownExW` (bkz. aşağıdaki değişiklik notu) — gecikme `0…600` sn (arayüz: Hemen, 30 sn, 1 dk, 5 dk), Windows'un kendi uyarısında "Uzaktan Kontrol: <kumanda adı>" mesajı. Gecikme sürerken `power.cancel` (`AbortSystemShutdownW`) iptal eder. `force: true` açık uygulamaları kaydetmeden kapatır (`bForceAppsClosed`); varsayılan arayüzde **kapalı** — açık uygulama kapanmayı engellerse PC açık kalır ve kumanda bunu bilir (`power.state`).
- **Uyku / hazırda beklet:** `SetSuspendState` yanıt gönderildikten ~1 sn sonra. Wake-on-LAN olmadığı için ([ADR-0004](0004-lan-and-vpn-only-networking.md)) arayüz "PC'yi telefondan uyandıramazsınız" uyarısı gösterir. Hazırda bekletme kapalıysa (`powercfg /h off`) yetenek `unsupported`.
- **Oturumu kapat:** `WTSLogoffSession` (konsol oturumu). **Kilitle:** yardımcıda `LockWorkStation` ([ADR-0020](0020-service-session-helper-ipc.md)).
- **İşlem sonlandırma:** `TerminateProcess`. Reddedilenler (`permission_denied`): PID 0 ve 4, Windows'un **kritik** işaretli işlemleri (`IsProcessCritical` — sonlandırılırsa mavi ekran), ajanın kendi süreçleri. Kapsam: **tüm oturumlardaki işlemler** (servisler dahil) — kişisel PC, eşleşmiş cihaz tam güvenilir (**kullanıcı kararı**, 2026-12-11).
- **Yetenekler:** `device.capabilities` her eylem için `available` | `no_session` | `unsupported` döner; oturum değişince eşleşmiş bağlantılara `device.capabilitiesChanged` olayı gider. Arayüz düğmeleri buna göre etkin/pasif olur.
- **Sistem bilgisi:** `github.com/shirou/gopsutil/v4` (saf Go, cgo yok) + pil için `GetSystemPowerStatus`; kumanda panel açıkken `system.info`'yu 3 sn'de bir sorar (abonelik yok).

> **Değişiklik (2026-12-12, Faz 2 son incelemesi):** İlk uygulama `InitiateShutdownW` kullanıyordu. Microsoft belgesine göre bu çağrı gecikme > 0 iken `SHUTDOWN_FORCE_SELF` ister ve oturum açık başka kullanıcı varken (servis SYSTEM olduğu için etkileşimli kullanıcı "başka" sayılır) `SHUTDOWN_FORCE_OTHERS` olmadan reddeder; yani gecikmeli veya zorlamasız istekler çalışmazdı. `InitiateSystemShutdownExW(NULL, mesaj, gecikme, force, restart, neden)` aynı davranışı (uyarı, `AbortSystemShutdownW` ile iptal, zorlamasızken uygulamaların bekletebilmesi) kısıtsız sağlar.
> **Değişiklik (2026-12-12):** `process.kill` isteğe bağlı `name` alır; PID'nin şu anki adı farklıysa (liste eskimiş, PID yeniden kullanılmış) ajan sonlandırmaz (`invalid_params`).

## Değerlendirilen Alternatifler
- **`shutdown.exe` alt süreci:** Kolay, ama çıktı ayrıştırma ve yerelleştirilmiş hata metinleri; API doğrudan hata kodu verir.
- **Ajan tarafında da onay penceresi:** Başında kimse olmayan PC'de eylemi kilitler; tasarım §5.5 reddetti.
- **Yalnız kullanıcı oturumlarındaki işlemleri sonlandırma:** Daha güvenli, ama donmuş bir servisi telefondan kapatmayı engeller (kullanıcıya soruldu).
- **Sistem bilgisi için olay aboneliği:** Daha az istek, ama sunucu tarafında abonelik yaşam döngüsü; LAN'da 3 sn'lik sorgu ihmal edilebilir.

## Sonuçlar
- Olumlu: Başında kimse olmayan PC'de eylemler takılmadan çalışır; kritik işlemler korunur; arayüz olmayan yetenekleri göstermez.
- Olumsuz / maliyet: Eşleşmiş bir telefon PC'de her işlemi sonlandırabilir ve (zorla seçilirse) kaydedilmemiş işi kaybettirebilir — kumandadaki onay penceresine dayanılır.
- Etkilenen projeler: `windows-agent`, `protocol`, `packages/rc_core`, `packages/rc_ui`.
