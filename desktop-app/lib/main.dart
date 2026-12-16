import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';

/// Gerçek bağımlılıklar sağlayıcıların varsayılanlarıdır (rc_ui: güvenli depo, mDNS, ajan kapısı;
/// indirme hedefi ve "Bu cihaz" yönetim kanalı (yerel servis) `desktopOverrides`.
void main() => runApp(
  ProviderScope(overrides: desktopOverrides, child: const RcDesktopApp()),
);
