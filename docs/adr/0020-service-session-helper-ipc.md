# ADR-0020: Servis ↔ oturum yardımcısı (`rc-session`) IPC ve yaşam döngüsü

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-11
- **Karar veren:** Öneri (kullanıcı planla birlikte onayladı)

## Bağlam
[ADR-0005](0005-windows-agent-service-and-session-helper.md) servis (SYSTEM, Session 0) + kullanıcı oturumunda yardımcı mimarisini seçti; Faz 2'de yardımcı ilk kez iş yapar (kilitle, ses, medya tuşları, aktif pencere). İki süreç arasındaki kanal yerel olmalı ve oturumdaki başka bir süreç ne yardımcıyı ne de servisi taklit edebilmeli. Kullanıcı oturumu açılıp kapanırken, kilitlenirken ve yardımcı çökerken servis doğru yardımcıyla konuşmalı.

## Karar
- **Kanal:** Named pipe; **sunucu servistir**. Ad her başlatmada yeni: `\\.\pipe\rcontrol-session-<32 hex rastgele>`. Servis boruyu `FILE_FLAG_FIRST_PIPE_INSTANCE`, tek örnek, uzak istemci reddi ile ve DACL `D:P(A;;GA;;;SY)(A;;0x12008b;;;<oturum kullanıcısının SID'i>)` ile (sahip servis = SYSTEM; kullanıcıya yalnız `FILE_GENERIC_READ | FILE_WRITE_DATA` — `GENERIC_WRITE` aynı adla yeni boru örneği açma hakkını da içerdiği için verilmez; uygulama sırasında sertleştirildi) **yardımcıyı başlatmadan önce** oluşturur; adı yardımcıya `--pipe` argümanıyla verir (önceden boru adı kapma — squatting — mümkün değil).
- **Karşılıklı doğrulama:** Servis, bağlanan istemcinin PID'ini (`GetNamedPipeClientProcessId`) kendi başlattığı yardımcının PID'iyle karşılaştırır; uymazsa bağlantıyı kapatır. Yardımcı, sunucunun PID'inin (`GetNamedPipeServerProcessId`) Session 0'da olduğunu doğrular.
- **Çerçeve:** 4 bayt (little-endian) uzunluk + [protokol](../../protocol/README.md) mesaj zarfı (aynı kodlayıcı, 1 MiB ve derinlik 64 sınırı). Servis istek gönderir (`session.info`, `session.lock`, `audio.*`, `media.key`); yardımcı yanıtlar. Yardımcıdan gelen istekler yok sayılır.
- **Hangi oturum:** Yalnız **etkin konsol oturumu** (`WTSGetActiveConsoleSessionId`) için tek yardımcı. Servis `SERVICE_CONTROL_SESSIONCHANGE` olaylarını (oturum açma/kapama, konsol bağlanma/ayrılma) dinler ve yardımcıyı uzlaştırır: konsol oturumunda kullanıcı varsa yardımcı çalışır, yoksa durdurulur. Uzak Masaüstü (RDP) oturumları v1 kapsamı dışında.
- **Başlatma:** `WTSQueryUserToken` + `CreateEnvironmentBlock` + `CreateProcessAsUser` (masaüstü `winsta0\default`), yardımcı exe'si servisle aynı klasörden. Yardımcı çökerse geri çekilmeli yeniden başlatma (1 s, 2 s, 4 s … en fazla 30 s); 1 dakika ayakta kalınca sayaç sıfırlanır.
- **Yetenekler:** Yardımcı bağlı değilse oturum gerektiren yetenekler `device.capabilities`'te `no_session` bildirilir ve ilgili metotlar `unavailable` döner.

## Değerlendirilen Alternatifler
- **Sabit boru adı:** Basit, ama oturumdaki bir süreç servisten önce aynı adı açıp yardımcıyı kandırabilir.
- **Yardımcı sunucu, servis istemci:** Servis her oturumdaki boruya bağlanmak zorunda kalır; taklit riski aynı, karmaşıklık fazla.
- **localhost TCP / gRPC:** Ağ yığınına açılır veya gereksiz bağımlılık ([rapor §3.2](../reports/2026-12-11-technology-and-architecture-options.md)).
- **Her oturuma bir yardımcı:** RDP/kullanıcı değiştirme senaryoları için gerekli olur; kişisel PC'de konsol oturumu yeterli.

## Sonuçlar
- Olumlu: Ağa açık yeni yüzey yok; kanal adı tahmin edilemez ve iki uç da doğrulanır; yeniden başlatma sonrası oturum açılınca yardımcı kendiliğinden gelir.
- Olumsuz / maliyet: Oturum izleme ve yeniden başlatma mantığı; RDP oturumunda kilit/ses çalışmaz.
- Etkilenen projeler: `windows-agent` (`rc-service`, `rc-session`), `protocol`.
