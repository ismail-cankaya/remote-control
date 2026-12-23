import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../camera/camera_session.dart';
import '../../camera/virtual_camera.dart';
import '../../l10n/rc_localizations.dart';
import '../../nav/device_sections.dart';
import '../../nav/nav_state.dart';
import '../../state/app_prefs.dart';
import '../../widgets/page_frame.dart';
import '../../widgets/rc_box.dart';
import '../../widgets/settings_group.dart';
import '../error_text.dart';
import '../panel/format.dart';
import '../settings/look_settings.dart' show savePref;

/// Kameranın neden kapandığı; telefon ve bilgisayar aynı metni gösterir.
String? cameraEndText(RcLocalizations l10n, String? reason) => switch (reason) {
  null || 'client' || 'phone' => null,
  'timeout' => l10n.cameraEndTimeout,
  'camera_lost' || 'camera_in_use' => l10n.cameraEndInUse,
  'camera_permission' => l10n.cameraEndPermission,
  'connection' || 'ice' => l10n.cameraEndConnection,
  _ => l10n.cameraEndError,
};

/// Telefonun kamerası (ADR-0061). Kamera telefonda başlatılınca, sayfa açıksa görüntü
/// kendiliğinden gelir; bilgisayar kamerayı açamaz.
class CameraPage extends ConsumerStatefulWidget {
  const CameraPage({super.key, required this.deviceId, required this.caps});
  final String deviceId;
  final Capabilities caps;

  @override
  ConsumerState<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends ConsumerState<CameraPage> {
  @override
  void initState() {
    super.initState();
    _startIfReady();
  }

  @override
  void didUpdateWidget(CameraPage old) {
    super.didUpdateWidget(old);
    if (old.caps.of(Cap.cameraStream) != widget.caps.of(Cap.cameraStream)) {
      _startIfReady();
    }
  }

  void _startIfReady() {
    if (widget.caps.of(Cap.cameraStream) != CapabilityState.available) return;
    unawaited(
      Future(() {
        if (mounted) return _session.start();
      }),
    );
  }

  CameraSessionNotifier get _session =>
      ref.read(cameraSessionProvider(widget.deviceId).notifier);

  Future<void> _configure({
    CameraFacing? facing,
    CameraResolution? resolution,
    int? rotation,
  }) async {
    final l10n = RcLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await _session.configure(
        facing: facing,
        resolution: resolution,
        rotation: rotation,
      );
    } catch (e) {
      messenger?.showSnackBar(
        SnackBar(content: Text(describeActionError(l10n, e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final v = ref.watch(cameraSessionProvider(widget.deviceId));
    final p = pagePadding(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(p, 0, p, 24),
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...v.active ? _live(l10n, v) : _waiting(l10n, v),
              const SizedBox(height: 20),
              _Everywhere(v.shared),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _waiting(RcLocalizations l10n, CameraViewState v) {
    final cap = widget.caps.of(Cap.cameraStream);
    final ready = cap == CapabilityState.available;
    final note = v.error != null
        ? describeActionError(l10n, v.error!)
        : cameraEndText(l10n, v.stopReason);
    return [
      RcBox(
        icon: Icons.photo_camera_outlined,
        title: ready ? l10n.cameraReadyTitle : l10n.cameraHowTitle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 8),
            if (note != null) ...[
              Text(note, key: const Key('cameraNote')),
              const SizedBox(height: 12),
            ],
            if (cap == CapabilityState.needsNetwork)
              Text(capabilityReason(l10n, cap))
            else if (ready)
              FilledButton.icon(
                onPressed: () => unawaited(_session.start()),
                icon: const Icon(Icons.videocam_outlined),
                label: Text(l10n.cameraShow),
              )
            else ...[
              Text(l10n.cameraHowSteps),
              const SizedBox(height: 12),
              Text(
                l10n.cameraPrivacy,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    ];
  }

  List<Widget> _live(RcLocalizations l10n, CameraViewState v) {
    final s = v.settings;
    final stats = v.stats;
    final live = v.phase == CameraViewPhase.live;
    final height = (MediaQuery.sizeOf(context).height * 0.6).clamp(200, 640);
    return [
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: ColoredBox(
          color: Colors.black,
          child: SizedBox(
            height: height.toDouble(),
            child: Semantics(
              label: l10n.cameraPreview,
              image: true,
              child: live
                  ? _session.peer?.view()
                  : const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        !live
            ? l10n.cameraConnecting
            : v.noVideo
            ? l10n.cameraNoVideo
            : stats == null
            ? l10n.cameraLive
            : l10n.cameraStats(stats.fps, stats.latencyMs),
        key: const Key('cameraStatus'),
      ),
      const SizedBox(height: 16),
      if (s != null)
        SettingsGroup(
          children: [
            ChoiceRow<CameraFacing>(
              title: l10n.cameraFacing,
              value: s.facing,
              options: {
                CameraFacing.front: l10n.cameraFront,
                CameraFacing.back: l10n.cameraBack,
              },
              onChanged: (f) => unawaited(_configure(facing: f)),
            ),
            ChoiceRow<CameraResolution>(
              title: l10n.cameraResolution,
              value: s.resolution,
              options: {for (final r in CameraResolution.values) r: r.wire},
              onChanged: (r) => unawaited(_configure(resolution: r)),
            ),
            ActionRow(
              title: l10n.cameraRotation,
              subtitle: l10n.cameraRotationHint,
              label: l10n.cameraRotate,
              onPressed: () =>
                  unawaited(_configure(rotation: (s.rotation + 90) % 360)),
            ),
          ],
        ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: FilledButton.icon(
          onPressed: () => unawaited(_session.stop()),
          icon: const Icon(Icons.videocam_off_outlined),
          label: Text(l10n.cameraClose),
        ),
      ),
      const SizedBox(height: 8),
      Text(l10n.cameraCloseHint, style: Theme.of(context).textTheme.bodySmall),
    ];
  }
}

/// Bütün uygulamalarda kamera anahtarı; yalnız sanal kamera sunabilen uygulamada (Windows).
class _Everywhere extends ConsumerWidget {
  const _Everywhere(this.shared);
  final SharedCamera shared;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final s = ref.watch(virtualCameraSupportProvider).value;
    if (s == null) return const SizedBox();
    final ready = s.supported && s.installed;
    final on = ref.watch(appPrefsProvider).cameraEverywhere;
    return SettingsGroup(
      children: [
        SwitchRow(
          title: l10n.cameraEverywhere,
          subtitle: !s.supported
              ? l10n.cameraEverywhereWindows11
              : !s.installed
              ? l10n.cameraEverywhereNotInstalled
              : switch (shared) {
                  SharedCamera.on => l10n.cameraEverywhereOn,
                  SharedCamera.denied => l10n.cameraEverywhereDenied,
                  SharedCamera.failed => l10n.cameraEverywhereFailed,
                  _ => l10n.cameraEverywhereHint,
                },
          value: ready && on,
          onChanged: ready
              ? (v) => savePref(
                  context,
                  ref,
                  (p) => p.copyWith(cameraEverywhere: v),
                )
              : null,
        ),
      ],
    );
  }
}

/// Genel bakış'taki kamera kutusu.
class CameraBox extends ConsumerWidget {
  const CameraBox({super.key, required this.deviceId, required this.caps});
  final String deviceId;
  final Capabilities caps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final cap = caps.of(Cap.cameraStream);
    final live = ref.watch(cameraSessionProvider(deviceId)).active;
    return RcBox(
      icon: Icons.photo_camera_outlined,
      title: l10n.sectionCamera,
      subtitle: live
          ? l10n.cameraLive
          : cap == CapabilityState.available
          ? l10n.cameraReadyTitle
          : l10n.cameraOverview,
      disabledReason: cap == CapabilityState.needsNetwork
          ? capabilityReason(l10n, cap)
          : null,
      onTap: () =>
          ref.read(navProvider.notifier).openSection(DeviceSection.camera),
    );
  }
}
