import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';

/// Gerçek bağımlılıklar sağlayıcıların varsayılanlarıdır (rc_ui: güvenli depo, mDNS, ajan kapısı;
/// this_device: yerel yönetim kanalı).
void main() => runApp(const ProviderScope(child: RcDesktopApp()));
