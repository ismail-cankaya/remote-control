import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

final _last = Provider<Map<Object, Object?>>((_) => {});

/// Sağlayıcının değeri; yeniden okunurken bir önceki. Sayfaya dönünce kutular boş çizilip sonra
/// kaymaz. Hata olunca önceki değer de bırakılır.
T? watchLast<T>(WidgetRef ref, ProviderListenable<AsyncValue<T>> provider) {
  final now = ref.watch(provider);
  final last = ref.read(_last);
  if (now.hasError) {
    last.remove(provider);
    return null;
  }
  if (!now.hasValue) return last[provider] as T?;
  last[provider] = now.value;
  return now.value;
}
