# Faz 8 — PC ↔ PC Kontrol

| | |
|---|---|
| **Branch** | `phase-8-pc-to-pc` |
| **Durum** | 🚧 Devam ediyor — ADR-0035 kullanıcı onayını bekliyor |
| **Projeler** | `desktop-app`, `packages/rc_ui`, `packages/rc_core`, `windows-agent`, `protocol` |

## Amaç
Masaüstü uygulamasından başka bir Windows PC'yi görmek ve kontrol etmek.

## Kabul Ölçütleri (faz sonu demo)
- [ ] Masaüstü kumandası başka bir PC'yi keşfedip eşleşiyor; panel ve dosyalar çalışıyor.
- [ ] Ekran izleyicide fare birebir aktarılıyor.
- [ ] İzleyici odaktayken tam klavye yakalama (Win, Alt+Tab, Alt+F4 vb.); "klavye yakalamayı bırak" kısayolu.

## Faz Başında Karara Bağlanacaklar
| Konu | Öneri | Durum |
|---|---|---|
| Klavye yakalama, bırakma kısayolu, imleç, yan düğmeler, tam ekran, kendine bağlanma | [ADR-0035](../adr/0035-pc-to-pc-keyboard-capture-and-pointer.md) | ⏳ Kullanıcı onayı |

## Faz 7'den devralınanlar
- **Ölçüm:** fps, gecikme ve CPU kaydedilmedi; PC → PC demosunda ölçülür.
- **Fare kayması:** kök neden bulunmadı, yeniden görülmedi; teşhis loglaması yerinde. Tekrar ederse yeniden başlatmadan `screen.log` alınır.

## Adımlar
> Ayrıntılı uygulama planı bu faz başlarken buraya yazılır (çevik: önceki fazın gözden geçirmesinden çıkanlara göre). Örnek biçim: [Faz 0](phase-0-skeleton.md).

## İlerleme Notları

- **2026-12-22 — Faz başladı.** Faz 7 yerelde `test` ve `main`'e birleştirildi (push bekliyor); `phase-8-pc-to-pc` `main`'den açıldı. ADR-0035 önerildi; ayrıntılı plan onaydan sonra yazılacak.

## Gözden Geçirme
