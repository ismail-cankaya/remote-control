import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'agent_header.dart';

/// Kameranın telefondaki evresi (Kotlin `CameraPhase`).
enum PhoneCameraPhase { off, ready, streaming }

/// Telefondaki kameranın durumu; [facings] boşsa uzaktan kontrol kapalı ya da kamera yok.
class PhoneCameraState {
  const PhoneCameraState({
    this.facings = const {},
    this.phase = PhoneCameraPhase.off,
    this.clientId,
    this.facing = CameraFacing.front,
    this.resolution = CameraResolution.hd,
    this.rotation = 0,
    this.ended,
  });
  final Set<CameraFacing> facings;
  final PhoneCameraPhase phase;

  /// Kamerayı görebilecek bilgisayar.
  final String? clientId;
  final CameraFacing facing;
  final CameraResolution resolution;
  final int rotation;

  /// Son kapanışın nedeni.
  final String? ended;

  bool get on => phase != PhoneCameraPhase.off;

  factory PhoneCameraState.fromMap(Map<Object?, Object?> m) {
    T pick<T extends Enum>(List<T> values, Object? name) =>
        values.firstWhere((v) => v.name == name, orElse: () => values.first);
    return PhoneCameraState(
      facings: {
        for (final f in CameraFacing.values)
          if ((m['facings'] as List?)?.contains(f.name) ?? false) f,
      },
      phase: pick(PhoneCameraPhase.values, m['phase']),
      clientId: m['clientId'] as String?,
      facing: pick(CameraFacing.values, m['facing']),
      resolution: CameraResolution.values.firstWhere(
        (r) => r.wire == m['resolution'],
        orElse: () => CameraResolution.hd,
      ),
      rotation: m['rotation'] as int? ?? 0,
      ended: m['ended'] as String?,
    );
  }
}

/// [call]: kamera görüşmede kullanılıyor.
enum PhoneCameraStart { ok, permission, failed, call }

/// Telefondaki kameranın denetimi; testlerde sahtesiyle değiştirilir.
abstract class PhoneCamera {
  /// Dinlenince şu anki durumu da verir.
  Stream<PhoneCameraState> get states;
  Future<PhoneCameraStart> start({
    required PairedClient pc,
    required CameraFacing facing,
    required CameraResolution resolution,
    required int rotation,
  });

  /// Yalnız verilen alanları değiştirir.
  Future<void> configure({
    CameraFacing? facing,
    CameraResolution? resolution,
    int? rotation,
  });
  Future<void> stop();
  Future<void> openSettings();
}

/// Kotlin `CameraChannel` ile konuşur.
class ChannelPhoneCamera implements PhoneCamera {
  const ChannelPhoneCamera();
  static const _m = MethodChannel('rc/camera');
  static const _e = EventChannel('rc/camera/status');

  @override
  Stream<PhoneCameraState> get states => _e.receiveBroadcastStream().map(
    (e) => PhoneCameraState.fromMap(e as Map<Object?, Object?>),
  );

  @override
  Future<PhoneCameraStart> start({
    required PairedClient pc,
    required CameraFacing facing,
    required CameraResolution resolution,
    required int rotation,
  }) async {
    final r = await _m.invokeMethod<String>('start', {
      'clientId': pc.clientId,
      'name': pc.name,
      'facing': facing.name,
      'resolution': resolution.wire,
      'rotation': rotation,
    });
    return PhoneCameraStart.values.firstWhere(
      (v) => v.name == r,
      orElse: () => PhoneCameraStart.failed,
    );
  }

  @override
  Future<void> configure({
    CameraFacing? facing,
    CameraResolution? resolution,
    int? rotation,
  }) async {
    try {
      await _m.invokeMethod<void>('configure', {
        'facing': ?facing?.name,
        'resolution': ?resolution?.wire,
        'rotation': ?rotation,
      });
    } on PlatformException catch (e) {
      throw RcRemoteException(e.code, e.message ?? e.code);
    }
  }

  @override
  Future<void> stop() => _m.invokeMethod<void>('stop');
  @override
  Future<void> openSettings() => _m.invokeMethod<void>('openSettings');
}

final phoneCameraProvider = Provider<PhoneCamera>(
  (ref) => const ChannelPhoneCamera(),
);

/// Kanal yoksa (Android dışı test ortamı) değer gelmez; satır gösterilir, düğme pasif kalır.
final phoneCameraStateProvider = StreamProvider.autoDispose<PhoneCameraState>(
  (ref) => ref.watch(phoneCameraProvider).states,
  retry: (_, _) => null,
);

/// "Bu cihaz" sayfasındaki satır: kamera ekranını açar, açıkken durumunu yazar.
class PhoneCameraRow extends ConsumerWidget {
  const PhoneCameraRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final on = ref.watch(phoneCameraStateProvider).value?.on ?? false;
    return NavRow(
      icon: Icons.photo_camera_outlined,
      title: l10n.cameraPhoneTitle,
      subtitle: on ? l10n.cameraLive : l10n.cameraPhoneHint,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => FunctionGate(
            LockFunction.camera,
            title: l10n.cameraPhoneTitle,
            child: const PhoneCameraScreen(),
          ),
        ),
      ),
    );
  }
}

/// Telefonu kamera yapma ekranı (ADR-0061): bilgisayar seçilir, kamera başlatılır ve durdurulur.
/// Kamera yalnız buradan açılır; seçimler kaydedilmez.
class PhoneCameraScreen extends ConsumerStatefulWidget {
  const PhoneCameraScreen({super.key});

  @override
  ConsumerState<PhoneCameraScreen> createState() => _PhoneCameraScreenState();
}

class _PhoneCameraScreenState extends ConsumerState<PhoneCameraScreen> {
  String? _pc;

  /// Kamera kapalıyken seçilenler; açıkken ayar Kotlin'deki durumdan okunur.
  var _facing = CameraFacing.front;
  var _resolution = CameraResolution.hd;
  var _rotation = 0;
  var _starting = false;
  PhoneCameraStart? _problem;

  Future<void> _start(PairedClient pc, CameraFacing facing) async {
    setState(() {
      _starting = true;
      _problem = null;
    });
    PhoneCameraStart r;
    try {
      r = await ref
          .read(phoneCameraProvider)
          .start(
            pc: pc,
            facing: facing,
            resolution: _resolution,
            rotation: _rotation,
          );
    } on PlatformException {
      r = PhoneCameraStart.failed;
    }
    if (!mounted) return;
    setState(() {
      _starting = false;
      _problem = r == PhoneCameraStart.ok ? null : r;
    });
  }

  Future<void> _change(
    PhoneCameraState s, {
    CameraFacing? facing,
    CameraResolution? resolution,
    int? rotation,
  }) async {
    setState(() {
      _facing = facing ?? (s.on ? s.facing : _facing);
      _resolution = resolution ?? (s.on ? s.resolution : _resolution);
      _rotation = rotation ?? (s.on ? s.rotation : _rotation);
    });
    if (!s.on) return;
    final l10n = RcLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(phoneCameraProvider)
          .configure(
            facing: facing,
            resolution: resolution,
            rotation: rotation,
          );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(describeActionError(l10n, e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final state = ref.watch(phoneCameraStateProvider).value;
    final s = state ?? const PhoneCameraState();
    final running = ref.watch(agentStatusProvider).value?.running ?? false;
    final pcs = [
      for (final c in ref.watch(pairedClientsProvider).value ?? const [])
        if (c.platform == 'windows') c as PairedClient,
    ];
    final pc =
        pcs.where((c) => c.clientId == (s.on ? s.clientId : _pc)).firstOrNull ??
        (s.on ? null : pcs.firstOrNull);
    final facings = s.facings;
    final facing = s.on
        ? s.facing
        : facings.isEmpty || facings.contains(_facing)
        ? _facing
        : facings.first;
    final rotation = s.on ? s.rotation : _rotation;
    final blocked = !running
        ? l10n.cameraAgentOff
        : state != null && facings.isEmpty
        ? l10n.cameraUnsupported
        : pcs.isEmpty
        ? l10n.cameraNoPc
        : null;
    final note = switch (_problem) {
      PhoneCameraStart.permission => l10n.cameraNeedsPermission,
      PhoneCameraStart.failed => l10n.cameraStartFailed,
      PhoneCameraStart.call => l10n.cameraInCall,
      _ => s.on ? null : cameraEndText(l10n, s.ended),
    };
    return Scaffold(
      appBar: AppBar(
        title: HelpTitle(l10n.cameraPhoneTitle, topic: 'phone-camera'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              !s.on
                  ? l10n.cameraPrivacy
                  : s.phase == PhoneCameraPhase.streaming
                  ? l10n.cameraSeen(pc?.name ?? '')
                  : l10n.cameraWaiting(pc?.name ?? ''),
              key: const Key('cameraStatus'),
            ),
            const SizedBox(height: 16),
            if (blocked != null)
              Text(blocked, key: const Key('cameraBlocked'))
            else ...[
              if (pcs.length > 1)
                SettingsGroup(
                  title: l10n.cameraTarget,
                  children: [
                    RadioGroup<String>(
                      groupValue: pc?.clientId,
                      onChanged: (v) => setState(() => _pc = v),
                      child: Column(
                        children: [
                          for (final c in pcs)
                            RadioListTile<String>(
                              value: c.clientId,
                              enabled: !s.on,
                              title: Text(c.name),
                            ),
                        ],
                      ),
                    ),
                  ],
                )
              else
                SettingsGroup(
                  children: [
                    ValueRow(title: l10n.cameraTarget, value: pcs.first.name),
                  ],
                ),
              SettingsGroup(
                children: [
                  if (facings.length > 1)
                    ChoiceRow<CameraFacing>(
                      title: l10n.cameraFacing,
                      value: facing,
                      options: {
                        CameraFacing.front: l10n.cameraFront,
                        CameraFacing.back: l10n.cameraBack,
                      },
                      onChanged: (f) => unawaited(_change(s, facing: f)),
                    ),
                  ChoiceRow<CameraResolution>(
                    title: l10n.cameraResolution,
                    value: s.on ? s.resolution : _resolution,
                    options: {
                      for (final r in CameraResolution.values) r: r.wire,
                    },
                    onChanged: (r) => unawaited(_change(s, resolution: r)),
                  ),
                  ActionRow(
                    title: l10n.cameraRotation,
                    subtitle: rotation == 0 ? null : '$rotation°',
                    label: l10n.cameraRotate,
                    onPressed: () =>
                        unawaited(_change(s, rotation: (rotation + 90) % 360)),
                  ),
                ],
              ),
              if (note != null) ...[
                Text(note, key: const Key('cameraNote')),
                if (_problem == PhoneCameraStart.permission)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: () => unawaited(
                        ref.read(phoneCameraProvider).openSettings(),
                      ),
                      child: Text(l10n.cameraOpenSettings),
                    ),
                  ),
                const SizedBox(height: 16),
              ],
              if (s.on)
                FilledButton.icon(
                  onPressed: () =>
                      unawaited(ref.read(phoneCameraProvider).stop()),
                  icon: const Icon(Icons.videocam_off_outlined),
                  label: Text(l10n.cameraStop),
                )
              else
                FilledButton.icon(
                  onPressed: state == null || pc == null || _starting
                      ? null
                      : () => unawaited(_start(pc, facing)),
                  icon: const Icon(Icons.videocam_outlined),
                  label: Text(l10n.cameraStart),
                ),
              const SizedBox(height: 12),
              Text(
                l10n.cameraPowerHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
