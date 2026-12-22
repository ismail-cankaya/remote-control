import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/panel_providers.dart';
import '../error_text.dart';
import 'panel_common.dart';

/// Android ajanı (ADR-0025): sistem eylemleri. Erişilebilirlik izni yoksa düğmeler kapalı ve
/// gerekçe gösterilir.
class AndroidKeysSection extends ConsumerWidget {
  const AndroidKeysSection({
    super.key,
    required this.deviceId,
    required this.caps,
  });
  final String deviceId;
  final Capabilities? caps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final c = caps;
    if (c == null) return const SizedBox.shrink();
    final session = ref.read(agentSessionProvider(deviceId)).requireValue;
    final actions = c.of(Cap.androidGlobalAction);
    final actionsOn = actions == CapabilityState.available;
    return PanelSection(
      title: l10n.androidSection,
      children: [
        if (actions != CapabilityState.unsupported) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (a, icon, label) in [
                  (GlobalAction.back, Icons.arrow_back, l10n.gaBack),
                  (GlobalAction.home, Icons.home_outlined, l10n.gaHome),
                  (GlobalAction.recents, Icons.filter_none, l10n.gaRecents),
                  (
                    GlobalAction.notifications,
                    Icons.notifications_none,
                    l10n.gaNotifications,
                  ),
                  (
                    GlobalAction.quickSettings,
                    Icons.tune,
                    l10n.gaQuickSettings,
                  ),
                  (
                    GlobalAction.powerDialog,
                    Icons.power_settings_new,
                    l10n.gaPowerDialog,
                  ),
                  (
                    GlobalAction.lockScreen,
                    Icons.lock_outline,
                    l10n.gaLockScreen,
                  ),
                ])
                  OutlinedButton.icon(
                    onPressed: actionsOn
                        ? () =>
                              runAction(context, () => session.globalAction(a))
                        : null,
                    icon: Icon(icon),
                    label: Text(label),
                  ),
              ],
            ),
          ),
          if (!actionsOn)
            ListTile(
              dense: true,
              leading: const Icon(Icons.accessibility_new),
              title: Text(l10n.androidNoAccessibility),
              enabled: false,
            ),
        ],
      ],
    );
  }
}

/// Android ses akışları ve zil kipi; "sessiz" kip Rahatsız Etmeyin erişimi olmadan
/// reddedilirse ayrı ipucu gösterilir. İkisi de yoksa bölüm çizilmez.
class AndroidAudioSection extends ConsumerWidget {
  const AndroidAudioSection({
    super.key,
    required this.deviceId,
    required this.caps,
  });
  final String deviceId;
  final Capabilities? caps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final c = caps;
    if (c == null ||
        (c.of(Cap.audioStreams) != CapabilityState.available &&
            c.of(Cap.audioRinger) != CapabilityState.available)) {
      return const SizedBox.shrink();
    }
    final session = ref.read(agentSessionProvider(deviceId)).requireValue;
    final container = ProviderScope.containerOf(context, listen: false);
    return PanelSection(
      title: l10n.androidSection,
      children: [
        if (c.of(Cap.audioStreams) == CapabilityState.available)
          switch (ref.watch(audioStreamsProvider(deviceId))) {
            AsyncData(:final value) => Column(
              children: [
                for (final v in value)
                  _StreamSlider(
                    key: ValueKey(v.stream),
                    stream: v,
                    onEnd: (x) => runAction(context, () async {
                      await session.setStream(v.stream, x);
                      container.invalidate(audioStreamsProvider(deviceId));
                    }),
                  ),
              ],
            ),
            AsyncError(:final error) => ListTile(
              enabled: false,
              title: Text(describeError(l10n, error)),
            ),
            _ => const LinearProgressIndicator(),
          },
        if (c.of(Cap.audioRinger) == CapabilityState.available)
          switch (ref.watch(ringerModeProvider(deviceId))) {
            AsyncData(:final value) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l10n.ringerLabel),
                  const SizedBox(height: 8),
                  SegmentedButton<RingerMode>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      padding: WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 6),
                      ),
                    ),
                    segments: [
                      ButtonSegment(
                        value: RingerMode.normal,
                        label: Text(l10n.ringerNormal),
                      ),
                      ButtonSegment(
                        value: RingerMode.vibrate,
                        label: Text(l10n.ringerVibrate),
                      ),
                      ButtonSegment(
                        value: RingerMode.silent,
                        label: Text(l10n.ringerSilent),
                      ),
                    ],
                    selected: {value},
                    onSelectionChanged: (sel) =>
                        _setRinger(context, ref, sel.single),
                  ),
                ],
              ),
            ),
            AsyncError(:final error) => ListTile(
              enabled: false,
              title: Text(describeError(l10n, error)),
            ),
            _ => const LinearProgressIndicator(),
          },
      ],
    );
  }

  Future<void> _setRinger(
    BuildContext context,
    WidgetRef ref,
    RingerMode m,
  ) async {
    final l10n = RcLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final session = ref.read(agentSessionProvider(deviceId)).requireValue;
    try {
      await session.setRingerMode(m);
    } on RcRemoteException catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e.reason == 'notification_policy'
                ? l10n.androidNoNotificationPolicy
                : describeActionError(l10n, e),
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(describeError(l10n, e))));
    }
    ref.invalidate(ringerModeProvider(deviceId));
  }
}

class _StreamSlider extends StatefulWidget {
  const _StreamSlider({super.key, required this.stream, required this.onEnd});
  final StreamVolume stream;
  final Future<void> Function(int) onEnd;

  @override
  State<_StreamSlider> createState() => _StreamSliderState();
}

class _StreamSliderState extends State<_StreamSlider> {
  late double _v = widget.stream.volume.toDouble();

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final (label, icon) = switch (widget.stream.stream) {
      AudioStream.media => (l10n.streamMedia, Icons.music_note_outlined),
      AudioStream.ring => (l10n.streamRing, Icons.ring_volume_outlined),
      AudioStream.notification => (
        l10n.streamNotification,
        Icons.notifications_none,
      ),
      AudioStream.alarm => (l10n.streamAlarm, Icons.alarm),
      AudioStream.call => (l10n.streamCall, Icons.call_outlined),
    };
    return Padding(
      padding: const EdgeInsets.only(left: 16),
      child: Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 8),
          SizedBox(width: 72, child: Text(label)),
          Expanded(
            child: Slider(
              value: _v,
              max: 100,
              divisions: 100,
              label: '${_v.round()}',
              onChanged: (v) => setState(() => _v = v),
              onChangeEnd: (v) => widget.onEnd(v.round()),
            ),
          ),
          SizedBox(width: 40, child: Text('${_v.round()}')),
        ],
      ),
    );
  }
}
