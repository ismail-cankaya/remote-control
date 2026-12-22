import 'package:rc_ui/rc_ui.dart';

import 'app.dart';

/// Gerçek bağımlılıklar `rc_ui` sağlayıcılarının varsayılanlarıdır:
/// SecurePairedAgentStore, BonsoirAgentDiscovery, RcAgentGateway; indirme
/// hedefi `mobileOverrides` (MediaStore).
Future<void> main() =>
    runRcApp(const RcMobileApp(), overrides: mobileOverrides);
