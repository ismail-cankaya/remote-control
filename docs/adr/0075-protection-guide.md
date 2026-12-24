# ADR-0075: Koruma rehberi, kapalı kalma ve açık kapılar

- **Durum:** Kabul (5.6.6)
- **Tarih:** 2026-12-24
- **Karar veren:** Öneri (plan onaylı)

## Bağlam
Sınır bir Windows hizmetidir. Yönetici olan biri hizmeti durdurabilir, sınırsız yeni bir hesap açabilir ya da bilgisayarı başka bir sistemle açabilir. Bunların hiçbiri ebeveyne söylenmiyordu.

## Karar
1. **Kapalı kalma:** hizmet dakikada bir çalıştığını yazar. Yeniden başlayınca bilgisayarın açık ve uyanık olduğu ama hizmetin çalışmadığı süre bulunur; 3 dakikayı geçerse günlüğe yazılır, telefona "Süre sınırı 12 dakika çalışmadı" gider. Uyku ve kapalı bilgisayar sayılmaz (Windows'un uyanık kalma sayacı kullanılır). Süreler 90 gün tutulur; haftalık özet bunları kullanacak.
2. **Yeni hesap:** bir hesapta sınır varken sınırı olmayan yeni bir Windows hesabı görülürse günlük ve telefon bildirimi.
3. **Açık kapılar:** sınırlı hesabın (ortak değilken) yönetici olması, Windows izninin şifre sormaması ve sınırı olmayan standart hesaplar listelenir. Liste telefona ve Yönetici Modu açık bilgisayara gelir; çocuğa aşma yollarını göstermemek için Yönetici Modu kapalıyken gönderilmez.
4. **Rehber** adımları yazar, **uygulama Windows ayarını değiştirmez**. Yönetici iznini yanlış ayarlamak ebeveyni zorda bırakabilir; bu karar ve adım kullanıcınındır.
5. Hizmet Güvenli Mod'a eklenmez: Güvenli Mod bilgisayar bozulunca kurtarma yoludur, orada kararan bir ekran ebeveyni dışarıda bırakabilir.

## Değerlendirilen Alternatifler
- **Hizmetin durdurulmasını engellemek:** yöneticiye karşı kesin değildir ve kötü yazılım davranışına benzer.
- **Şifre soran izni tek düğmeyle açmak:** parolasız yönetici hesabında yanlış güven verir. Şimdilik elle.

## Sonuçlar
- Olumlu: sınır kalktığında ebeveyn öğrenir.
- **Sınır:** Güvenli Mod'da ya da başka sistemle geçen süre anlaşılamaz; bilgisayar kapalıymış gibi görünür. Güvenli Mod gerçek bilgisayarda denenmedi.
- **Sınır:** hizmet hiç yeniden başlamazsa bildirim gelmez; telefonda bilgisayar çevrimdışı görünür.
- Etkilenen projeler: `windows-agent`, `mobile-app`, `rc_core`, `rc_ui`, `protocol`.
