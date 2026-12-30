# ADR-0111: Telefonda günlük süre

- **Durum:** Kabul (7.5.0)
- **Tarih:** 2026-12-31
- **Karar veren:** Kullanıcı (süre ve kural uzaktan konsun); yöntem öneri

## Bağlam
Bilgisayardaki süreler uzaktan konuyor, telefonda ise yalnız çocuk modu var. Sayma ve kapatma kararları [digital-balance ADR-0010](https://github.com/ismail-cankaya/digital-balance/blob/feature/1.5.0-phone-limit/docs/adr/0010-phone-limit.md)'dadır. Burada kumandanın telefona nasıl ulaştığı yazar.

## Karar
1. Telefonun ajanı `balance.phone.*` isteklerini telefondaki sayaca geçirir, içeriğini çözmez ([ADR-0099](0099-digital-balance-plugin.md) ile aynı ayrım).
2. **Her eşli cihaz kural koyabilir, ama önce telefonun başında izin verilir.** Misafir giremez.
3. Telefon, Dijital dengenin cihaz listesinde bilgisayarların yanında durur ve kendi kısa sayfasını açar.
4. Telefondan süre dolmadan bildirim ya da ek süre isteği kumandaya gitmez. Ayrı bir iş olarak bırakıldı.

## Değerlendirilen Alternatifler
- **Ayar kilidini şart koşmak:** kilit uzaktan kontrolün ayarlarını korur, süre koymak için gerekmez. Sayacın kendi parolası var.
- **`balance.*`'ın tamamını telefonda vermek:** hesap, kişi ve görev kavramları telefonda karşılıksız kalırdı.

## Sonuçlar
- Olumlu: bilgisayar kapalıyken de süre işler.
- **Sınır:** eski sürümlü telefonda sayfa güncelleme önerir.
- **Sınır:** erişilebilirlik izni kapatılırsa süre işlemez. Sayfa bunu yazar, ayrıca uyarı gelmez.
