import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/app_prefs.dart';
import '../../state/pc_audio.dart';
import '../../widgets/rc_box.dart';
import '../../widgets/settings_group.dart';
import '../panel/format.dart';
import '../settings/look_settings.dart' show savePref;

/// Bu cihaz bilgisayarın sesini çalabiliyor ve ajan akışı tanıyor mu.
bool hasPcAudio(WidgetRef ref, Capabilities? caps) =>
    ref.watch(pcAudioPlayerProvider) != null &&
    caps != null &&
    caps.of(Cap.audioStream) != CapabilityState.unsupported;

/// **Bilgisayarın sesi** kutusu: dinlemeyi açıp kapatır ve durumunu yazar (ADR-0047).
class PcAudioBox extends ConsumerWidget {
  const PcAudioBox({
    super.key,
    required this.deviceId,
    required this.caps,
    this.options = false,
  });

  /// Gecikme ve kalite seçimleri (Ses bölümünde).
  final bool options;
  final String deviceId;
  final Capabilities caps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final now = ref.watch(pcAudioProvider);
    final mine = now.deviceId == deviceId;
    final active = mine && now.active;
    final cap = caps.of(Cap.audioStream);
    if (cap != CapabilityState.available && !active) {
      return RcBox(
        icon: Icons.headphones_outlined,
        title: l10n.pcAudioTitle,
        disabledReason: capabilityReason(l10n, cap),
      );
    }
    return RcBox(
      icon: Icons.headphones_outlined,
      title: l10n.pcAudioTitle,
      subtitle: !mine
          ? l10n.pcAudioHint
          : switch (now.status) {
              PcAudioStatus.stopped => l10n.pcAudioHint,
              PcAudioStatus.connecting => l10n.pcAudioConnecting,
              PcAudioStatus.playing => l10n.pcAudioPlaying,
              PcAudioStatus.reconnecting => l10n.pcAudioReconnecting,
              PcAudioStatus.failed => switch (now.error) {
                'denied' => l10n.pcAudioDenied,
                'busy' => l10n.pcAudioBusy,
                'no_session' => l10n.pcAudioNoSession,
                _ => l10n.pcAudioFailed,
              },
            },
      trailing: Semantics(
        label: l10n.pcAudioTitle,
        child: Switch(
          value: active,
          onChanged: (v) {
            final n = ref.read(pcAudioProvider.notifier);
            unawaited(v ? n.start(deviceId) : n.stop());
          },
        ),
      ),
      child: options ? const _Options() : null,
    );
  }
}

class _Options extends ConsumerWidget {
  const _Options();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final prefs = ref.watch(appPrefsProvider);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        children: [
          ChoiceRow<PcAudioDelay>(
            title: l10n.pcAudioDelay,
            subtitle: l10n.pcAudioDelayHint,
            value: prefs.pcAudioDelay,
            options: {
              PcAudioDelay.low: l10n.pcAudioDelayLow,
              PcAudioDelay.balanced: l10n.pcAudioDelayBalanced,
              PcAudioDelay.smooth: l10n.pcAudioDelaySmooth,
            },
            onChanged: (v) =>
                savePref(context, ref, (p) => p.copyWith(pcAudioDelay: v)),
          ),
          SwitchRow(
            title: l10n.pcAudioLow,
            subtitle: l10n.pcAudioLowHint,
            value: prefs.pcAudioLow,
            onChanged: (v) =>
                savePref(context, ref, (p) => p.copyWith(pcAudioLow: v)),
          ),
        ],
      ),
    );
  }
}
