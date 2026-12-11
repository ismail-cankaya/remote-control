import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';

/// Gerçek bağımlılıklar `rc_ui` sağlayıcılarının varsayılanlarıdır:
/// SecurePairedAgentStore, BonsoirAgentDiscovery, RcAgentGateway.
void main() => runApp(const ProviderScope(child: RcMobileApp()));
