# ADR-0080: Ödev saati

- **Durum:** Kabul (5.6.11)
- **Tarih:** 2026-12-24
- **Karar veren:** Öneri (plan onaylı)

## Bağlam
Ödev sırasında bilgisayar açık kalmalı ama oyun ve sohbet açılmamalı. Süre sınırı bunu ayırt etmiyordu.

## Karar
1. Hesaba haftanın günlerine göre **ödev saatleri** konur. O saatlerde yalnız `ders` kategorisindeki (ADR-0079) uygulamalar açılır; kalanı kapalı uygulama gibi karartılır (ADR-0077).
2. **İzinli listesi ödev saatinde yetmez:** orada oyun da olabilir. Windows'un kendi programları ve sınıra sayılmayan uygulamalar açık kalır. Engelli uygulama ders olsa da kapalıdır.
3. Tarayıcı kendiliğinden ders sayılmaz. Gerekiyorsa ebeveyn onu Ders kategorisine alır; hangi sitelere girildiği denetlenmez. Site denetimi ayrı "Güvenlik ağı" projesinin işidir.
4. Kararan ekranda izin istenmez, bitiş saati yazar. Ebeveyn şifresi o uygulamayı geçici olarak açar.
5. Ödev saati "bugün uygulama" ile atlanabilir. Tatillerde kullanım saatlerindeki gibi hafta sonunun saatleri geçer (ADR-0072). Saat dilimi konurken saklanır; bilgisayarın dilimini değiştirmek saatleri kaydırmaz.
6. Süre ödev saatinde de işler. Ders uygulamaları süreden düşmesin istenirse sınıra sayılmayanlara eklenir.
7. Uygulama kapatmak ve ödev saati koymak, süre sınırı koymak gibi, yönetici olduğu gösterilmeden açılmış öteki Yönetici Modu oturumlarını kapatır. 5.6.8 ve 5.6.9'da bu eksikti.

## Değerlendirilen Alternatifler
- **Ayrı bir ödev uygulamaları listesi:** kategoriyle aynı işi ikinci kez yaptırırdı.
- **Tarayıcıyı hep açık bırakmak:** oyun ve videoların çoğu tarayıcıda açılır.

## Sonuçlar
- Olumlu: tek ayarla her akşam aynı saatte dikkat dağıtan uygulamalar kapanır.
- **Sınır:** tarayıcı Ders yapılırsa bütün siteler açılır.
- Etkilenen projeler: `windows-agent`, `rc_core`, `rc_ui`, `protocol`.
