# ADR-0062: Elle eklenen adresler sınırsız ve korunur

- **Durum:** Kabul (2.6.0)
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı (sınırın kalkması, ayrı sayfa); ayrıntılar öneridir

## Bağlam
Cihaz başına en çok 5 adres tutuluyordu ve yeni öğrenilen adres, elle eklenmiş birini listeden düşürebiliyordu. IP'ler cihaz ayarlarında doğrudan görünüyordu.

## Karar
1. **Elle eklenen ya da adlandırılan adres korunur** (`PairedAgent.keptAddresses`): sınıra girmez, yalnız kullanıcı siler.
2. **Kendiliğinden öğrenilenlerin son 5'i** tutulur (birincil dahil).
3. **Eski kayıtta** hangi adresin elle eklendiği bilinmez; kayıtlı adreslerin hepsi korunur.
4. **Adresler birlikte denenir.** Telefonun yedek ve uyarı servisi de (`AddressPicker`) ilk yanıt vereni kullanır. Dinleyen ama kimliği tutmayan adres, ancak başka adres yanıt vermezse yeniden denenir.
5. **Arayüz:** cihaz listesinde durum, cihaz sayfasında tek **Adresler** satırı; ayrı sayfada tür (yerel ağ, VPN, diğer) ya da kullanıcının verdiği ad, altında adres.

## Değerlendirilen Alternatifler
- **Öğrenilenlerde de sınır koymamak:** ağ adresi sık değişen bilgisayarda liste ölü adreslerle dolar.
- **Adresleri sırayla denemek:** her kapalı adres 3 saniye bekletir.

## Sonuçlar
- Olumlu: eklenen adres kaybolmaz; kapalı adresler bağlanmayı geciktirmez.
- Olumsuz: 2.6 öncesinden gelen, artık kullanılmayan adresler kendiliğinden silinmez.
- Etkilenen projeler: `rc_core`, `rc_ui`, `agent-core`.
