import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../help/help_here.dart';
import '../../l10n/rc_localizations.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/rc_box.dart';
import 'admin_gateway.dart';

/// Arka plan hizmetine ulaşılamadı: neden ve "Yeniden dene".
class ServiceError extends ConsumerWidget {
  const ServiceError({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    return RcBox(
      child: Column(
        children: [
          Icon(Icons.cloud_off, size: 40, color: RcColors.of(context).danger),
          const SizedBox(height: 12),
          Text(l10n.serviceUnavailable, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => ref.invalidate(adminGatewayProvider),
            child: Text(l10n.serviceRetry),
          ),
          const HelpLinkButton('service-down'),
        ],
      ),
    );
  }
}
