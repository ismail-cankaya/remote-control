# ADR-0116: Yönetici Modu açıkken sormadan görüşme

- **Durum:** Kabul (7.9.0 başlatma, 7.9.1 ekleme)
- **Tarih:** 2027-01-01
- **Karar veren:** Kullanıcı
- **Değiştirdiği:** [ADR-0067](0067-transparent-calls.md) madde 2 ve 8, 4.1.0 ekinin 2. maddesi, 4.2.0 ekinin 2. maddesi

## Bağlam
ADR-0067'de her görüşme bilgisayarda kabul ister, istemek için de Yönetici Modu gerekir. Kendi bilgisayarını arayan ya da bilgisayarı kullanmayı bilmeyen birine yardım eden kişi için kabul sorusu engel oluyor. Yalnız sormak için şifre istemek de gereksiz, çünkü karar zaten bilgisayardaki kişinin.

## Karar
1. Görüşme iki koşul birden sağlanınca **sorulmadan** başlar: isteyenin Yönetici Modu açık ve bilgisayarda **Sormadan görüşme** açık.
2. Ayar kapalı gelir ve yalnız o bilgisayardan, Yönetici Modu ile değişir.
3. Koşullara istek geldiği anda bilgisayar bakar. Telefonun söylediğine güvenilmez.
4. **Gizli görüşme yoktur.** Önce şerit ve **Bitir** açılır, 5 saniye geri sayılır, sonra mikrofon ve kamera açılır. Şerit gösterilemezse görüşme başlamaz. Tek kullanımlık bilet geri sayımdan sonra verilir. Şerit, bildirim ve günlük kapatılamaz.
5. Günlüğe görüşmenin sorulmadan başladığı ayrıca yazılır (`support.direct`).
6. Koşullar sağlanmıyorsa istek **şifresiz** gider ve bilgisayarda sorulur. Eşleşmiş olmak yeter. Sıkı modda istek yine Yönetici Modu ister, misafir görüşme isteyemez.
7. Kamera mikrofonla aynı kurala uyar.
8. Bilgisayarda **Bitir**'e basılırsa o cihaz 30 saniye yeniden isteyemez, reddedilmiş gibi.
9. Kilitli ekranda başlamaz, ekran kilitlenirse biter.
10. Yönetici Modu'nun süresi dolunca süren görüşme bitmez. Sıkı modda biter.

## Değerlendirilen Alternatifler
- **Yönetici Modu yetsin, ayar olmasın:** bilgisayarı kullanan kişinin haberi olmadan davranış değişirdi.
- **Şeridi gizleme seçeneği:** reddedildi. Görüşmenin görünür olması bu özelliğin koşuludur.

## Sonuçlar
- Bilgisayardaki kişi 5 saniye içinde durdurabilir ama önceden kabul etmez. Ayarın açıklaması bunu söyler.
- Eski telefon yeni bilgisayarda da çalışır, geri sayımda "Kabul edildi, görüşme açılıyor" yazar. Yeni telefon eski bilgisayarda Yönetici Modu sorar.
- Etkilenen projeler: windows-agent, rc_core, rc_ui, desktop-app, mobile-app.
