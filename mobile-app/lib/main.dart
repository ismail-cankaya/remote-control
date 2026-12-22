import 'package:rc_ui/rc_ui.dart';

import 'app.dart';
import 'send_text.dart';

/// Gerçek bağımlılıklar `rc_ui` sağlayıcılarının varsayılanlarıdır:
/// SecurePairedAgentStore, BonsoirAgentDiscovery, RcAgentGateway; indirme
/// hedefi `mobileOverrides` (MediaStore).
Future<void> main() => runRcApp(
  const RcMobileApp(),
  overrides: mobileOverrides,
  viewCache: mobileFileOpener.cache,
);

/// Metin seçme ve paylaşma menüsündeki "Bilgisayara gönder" (Android `SendTextActivity`).
@pragma('vm:entry-point')
Future<void> sendTextMain() => runSendText();
