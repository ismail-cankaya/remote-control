import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/panel_providers.dart';
import 'format.dart';
import 'now_playing_card.dart';
import 'panel_common.dart';

/// Ses seviyesi, sessiz ve medya tuşları (oturum yardımcısı gerekir).
class AudioSection extends ConsumerWidget {
  const AudioSection({super.key, required this.deviceId, required this.caps});
  final String deviceId;
  final Capabilities? caps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final c = caps;
    if (c == null) return const SizedBox.shrink();
    final volume = c.of(Cap.audioVolume);
    final media = c.of(Cap.audioMedia);
    if (volume != CapabilityState.available &&
        media != CapabilityState.available) {
      return PanelSection(
        title: l10n.audioSection,
        children: [
          ListTile(
            leading: const Icon(Icons.volume_off_outlined),
            title: Text(capabilityReason(l10n, volume)),
            enabled: false,
          ),
        ],
      );
    }
    final session = ref.read(agentSessionProvider(deviceId)).requireValue;
    // Genel bakış aynı değeri gösterir ve bu bölüm yeniden açılınca ondan başlar.
    final container = ProviderScope.containerOf(context, listen: false);
    final playing = media == CapabilityState.available
        ? watchNowPlaying(ref, deviceId, c)
        : null;
    void refresh() => container.invalidate(audioProvider(deviceId));
    return PanelSection(
      title: l10n.audioSection,
      children: [
        if (volume == CapabilityState.available)
          switch (ref.watch(audioProvider(deviceId))) {
            AsyncData(:final value) => _VolumeControl(
              key: ValueKey(deviceId),
              initial: value,
              onVolume: (v) => runAction(context, () async {
                await session.setVolume(v);
                refresh();
              }),
              onMuted: (m) async {
                final s = await session.setMuted(m);
                refresh();
                return s;
              },
            ),
            AsyncError() => ListTile(
              enabled: false,
              title: Text(l10n.errTimeout),
            ),
            _ => const LinearProgressIndicator(),
          },
        if (playing != null)
          NowPlayingCard(
            key: ValueKey('playing-$deviceId'),
            deviceId: deviceId,
            media: playing,
          )
        else if (media == CapabilityState.available)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final (key, icon, tip) in [
                (MediaKey.previous, Icons.skip_previous, l10n.mediaPrevious),
                (MediaKey.playPause, Icons.play_arrow, l10n.mediaPlayPause),
                (MediaKey.next, Icons.skip_next, l10n.mediaNext),
                (MediaKey.stop, Icons.stop, l10n.mediaStop),
              ])
                IconButton(
                  tooltip: tip,
                  icon: Icon(icon),
                  onPressed: () =>
                      runAction(context, () => session.mediaKey(key)),
                ),
            ],
          ),
      ],
    );
  }
}

class _VolumeControl extends StatefulWidget {
  const _VolumeControl({
    super.key,
    required this.initial,
    required this.onVolume,
    required this.onMuted,
  });
  final AudioState initial;
  final Future<void> Function(int) onVolume;
  final Future<AudioState> Function(bool) onMuted;

  @override
  State<_VolumeControl> createState() => _VolumeControlState();
}

class _VolumeControlState extends State<_VolumeControl> {
  late double _volume = widget.initial.volume.toDouble();
  late bool _muted = widget.initial.muted;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return Row(
      children: [
        IconButton(
          tooltip: _muted ? l10n.unmuteAudio : l10n.muteAudio,
          icon: Icon(_muted ? Icons.volume_off : Icons.volume_up),
          onPressed: () => runAction(context, () async {
            final s = await widget.onMuted(!_muted);
            if (mounted) setState(() => _muted = s.muted);
          }),
        ),
        Expanded(
          child: Slider(
            value: _volume,
            max: 100,
            divisions: 100,
            label: '${_volume.round()}',
            onChanged: (v) => setState(() => _volume = v),
            onChangeEnd: (v) => widget.onVolume(v.round()),
          ),
        ),
        SizedBox(width: 40, child: Text('${_volume.round()}')),
      ],
    );
  }
}
