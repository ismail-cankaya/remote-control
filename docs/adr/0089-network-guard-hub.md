# ADR-0089: Güvenlik ağı uygulamanın parçası gibi kullanılır

- **Durum:** Kabul
- **Tarih:** 2026-12-24
- **Karar veren:** Kullanıcı ("eklenti olarak ayrı uygulama ama aynı uygulama olarak kullanılabilsin"); ayrıntılar öneri

## Bağlam
Motor ayrı kurulan bir eklentidir (ADR-0085, 0088). Uygulamada tek bir girişi yoktu: kurma satırı erişim ayarlarının içindeydi, eşli cihazın bölümü ancak motor kurulunca görünüyordu, kaldırmak için Windows ya da Android ayarlarına gitmek gerekiyordu. "Durdu" bildirimi de yalnız uygulamayı açıyordu.

## Karar
1. **Tek giriş:** Cihazlar sayfasında **Güvenlik ağı**. Eşli her cihazın kısa durumunu ve bu cihazın kurulumunu gösterir; dokununca o cihazın sayfası açılır. Durum, sayfa açıkken cihaza bağlanıp `netguard.status` ile sorulur; saklanmaz.
2. **Kurulu olmayan cihaz** da listede durur ve nasıl kurulacağını söyler. Uzaktan kurma yine yoktur (ADR-0088).
3. **Kaldırma uygulamadan:** cihazın kendi Güvenlik ağı sayfasında. Windows'ta `rc-service uninstall-network-guard` yönetici onayıyla motorun kendi kaldırma komutunu çalıştırır; Android'de sistemin onayı açılır. Yöneticiye "kaldırıldı" bildirimi gider.
4. **Bildirime dokununca** o cihazın Güvenlik ağı bölümü açılır.
5. Motor kendi hizmeti, klasörü ve sürümüyle ayrı kalır.

## Değerlendirilen Alternatifler
- **Motoru Uzaktan Kontrol'ün içine almak:** denetlenmeyen cihazlara da kurulur, Uzaktan Kontrol kapanınca kurallar dururdu.
- **Durumu saklayıp bağlanmadan göstermek:** eski durum "korunuyor" sanılabilir.

## Sonuçlar
- Cihazlar sayfasındaki satır, motor hiçbir yerde kurulu olmasa da görünür; böylece eklenti bulunabilir.
- Android uygulaması yeni bir izin bildirir (`REQUEST_DELETE_PACKAGES`); yalnız kaldırma onayını açmaya yarar.
- Etkilenen projeler: `rc_ui`, `mobile-app`, `desktop-app`, `windows-agent`.
