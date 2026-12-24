import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:netguard_ui/netguard_ui.dart';

/// Güvenlik ağının gönderilmeyi bekleyen değişiklikleri; site adı içerir, şifreli durur.
/// Depo açılamazsa değişiklikler yalnız sayfa açıkken bekler.
class SecureGuardStore implements GuardStore {
  const SecureGuardStore();
  static const _s = FlutterSecureStorage();
  static String _key(String key) => 'netguard.$key';

  static Future<String?> _try(Future<String?> Function() f) async {
    try {
      return await f();
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<String?> read(String key) => _try(() => _s.read(key: _key(key)));

  @override
  Future<void> write(String key, String? value) => _try(() async {
    await (value == null
        ? _s.delete(key: _key(key))
        : _s.write(key: _key(key), value: value));
    return null;
  });
}

final guardStoreProvider = Provider<GuardStore>(
  (_) => const SecureGuardStore(),
);
