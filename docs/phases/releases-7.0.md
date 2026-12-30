# 7.x sürümleri

Her sürüm bir öncekinin üstünde, kendi dalında yapılır. Hiçbiri yayımlanmadı.

| Sürüm | Ne getirir | Dal | Derleme | ADR | Durum |
|---|---|---|---|---|---|
| 7.0.0 | Denetlediklerim | `feature/7.0.0-supervised-people` | 136 | 0101 | 👀 |
| 7.1.0 | Bu bilgisayarı kime veriyorsunuz? | `feature/7.1.0-give-to-person` | 137 | 0102 | 👀 |

## 7.0.0 — Denetlediklerim

- [x] **1.** Kişi listesi: ekleme, düzenleme, silme. Ad zorunlu, yaş aralığı isteğe bağlı. Sınırı olan Windows hesapları da listede, ötekiler ayrı başlıkta
- [x] **2.** Yaşa göre okul günü ve hafta sonu süresi dolu gelir, kaydetmeden değiştirilir. Yaş yoksa sınır konmaz
- [x] **3.** Windows hesabı kişiye bağlanır. Sınırları, görevleri, bugünkü ve ek süresi, kaydı tek işlemde geçer (Dijital denge 1.3.0, `balance.adopt`)
- [x] **4.** Kişi silinince ne kaybolacağı yazar: sınırlar, kayıt, kendi hesabındaki sınır
- [x] **5.** Kişiye özel sözler kalktı: **Birine ver**, **Geri al**, **Bu hesabı başkası da kullanıyor**. Telefonun hızlı ayar düğmesi **Bilgisayarı ver**
- [ ] Dijital denge v1.3.0'ı yayımlama ([adımlar](https://github.com/ismail-cankaya/digital-balance/blob/feature/1.3.0-supervised-people/docs/release.md)). Yayımlanana kadar **Kur** ve **Güncelle** çalışmaz, kurulu motor çalışmayı sürdürür
- [ ] Gerçek bilgisayarda: 1.1.0'dan 1.3.0'a **Güncelle**, sınırlar ve profiller kalmalı
- [ ] Gerçek bilgisayarda: sınırı olan hesabı kişiye çevirme, kalan süre aynı kalmalı
- [ ] Gerçek bilgisayarda: iki hesapta tek toplam süre, süre dolunca kararma, kişiyi silme

Kişiyi seçerek bilgisayarı verme 7.1.0'dadır.

## 7.1.0 — Bu bilgisayarı kime veriyorsunuz?

- [x] **1.** Dijital dengenin en üstünde bilgisayarı kimin kullandığı yazar. **Birine ver** kişileri listeler, seçilenin süresi hemen başlar. Yeni kişi oradan da eklenir
- [x] **2.** İlk verişte ebeveyn parolası konur, ayrı bir ayar gerekmez. Verilmişken **Başkasına ver** ve **Geri al** görünür
- [x] **3.** Saatin yanındaki menüde **Birine ver** altında kişiler adıyla durur, başkasındayken **Geri al** görünür. 7.0.0'da orada kalmış olan "Kardeşime verdim" yazısı kalktı
- [x] **4.** Telefonun **Bilgisayarı ver** düğmesi birden çok kişi varsa kime verildiğini sorar
- [ ] Gerçek cihazda: telefondan, bilgisayardan, düğmeden ve tepsiden birer kez verme ve geri alma

Dijital denge motoru değişmedi (1.3.0).
