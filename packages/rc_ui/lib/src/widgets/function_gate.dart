import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../help/help_here.dart';
import '../screens/this_device/admin_gateway.dart';
import '../state/device_lock.dart';
import 'admin_mode.dart';
import 'locked_dialog.dart';

/// [function] bu cihazda kilitliyken [child] yerine kilidi gösterir (ADR-0109). [title] verilirse
/// [child] bütün sayfadır.
class FunctionGate extends ConsumerWidget {
  const FunctionGate(
    this.function, {
    super.key,
    this.title,
    required this.child,
  });
  final LockFunction function;
  final String? title;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(lockedFunctionsProvider).contains(function)) return child;
    return switch (title) {
      null => const LockedNotice(),
      final t => Scaffold(
        appBar: AppBar(title: HelpTitle(t, topic: 'ask-permission')),
        body: const LockedNotice(),
      ),
    };
  }
}

/// Kilitli işlevin yerinde duran not; düğmesi izin ister ya da kilidi açar.
class LockedNotice extends ConsumerWidget {
  const LockedNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final manager = ref.watch(
      deviceLockProvider(null).select((l) => l.value?.manager ?? ''),
    );
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline, size: 40),
            const SizedBox(height: 12),
            Text(l10n.lockLockedTitle(manager), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => unawaited(openLocalLock(context, manager)),
              child: Text(l10n.lockOpen),
            ),
            const HelpLinkButton('ask-permission'),
          ],
        ),
      ),
    );
  }
}

/// Bu cihazın kilidini açma penceresi: izin, ebeveyn parolası ya da kurtarma kodu.
Future<void> openLocalLock(
  BuildContext context,
  String manager, {
  bool byCode = false,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final elevation = elevationApiOf(context, null);
  if (elevation != null) {
    await openElevation(context, elevation);
    container.invalidate(deviceLockProvider(null)); // kodla kalkmış olabilir
    return;
  }
  final gw = container.read(adminGatewayProvider).value;
  if (gw is LockGateway) {
    await showLockedDialog(
      context,
      manager,
      null,
      (gw as LockGateway).lock,
      byCode: byCode,
    );
    container.invalidate(deviceLockProvider(null));
  }
}
