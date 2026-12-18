# ADR-0029: Yönetici bağlantısında "ekran izleniyor" göstergesini gizleme

- **Durum:** Önerildi
- **Tarih:** 2026-12-18
- **Karar veren:** Kullanıcı (bekliyor)

## Bağlam
- Ekran yayını açıkken PC'de üst ortada "● Ekranınız uzaktan izleniyor — <kumanda>" göstergesi çıkar. Bu, tasarım dokümanındaki güvenlik ilkesidir ("İzleme görünürlüğü", §5) ve [ADR-0028](0028-secure-desktop-and-uipi.md) §5'te "her masaüstünde görünür" diye yazılıdır.
- Kullanıcı Faz 5 testlerinden sonra şunu istedi: telefondan **"yönetici olarak bağlan"** seçeneğiyle bağlanınca gösterge çıkmasın. Gerekçesi: yönetici bağlantısı zaten PC'nin Windows parolası ya da PC'de onayla açılıyor.
- Bu, izleme görünürlüğü ilkesini değiştirir. Göstergesiz izleme kötüye kullanılırsa (parolayı bilen biri, PC'deki kişiden habersiz izler) zararı büyüktür. Bu yüzden kararı kullanıcı verir.

## Karar (öneri)
1. **Kumanda:** Ekran sekmesinde "Yayını başlat"ın yanında **"Yönetici olarak bağlan"** seçeneği. `screen.start {…, hideIndicator: true}` gönderir.
2. **Ajan:**
   - Gösterge, yayın başlarken **her zaman** açılır.
   - `hideIndicator` istenmişse ajan yayın başında hemen yönetici onayı ister (`screen.elevationRequired {reason: "admin_session"}`). Onay, ADR-0028'deki yöntemle verilir (Windows parolası ya da PC'de onay; yöntem PC'de seçilidir).
   - Onay **verildikten sonra** gösterge kapanır. Onaysız ya da reddedilmiş yayında gösterge açık kalır.
   - Onay ve "göstergesiz yayın" günlüğe her zaman yazılır (`service.log`: kumanda adı, saat, yöntem).
3. **PC'deki izin anahtarı:** "Bu cihaz" ekranında **"Yönetici bağlantısında göstergeyi gizlemeye izin ver"** ayarı. Varsayılan **kapalı**. Ayar yalnız yerel yönetim kanalından (`admin.settings.set`) değişir; kumanda değiştiremez (onay yöntemi ayarıyla aynı kural). Kapalıyken `hideIndicator` yok sayılır ve kumandaya "PC bu seçeneğe izin vermiyor" gösterilir.
4. Güvenli masaüstünde zaten gösterge yoktur; bu değişmez.

## Değerlendirilen Alternatifler
- **PC'de izin anahtarı olmadan** (yalnız yönetici onayı yeter): kullanıcının isteğine en yakın olanı. Ama parolası bilinen her eşleşmiş kumanda PC'deki kişiden habersiz izleyebilir; "PC'de onay" yönteminde ise PC başındaki kişi zaten onay verdiği için sorun yok. Kişisel kullanım için kabul edilebilir; kullanıcı seçerse 3. madde çıkar.
- **Göstergeyi tamamen kaldırmak ya da kumandadan kapatılabilir yapmak:** onaysız göstergesiz izleme açar; reddedildi.
- **Gösterge yerine daha küçük/tepsi simgesi:** görünürlük korunur ama kullanıcının isteği karşılanmaz; istenirse ayrıca eklenebilir.

## Sonuçlar
- Olumlu: Kullanıcı kendi PC'sine göstergesiz bağlanabilir; görünürlük yalnız kimliği kanıtlanmış (parola / PC'de onay) bağlantıda ve PC sahibinin önceden izniyle kalkar.
- Olumsuz / maliyet: İzleme görünürlüğü ilkesi zayıflar; tasarım dokümanı §5 ve ADR-0028 §5 güncellenir. Yayın başında bir onay adımı daha.
- Etkilenen projeler:
  - `protocol/` (`screen.start.hideIndicator`, `elevationRequired.reason: admin_session`, `admin.settings` alanı),
  - `windows-agent/` (`screen.Manager`, `config`),
  - `packages/rc_core`, `packages/rc_ui` (Ekran sekmesi seçeneği, "Bu cihaz" ayarı).
