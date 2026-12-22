import 'package:rc_ui/rc_ui.dart';

import 'app.dart';

/// Gerçek bağımlılıklar sağlayıcıların varsayılanlarıdır (rc_ui: güvenli depo, mDNS, ajan kapısı;
/// indirme hedefi ve "Bu cihaz" yönetim kanalı (yerel servis) `desktopOverrides`.
Future<void> main() => runRcApp(
  const RcDesktopApp(),
  overrides: desktopOverrides,
  viewCache: desktopFileOpener.cache,
);
