# ADR-0023: PC dosya sistemine erişim kapsamı ve yetkisi

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-16
- **Karar veren:** Kullanıcı (kapsam: tüm yerel sürücülere tam erişim, 2026-12-16) / Öneri (geri kalanı)

## Bağlam
Dosya işlemleri oturum açılmamışken de çalışmalı (tasarım Hedef 5), bu yüzden `rc-service` (SYSTEM) üzerinden yapılır. SYSTEM tüm diske erişir: diğer kullanıcıların dosyaları, `C:\Windows`, ajanın kendi gizli verisi (`C:\ProgramData\RemoteControl`: kimlik anahtarı, `paired.json`, `admin.token`). Ayrıca:
- **Geri Dönüşüm Kutusu** kullanıcıya özeldir (`$Recycle.Bin\<SID>`); SYSTEM olarak "geri dönüşüme gönder" dosyayı SYSTEM'in kutusuna koyar — kullanıcı onu kendi kutusunda göremez.
- **Eşlenmiş ağ sürücüleri** kullanıcının oturumuna aittir; SYSTEM görmez.
- SYSTEM'in oluşturduğu dosyaların sahibi Administrators olur; izinler üst klasörden devralınır.
- Sembolik bağlar / junction'lar (`C:\Users\<ad>\Application Data` gibi) özyinelemeli silmede hedefin silinmesine yol açabilir.

## Karar
- **Kapsam:** Tüm yerel sabit ve çıkarılabilir sürücüler, SYSTEM yetkisiyle — işlem sonlandırmadaki "eşleşmiş cihaz tam güvenilir" kararıyla tutarlı ([ADR-0021](0021-pc-control-actions.md)). Ağ ve eşlenmiş sürücüler v1'de yok.
- **Her zaman yasak (okuma dahil):** Ajanın veri klasörü `%ProgramData%\RemoteControl` ve kurulum klasörü (yazma) → `permission_denied`. Böylece telefon ajanın kimlik anahtarını okuyamaz, eşleşme listesini veya çalışan ikili dosyaları değiştiremez. Denetim yol normalleştirildikten **ve** bağlar çözüldükten sonra yapılır (`GetFinalPathNameByHandle`).
- **Kısayollar (`fs.roots`):** Sürücüler + etkin konsol kullanıcısının Masaüstü / Belgeler / İndirilenler klasörleri (oturum varsa yardımcıdan, yoksa son oturum açan kullanıcının profilinden — `ProfileList` kayıt defteri).
- **Silme:** Oturum açıksa `rc-session` üzerinden kullanıcının Geri Dönüşüm Kutusu'na (`IFileOperation`, `FOFX_RECYCLEONDELETE`). Oturum yoksa veya kullanıcının silme yetkisi yoksa ajan geri dönüşüme **göndermez**; `unavailable` + neden döner, arayüz "Kalıcı olarak silinsin mi?" sorar ve `permanent: true` ile servis siler. Kalıcı silme bağların **içine inmez**, yalnız bağı siler.
- **Bağlar:** Listede `type: link` ve hedef türüyle gösterilir; içine girmek serbesttir (Explorer gibi), ama silme/yeniden adlandırma bağın kendisine uygulanır.
- **Gizli ve sistem dosyaları:** Listede `hidden` işaretiyle gelir; arayüzde "Gizli dosyaları göster" varsayılan **kapalı**.

> **Uygulama notu (2026-12-16, Faz 3 planı):** Geri dönüşüm için `IFileOperation` yerine aynı davranışı veren ve COM arayüz tablosu gerektirmeyen `SHFileOperationW` (`FO_DELETE`, `FOF_ALLOWUNDO|FOF_NOCONFIRMATION|FOF_NOERRORUI|FOF_SILENT`) kullanılır.

## Değerlendirilen Alternatifler
- **Yalnız kullanıcı profili + veri sürücüleri (C:\Windows, Program Files hariç):** Daha güvenli, ama kişisel PC'de log/yapılandırma dosyalarına erişimi engeller ve "tam güvenilir cihaz" kararıyla çelişir.
- **Sistem klasörlerinde salt okuma:** Orta yol; yazma hatalarını önler, ama bazı kullanıcı işleri (ör. `hosts` dosyası) engellenir. Kullanıcı seçerse kolayca eklenir (yasak listesine yazma kuralı).
- **Tüm dosya işlemlerini `rc-session` (kullanıcı kimliği) ile yapmak:** Doğal izinler ve doğru Geri Dönüşüm Kutusu, ama oturum yokken dosya erişimi olmaz — Hedef 5'i bozar.
- **SYSTEM ile geri dönüşüme gönderme:** Basit, ama dosya kullanıcının göremeyeceği kutuya gider; "geri alınabilir sandım" sürprizi yaratır.

## Sonuçlar
- Olumlu: Oturum açık değilken de dosya erişimi; ajanın sırları telefondan bile korunur; silme davranışı kullanıcının beklediği gibi.
- Olumsuz / maliyet: Eşleşmiş bir telefon PC'deki her dosyayı okuyup değiştirebilir (kumanda onaylarına dayanılır); geri dönüşümlü silme `rc-session`'a yeni bir IPC metodu (`fs.recycle`) ekler; yüklenen dosyaların sahibi Administrators olur.
- Etkilenen projeler: `windows-agent` (`rc-service`, `rc-session`), `protocol`, `packages/rc_ui`.
