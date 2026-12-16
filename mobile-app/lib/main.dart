import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';

/// Gerçek bağımlılıklar `rc_ui` sağlayıcılarının varsayılanlarıdır:
/// SecurePairedAgentStore, BonsoirAgentDiscovery, RcAgentGateway; indirme
/// hedefi `mobileOverrides` (MediaStore).
void main() => runApp(
  ProviderScope(overrides: mobileOverrides, child: const RcMobileApp()),
);
