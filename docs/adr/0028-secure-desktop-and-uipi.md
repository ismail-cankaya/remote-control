# ADR-0028: Güvenli masaüstü (UAC, kilit ekranı) ve yükseltilmiş pencerelere giriş

- **Durum:** Önerildi
- **Tarih:** 2026-12-17
- **Karar veren:** —

## Bağlam
`rc-session` kullanıcının belirteciyle, normal bütünlük düzeyinde çalışır ([ADR-0005](0005-windows-agent-service-and-session-helper.md)). Bunun iki sonucu var (raporun açık konusu §8/6):

- **UIPI:** Normal bütünlükteki bir süreç, yönetici olarak çalışan pencerelere (Görev Yöneticisi, yönetici komut istemi, kurulum programları) `SendInput` ile giriş gönderemez. Bu pencereler görünür ama tıklanamaz.
- **Güvenli masaüstü:** UAC onay penceresi ve kilit/oturum açma ekranı ayrı bir masaüstündedir (`Winlogon`). Kullanıcı belirteciyle bu masaüstü ne yakalanabilir ne de ona giriş gönderilebilir:
  - UAC sorusu açılınca görüntü donar/kararır ve uzaktan "Evet" denemez;
  - Faz 2'deki "Kilitle"den sonra PC uzaktan açılamaz.

Servis zaten SYSTEM olarak çalışıyor.

## Karar
**Yayın sırasında ekran ve giriş işini, kullanıcı oturumunda SYSTEM belirteciyle çalışan ayrı bir yardımcı süreç yapar.**

1. **Başlatma:** Servis kendi belirtecini çoğaltır (`DuplicateTokenEx`), oturum kimliğini etkin konsol oturumuna ayarlar (`SetTokenInformation(TokenSessionId)`) ve `CreateProcessAsUser` ile aynı ikiliyi ekran kipinde başlatır (`rc-session.exe --screen`).
   - Bu süreç yalnız yayın süresince yaşar.
   - Pencere ve tepsi simgesi açmaz; yalnız servisin medya pipe'ı ile konuşur.
   - Tepsi, ses, kilit ve oturum kapatma gibi işler normal `rc-session`'da kalır.
2. **Masaüstü izleme:** Ekran kipi giriş masaüstünü izler (`OpenInputDesktop`).
   - Değişince (`Default` ↔ `Winlogon`) FFmpeg'i yeni masaüstünde yeniden başlatır (`STARTUPINFO.lpDesktop`) ve kendi giriş iş parçacığını `SetThreadDesktop` ile taşır.
   - Kumandaya `screen.desktopChanged` olayı gider; kısa donma kabul edilir.
3. **Giriş:** SYSTEM bütünlüğünde `SendInput` UIPI'ye takılmaz; yükseltilmiş pencereler, UAC sorusu ve oturum açma ekranı (parola yazma dahil) kontrol edilebilir.
4. **Güvenlik sınırı:**
   - Ekran kipine yalnız servis bağlanabilir (pipe ACL'si: SYSTEM).
   - Komutlar yalnız eşleşmiş ve `screen.control` yetkisi olan kumandadan gelir.
   - Yayın açıkken PC'de "ekran izleniyor" göstergesi her masaüstünde görünür; güvenli masaüstünde gösterge yoktur, bu bilinen bir sınırlamadır.

## Değerlendirilen Alternatifler
- **Kabul edilen sınırlama (yardımcı kullanıcı belirteciyle):**
  - En basiti.
  - Ama UAC sorusu, yönetici pencereleri ve kilit ekranı uzaktan kullanılamaz; "Kilitle" tek yönlü olur.
  - Kişisel kullanımda sık rastlanır (kurulumlar, Görev Yöneticisi).
- **`uiAccess=true` imzalı yardımcı:**
  - UIPI'yi aşar.
  - Ama güvenilir bir sertifikayla imza ve `Program Files` altında kurulum gerektirir; güvenli masaüstünü yine göremez.
- **Yönetici olarak çalışan yardımcı (yükseltilmiş kullanıcı belirteci):** UIPI'yi aşar ama UAC ve kilit ekranını göremez; her oturumda UAC onayı ister.

## Sonuçlar
- Olumlu:
  - Uzaktan tam kontrol: UAC, yönetici pencereleri, kilit ekranından oturum açma.
  - RustDesk ve AnyDesk gibi araçların izlediği yol.
- Olumsuz / maliyet:
  - Kullanıcı oturumunda SYSTEM yetkili bir süreç çalışır; saldırı yüzeyi pipe ve DataChannel'dan gelen girişle sınırlıdır ve yalnız eşleşmiş kumanda kullanabilir.
  - Masaüstü değişiminde yaklaşık 0,5–1 sn kesinti olur.
  - Oturum açma ekranında ses ve pano yoktur.
- Etkilenen projeler:
  - `windows-agent`: servis ekran kipi başlatıcısı, `rc-session --screen`, masaüstü izleme.
  - `protocol`: `screen.desktopChanged`.
  - `packages/rc_ui`: masaüstü değişiminde bilgi bandı.
