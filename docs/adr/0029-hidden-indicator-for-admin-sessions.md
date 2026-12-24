# ADR-0029: Yönetici bağlantısında "ekran izleniyor" göstergesini gizleme

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-18
- **Karar veren:** Kullanıcı (PC'deki izin anahtarıyla, 2026-12-18)

## Bağlam
- Ekran yayını açıkken PC'de üst ortada "● Ekranınız uzaktan izleniyor — <kumanda>" göstergesi çıkar. Bu, tasarım dokümanındaki güvenlik ilkesidir ("İzleme görünürlüğü", §5) ve [ADR-0028](0028-secure-desktop-and-uipi.md) §5'te "her masaüstünde görünür" diye yazılıdır.
- Kullanıcı Faz 5 testlerinden sonra şunu istedi: telefondan **"yönetici olarak bağlan"** seçeneğiyle bağlanınca gösterge çıkmasın. Gerekçesi: yönetici bağlantısı zaten PC'nin Windows parolası ya da PC'de onayla açılıyor.
- Bu, izleme görünürlüğü ilkesini değiştirir. Göstergesiz izleme kötüye kullanılırsa (parolayı bilen biri, PC'deki kişiden habersiz izler) zararı büyüktür. Bu yüzden kararı kullanıcı verir.

## Karar
1. **Kumanda:** Ekran sekmesinde "Yayını başlat"ın yanında **"Yönetici olarak bağlan"** seçeneği. `screen.start {…, hideIndicator: true}` gönderir.
2. **Ajan:**
   - Gösterge, yayın başlarken **her zaman** açılır.
   - `hideIndicator` istenmişse ajan yayın başında hemen yönetici onayı ister (`screen.elevationRequired {reason: "admin_session"}`). Onay, ADR-0028'deki yöntemle verilir (Windows parolası ya da PC'de onay; yöntem PC'de seçilidir).
   - Onay **verildikten sonra** gösterge kapanır. Onaysız ya da reddedilmiş yayında gösterge açık kalır.
   - Onay ve "göstergesiz yayın" günlüğe her zaman yazılır (`service.log`: kumanda adı, saat, yöntem).
3. **PC'deki izin anahtarı:** "Bu cihaz" ekranında **"Yönetici bağlantısında göstergeyi gizlemeye izin ver"** ayarı. Varsayılan **kapalı**. Ayar yalnız yerel yönetim kanalından (`admin.settings.set`) değişir; kumanda değiştiremez (onay yöntemi ayarıyla aynı kural). Kapalıyken `screen.start {hideIndicator: true}` reddedilir (`permission_denied`, `reason: indicator_not_allowed`; yayın kurulmaz) ve kumandaya "PC göstergeyi gizlemeye izin vermiyor" gösterilir. Kullanıcı seçeneği kapatıp normal bağlanabilir.
4. Güvenli masaüstünde zaten gösterge yoktur; bu değişmez.

5. **Kumandadaki seçim (5.4.1):** Yönetici Modu (ADR-0063) açık **ve** PC'deki izin açıksa "Yönetici olarak bağlan" seçili gelir; kullanıcı kaldırabilir. İzin kapalıysa seçenek seçilemez ve nedeni yazar; yayın göstergeyle açılır. İzin yayın başlarken kapanmışsa hata ekranında **Göstergeyle başlat** çıkar. PC'deki koşullar (1–3) değişmez: izin varsayılan kapalıdır ve yalnız PC'den açılır.

## Değerlendirilen Alternatifler
- **PC'de izin anahtarı olmadan** (yalnız yönetici onayı yeter): parolası bilinen her eşleşmiş kumanda PC'deki kişiden habersiz izleyebilirdi; kullanıcı varsayılanı kapalı izin anahtarını seçti.
- **Göstergeyi tamamen kaldırmak ya da kumandadan kapatılabilir yapmak:** onaysız göstergesiz izleme açar; reddedildi.
- **Gösterge yerine daha küçük/tepsi simgesi:** görünürlük korunur ama kullanıcının isteği karşılanmaz; istenirse ayrıca eklenebilir.

## Sonuçlar
- Olumlu: Kullanıcı kendi PC'sine göstergesiz bağlanabilir; görünürlük yalnız kimliği kanıtlanmış (parola / PC'de onay) bağlantıda ve PC sahibinin önceden izniyle kalkar.
- Olumsuz / maliyet: İzleme görünürlüğü ilkesi zayıflar; tasarım dokümanı §5 ve ADR-0028 §5 güncellenir. Yayın başında bir onay adımı daha.
- Etkilenen projeler:
  - `protocol/` (`screen.start.hideIndicator`, `elevationRequired.reason: admin_session`, `admin.settings` alanı),
  - `windows-agent/` (`screen.Manager`, `config`),
  - `packages/rc_core`, `packages/rc_ui` (Ekran sekmesi seçeneği, "Bu cihaz" ayarı).
