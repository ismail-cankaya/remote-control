# ADR-0018: Flutter durum yönetimi — Riverpod

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-11
- **Karar veren:** Öneri (kullanıcı itiraz etmedi)

## Bağlam
Kumanda uygulamaları bağlantı, eşleştirme, keşif gibi uzun ömürlü durumları ekranlar arasında paylaşacak; `rc_core` servisleri test edilebilir şekilde enjekte edilmeli.

## Karar
`flutter_riverpod` kullanılır. Sağlayıcılar `rc_ui` içinde tanımlanır; `rc_core` saf Dart kalır (Riverpod'a bağımlı değil). Kod üretimi (`riverpod_generator`) kullanılmaz.

## Değerlendirilen Alternatifler
- **Bloc:** Güçlü ama daha fazla kalıp kod. **Provider:** Riverpod'un öncülü, bağlamdan bağımsız test zor.

## Sonuçlar
- Olumlu: Testte sağlayıcılar `overrides` ile sahte servislerle değiştirilebilir.
- Etkilenen: `packages/rc_ui`, `desktop-app`, `mobile-app`.
