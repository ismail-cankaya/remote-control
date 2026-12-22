import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:rc_core/rc_core.dart';

import 'panel_providers.dart';

/// Dosyalar sekmesinin cihaz başına tercihleri.
abstract class FilePrefsStore {
  Future<bool> showHidden(String deviceId);
  Future<void> setShowHidden(String deviceId, bool value);
}

/// Tercihler eşleşme kayıtlarıyla aynı güvenli depoda.
class SecureFilePrefsStore implements FilePrefsStore {
  SecureFilePrefsStore([FlutterSecureStorage? storage])
    : _s = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _s;

  static String _key(String deviceId) => 'rc.files.showHidden.v1.$deviceId';

  @override
  Future<bool> showHidden(String deviceId) async =>
      await _s.read(key: _key(deviceId)) == '1';

  @override
  Future<void> setShowHidden(String deviceId, bool value) =>
      _s.write(key: _key(deviceId), value: value ? '1' : '0');
}

final filePrefsStoreProvider = Provider<FilePrefsStore>(
  (ref) => SecureFilePrefsStore(),
);

/// "Gizli dosyaları göster" (varsayılan kapalı, cihaz başına hatırlanır).
class ShowHiddenNotifier extends AsyncNotifier<bool> {
  ShowHiddenNotifier(this.deviceId);
  final String deviceId;

  @override
  Future<bool> build() => ref.read(filePrefsStoreProvider).showHidden(deviceId);

  Future<void> set(bool value) async {
    final old = state;
    state = AsyncData(value);
    try {
      await ref.read(filePrefsStoreProvider).setShowHidden(deviceId, value);
    } catch (_) {
      if (ref.mounted) state = old;
      rethrow;
    }
  }
}

final showHiddenProvider =
    AsyncNotifierProvider.family<ShowHiddenNotifier, bool, String>(
      ShowHiddenNotifier.new,
    );

/// Sürücüler ve kısayollar.
final fsRootsProvider = FutureProvider.autoDispose.family<FsRoots, String>((
  ref,
  deviceId,
) async {
  final s = await ref.watch(agentSessionProvider(deviceId).future);
  return s.fsRoots();
}, retry: (_, _) => null);

typedef FsListingKey = ({String deviceId, String path, bool showHidden});

/// Klasör içeriği; işlemlerden sonra `ref.invalidate` ile yenilenir.
final fsListingProvider = FutureProvider.autoDispose
    .family<FsListing, FsListingKey>((ref, k) async {
      final s = await ref.watch(agentSessionProvider(k.deviceId).future);
      return s.fsList(k.path, showHidden: k.showHidden);
    }, retry: (_, _) => null);

/// Dosyalar bölümünün bir sonraki açılışta başlayacağı klasör (Genel bakış'taki kısayol).
class FilesOpenAt {
  (String, String)? _at;
  void set(String deviceId, String path) => _at = (deviceId, path);

  /// Klasörü bir kez verir; başka cihaz içinse yok sayar.
  String? take(String deviceId) {
    final at = _at;
    _at = null;
    return at?.$1 == deviceId ? at!.$2 : null;
  }
}

final filesOpenAtProvider = Provider<FilesOpenAt>((ref) => FilesOpenAt());
