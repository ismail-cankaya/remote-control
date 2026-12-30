import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../screen/screen_session.dart';
import '../screens/error_text.dart';
import '../state/bluetooth_link.dart';
import '../state/panel_providers.dart';
import '../state/providers.dart';
import 'motion.dart';

/// Cihaza hangi yoldan bağlanıldığını gösteren ve değiştiren düğme (ADR-0042 §8). Bu cihazda
/// Bluetooth yolu yoksa hiç çizilmez.
class LinkPickerButton extends ConsumerWidget {
  const LinkPickerButton({super.key, required this.deviceId});
  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final platform = ref.watch(pairedAgentProvider(deviceId))?.platform;
    if (ref.watch(bluetoothTunnelProvider)?.reaches(platform) != true) {
      return const SizedBox.shrink();
    }
    final l = RcLocalizations.of(context);
    ref.listen(linkChoiceProvider(deviceId), (_, next) {
      if (next.fellBack) _say(context, l.linkFellBack);
    });
    final path = ref.watch(linkPathProvider(deviceId));
    return IconButton(
      tooltip: l.linkTitle,
      icon: Icon(path == LinkPath.bluetooth ? Icons.bluetooth : Icons.wifi),
      onPressed: () => _pick(context, ref),
    );
  }

  Future<void> _pick(BuildContext context, WidgetRef ref) async {
    final l = RcLocalizations.of(context);
    final now = ref.read(linkChoiceProvider(deviceId)).choice;
    final path = ref.read(linkPathProvider(deviceId));
    final choice = await showRcDialog<LinkChoice>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(l.linkTitle),
        children: [
          for (final (v, name, hint, used) in [
            (LinkChoice.auto, l.linkAuto, l.linkAutoHint, false),
            (
              LinkChoice.network,
              l.linkNetwork,
              l.linkNetworkHint,
              path == LinkPath.network,
            ),
            (
              LinkChoice.bluetooth,
              l.linkBluetooth,
              l.linkBluetoothHint,
              path == LinkPath.bluetooth,
            ),
          ])
            ListTile(
              selected: v == now,
              leading: Icon(
                v == now
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
              ),
              title: Text(name),
              subtitle: Text(used ? '${l.linkInUse} · $hint' : hint),
              onTap: () => Navigator.pop(c, v),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
            child: Text(
              l.linkSessionOnly,
              style: Theme.of(c).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
    if (choice == null || choice == now || !context.mounted) return;
    if (choice == LinkChoice.bluetooth && _streaming(ref)) {
      final ok = await showRcDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          content: Text(l.linkStopsStream),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(MaterialLocalizations.of(c).cancelButtonLabel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(l.linkSwitch),
            ),
          ],
        ),
      );
      if (ok != true || !context.mounted) return;
      unawaited(ref.read(screenSessionProvider(deviceId).notifier).stop());
    }
    try {
      await ref.read(agentSessionProvider(deviceId).notifier).choose(choice);
    } catch (e) {
      if (!context.mounted) return;
      _say(
        context,
        e is RcPinMismatchException ? describeError(l, e) : l.linkChooseFailed,
      );
    }
  }

  bool _streaming(WidgetRef ref) {
    // Yayın yoksa sağlayıcı boşta (idle) açılıp hemen bırakılır.
    final phase = ref.read(screenSessionProvider(deviceId)).phase;
    return phase == ScreenPhase.live || phase == ScreenPhase.connecting;
  }

  void _say(BuildContext context, String text) =>
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(text)));
}
