import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/app_prefs.dart';
import '../../state/clipboard_sync.dart';
import '../../state/panel_providers.dart';
import '../../state/providers.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/rc_box.dart';
import '../panel/format.dart';
import '../settings/look_settings.dart' show savePref;

/// Ajan pano metotlarını tanıyor mu (Faz 11 öncesi ajanda kutu görünmez).
bool hasClipboard(Capabilities? caps) =>
    caps != null &&
    (caps.of(Cap.clipboardRead) != CapabilityState.unsupported ||
        caps.of(Cap.clipboardWrite) != CapabilityState.unsupported);

/// Genel bakıştaki **Pano** kutusu: bu cihazla kendiliğinden eşitlemenin anahtarı ve son aktarım
/// (ADR-0043). Metni göstermez.
class ClipboardBox extends ConsumerWidget {
  const ClipboardBox({
    super.key,
    required this.deviceId,
    required this.caps,
    this.showIcon = true,
  });

  /// PC'deki canlı kutularda simge yoktur.
  final bool showIcon;
  final String deviceId;
  final Capabilities caps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final read = caps.of(Cap.clipboardRead);
    final write = caps.of(Cap.clipboardWrite);
    const available = CapabilityState.available;
    if (read != available && write != available) {
      final state = write == CapabilityState.unsupported ? read : write;
      return RcBox(
        icon: Icons.content_paste,
        title: l10n.clipboardTitle,
        disabledReason: state == CapabilityState.noPermission
            ? l10n.clipboardRemoteOff
            : capabilityReason(l10n, state),
      );
    }
    final name =
        ref.watch(agentSessionProvider(deviceId)).value?.info.deviceName ?? '';
    final on = ref.watch(
      appPrefsProvider.select((p) => !p.clipboardOff.contains(deviceId)),
    );
    final phone = ref.watch(clientDescriptionProvider).platform == 'android';
    final canSend = caps.of(Cap.clipboardImageWrite) == available;
    // Masaüstü başka cihazdan görsel almaz (ADR-0053).
    final images =
        canSend || (phone && caps.of(Cap.clipboardImageRead) == available);
    final imagesOn = ref.watch(
      appPrefsProvider.select((p) => p.clipboardImages.contains(deviceId)),
    );
    final last = ref.watch(
      clipboardSyncStatusProvider.select((m) => m[deviceId]),
    );
    return RcBox(
      icon: showIcon ? Icons.content_paste : null,
      title: l10n.clipboardTitle,
      subtitle: !on
          ? l10n.clipboardAutoOff
          : phone
          ? l10n.clipboardHintPhone
          : read == CapabilityState.unsupported
          ? l10n.clipboardHintToPhone
          : l10n.clipboardHintPc,
      trailing: Semantics(
        label: l10n.clipboardAuto(name),
        child: Switch(
          value: on,
          onChanged: (v) => savePref(
            context,
            ref,
            (p) => p.copyWith(
              clipboardOff: v
                  ? ({...p.clipboardOff}..remove(deviceId))
                  : {...p.clipboardOff, deviceId},
            ),
          ),
        ),
      ),
      child: !on || (last == null && !images)
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (images)
                  MergeSemantics(
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            !phone
                                ? l10n.clipboardImagesFromPc
                                : canSend
                                ? l10n.clipboardImagesBoth
                                : l10n.clipboardImagesToPhone,
                          ),
                        ),
                        Switch(
                          value: imagesOn,
                          onChanged: (v) => savePref(
                            context,
                            ref,
                            (p) => p.copyWith(
                              clipboardImages: v
                                  ? {...p.clipboardImages, deviceId}
                                  : ({...p.clipboardImages}..remove(deviceId)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (last != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _last(l10n, last, name),
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: RcColors.of(context).muted),
                    ),
                  ),
              ],
            ),
    );
  }

  static String _last(
    RcLocalizations l10n,
    ClipboardSyncStatus s,
    String name,
  ) {
    String two(int n) => n.toString().padLeft(2, '0');
    final time = '${two(s.at.hour)}:${two(s.at.minute)}';
    return switch (s.outcome) {
      ClipboardOutcome.sent => l10n.clipboardLastSent(time, name),
      ClipboardOutcome.received => l10n.clipboardLastReceived(time, name),
      ClipboardOutcome.sensitive => l10n.clipboardLastSensitive(time),
      ClipboardOutcome.tooLarge => l10n.clipboardLastTooLarge(time),
      ClipboardOutcome.imageTooLarge => l10n.clipboardLastImageTooLarge(time),
      ClipboardOutcome.failed => l10n.clipboardLastFailed(time),
    };
  }
}
