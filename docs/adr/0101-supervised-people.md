# ADR-0101: Denetlediklerim

- **Durum:** Kabul (7.0.0)
- **Tarih:** 2026-12-30
- **Karar veren:** Kullanıcı (kişi listesi, yaşa göre süre, bağlı hesap, kişiye özel sözlerin kalkması); İsmail 2026-12-30'da "7.0.0'a başla" dedi. (öneri) işaretli maddeler öneridir

## Bağlam
6.6.3'teki "Kardeşime verdim" sözleri tek bir aileye göreydi. Uygulama başkalarının da işine yaramalı. Altyapı hazır: [çocuk profilleri](0073-child-profiles.md), [ortak hesap](0070-shared-account-and-parent-password.md) ve ["Şimdi çocuk kullanıyor"](0071-child-in-use-mode.md).

Bir eksik var. Bir hesabı profile bağlamak bugün hesabın kurallarını uygulamaz hâle getirir. Kuralları uygulama tek tek kopyalar, o günkü süre taşınmaz. İş yarıda kesilirse kuralların bir kısmı eksik kalabilir.

## Karar
### Kişiler
1. Dijital dengede **Denetlediklerim** listesi olur. Kişi, bugünkü çocuk profilinin kendisidir: ikinci bir kayıt türü açılmaz. En çok 10 kişi.
2. Kişi eklenir, düzenlenir ve silinir. Ad zorunlu, yaş aralığı isteğe bağlıdır (2-4, 5-7, 8-12, 13-17). Doğum tarihi istenmez. Yaş yalnız bu bilgisayarda ve eşleşmiş cihazlarda durur.
3. Yaş seçilince günlük süre dolu gelir. Kaydetmeden önce değiştirilebilir. Yaş seçilmezse sınır konmaz.

| Yaş | Okul günü | Hafta sonu |
|---|---|---|
| 2-4 | 30 dk | 60 dk |
| 5-7 | 60 dk | 90 dk |
| 8-12 | 90 dk | 120 dk |
| 13-17 | 120 dk | 180 dk |

4. Önerilen kullanım saatleri kişi eklerken yazılmaz, kişinin sayfasındaki öneride kalır (öneri).
5. Yaşı sonradan değiştirmek konmuş süreyi değiştirmez (öneri).

### Windows hesabı ve taşıma
6. Kişiye kendi Windows hesabı bağlanabilir. Kişinin bütün hesaplarındaki süre toplanır. Bu yalnız aynı bilgisayardaki hesaplar içindir.
7. Var olan profiller listede olduğu gibi görünür, hiçbir şey taşınmaz.
8. Sınırı olan bir Windows hesabı da listede görünür. Kişiye çevrilince kuralları, görevleri, bugünkü süresi, bugün verilen ek süre ve kullanım kaydı kişiye geçer.
9. Taşımayı **motor tek işlemde yapar**: ya hepsi geçer ya hiçbiri (öneri). Bunun için motora bir komut eklenir ve Dijital denge 1.3.0 olur. Eski motorda sınırı olan hesap bağlanmaz, güncelleme istenir.
10. Kişide ekran kilitlenmez ya da uyutulmaz, kararır (ADR-0073 §4). "Kilitle" ve "Uyut" kuralları karartmaya döner. Çevirmeden önce bu yazılır.

### Silme
11. Kişi silinince sınırları ve kullanım kaydı silinir, bağlı hesaplarda sınır kalmaz. Onay penceresi bunu açıkça yazar. Geri alınamaz.

### Koruma ve sözler
12. Koruma gevşemez: ekleme, bağlama, silme ve sınır değiştirme Yönetici Modu ister. Hesabı geri almak yine parola ister. Başka sınırsız yönetici yoksa hesap önce ortak yapılır.
13. Kişiye özel sözler ekranlardan, tepsiden, telefondan, kılavuzdan ve iki dilden kalkar: **Birine ver** ve **Geri al**.
14. Kişiyi seçerek bilgisayarı verme akışı 7.1.0'dadır. 7.0.0'da verme bugünkü gibi çalışır, yalnız sözleri değişir.

## Değerlendirilen Alternatifler
- **Kuralları uygulamanın kopyalaması** (yarım kalan ekranlardaki yol): motor sürümü gerektirmez ama bugünkü süreyi kaybeder ve yarıda kalabilir.
- **Kişi için yeni bir kayıt türü:** profille aynı işi yapardı, eski kayıtların çevrilmesi gerekirdi.
- **Yaş seçilince süreyi sormadan yazmak:** karar kullanıcının olmalı.

## Sonuçlar
- Olumlu: her aile kendi kişilerini ekler, kurulu düzen bozulmaz.
- Maliyet: önce Dijital denge 1.3.0 yayımlanmalı. Yayımlama ayrıca onay ister.
- **Sınır:** aynı kişinin iki bilgisayardaki süresi toplanmaz.
- **Sınır:** sınırı olan hesabı bağlamak Dijital denge 1.3.0 ister. Eski motorda kişi eklenir, sınırlı hesap bağlanmaz.
- Etkilenen projeler: `digital-balance` (motor ve ekranlar), `rc_ui`, `desktop-app`, `mobile-app`.
