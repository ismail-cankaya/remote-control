import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../gamepad/pad_device.dart';
import '../../l10n/rc_localizations.dart';
import '../../state/agent_session.dart';
import '../../state/app_prefs.dart';
import '../../state/panel_providers.dart';
import '../../state/presentation.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/page_frame.dart';
import '../panel/panel_common.dart';
import '../settings/look_settings.dart' show savePref;

/// **Sunum** bölümü (telefonda): slayt geçişi, gösteriyi başlatma/bitirme ve süre sayacı.
/// Tuşlar `input.keys` ile gider; PowerPoint, Google Slaytlar, LibreOffice ve PDF
/// görüntüleyicilerin ortak tuşlarıdır (ADR-0048).
class PresentationPage extends ConsumerStatefulWidget {
  const PresentationPage({
    super.key,
    required this.deviceId,
    required this.caps,
  });
  final String deviceId;
  final Capabilities caps;

  @override
  ConsumerState<PresentationPage> createState() => _PresentationPageState();
}

class _PresentationPageState extends ConsumerState<PresentationPage> {
  late final PadDevice _device = ref.read(padDeviceProvider);

  @override
  void initState() {
    super.initState();
    unawaited(_device.keepScreenOn(true));
  }

  @override
  void dispose() {
    unawaited(_device.keepScreenOn(false));
    super.dispose();
  }

  Future<void> _keys(List<String> keys) async {
    unawaited(HapticFeedback.lightImpact());
    await runAction(context, () async {
      final session = ref.read(agentSessionProvider(widget.deviceId));
      await session.requireValue.sendKeys(keys);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    Widget tool(IconData icon, String label, List<String> keys) =>
        OutlinedButton.icon(
          onPressed: () => _keys(keys),
          icon: Icon(icon, size: 18),
          label: Text(label),
        );
    Widget slide(
      String label,
      IconData icon,
      List<String> keys, {
      required bool primary,
    }) {
      final c = RcColors.of(context);
      return FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: primary ? null : c.raised,
          foregroundColor: primary ? null : c.ink,
          minimumSize: const Size(0, 140),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
        onPressed: () => _keys(keys),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40),
            const SizedBox(height: 8),
            Text(label, textAlign: TextAlign.center),
          ],
        ),
      );
    }

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(p, 0, p, 24),
          sliver: SliverFillRemaining(
            hasScrollBody: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PresentationTimer(),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    tool(
                      Icons.play_arrow_outlined,
                      l10n.presentationStart,
                      const ['F5'],
                    ),
                    tool(
                      Icons.slideshow_outlined,
                      l10n.presentationStartHere,
                      const ['ShiftLeft', 'F5'],
                    ),
                    tool(
                      Icons.brightness_2_outlined,
                      l10n.presentationBlack,
                      const ['KeyB'],
                    ),
                    tool(Icons.stop_outlined, l10n.presentationEnd, const [
                      'Escape',
                    ]),
                  ],
                ),
                const SizedBox(height: 16),
                if (widget.caps.of(Cap.pointerShow) ==
                    CapabilityState.available) ...[
                  PointerPad(deviceId: widget.deviceId),
                  const SizedBox(height: 12),
                ],
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 2,
                        child: slide(
                          l10n.presentationPrevious,
                          Icons.arrow_back,
                          const ['PageUp'],
                          primary: false,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 3,
                        child: slide(
                          l10n.presentationNext,
                          Icons.arrow_forward,
                          const ['PageDown'],
                          primary: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Sunum ekranının küçük karşılığı: parmak basılı kaldıkça bilgisayarda kırmızı nokta aynı yerde
/// görünür. Yanıt beklenirken gelen hareketlerden yalnız sonuncusu gönderilir.
class PointerPad extends ConsumerStatefulWidget {
  const PointerPad({super.key, required this.deviceId});
  final String deviceId;

  @override
  ConsumerState<PointerPad> createState() => _PointerPadState();
}

class _PointerPadState extends ConsumerState<PointerPad> {
  AgentSession? _session;
  Offset? _next;
  var _down = false;
  var _sending = false;

  @override
  void dispose() {
    _down = false;
    _next = null;
    super.dispose();
  }

  void _move(Offset local, Size size) {
    if (!_down) setState(() => _down = true);
    _session = ref.read(agentSessionProvider(widget.deviceId)).value;
    _next = Offset(
      (local.dx / size.width).clamp(0, 1).toDouble(),
      (local.dy / size.height).clamp(0, 1).toDouble(),
    );
    unawaited(_pump());
  }

  void _up() {
    if (!_down) return;
    setState(() => _down = false);
    _next = null;
    unawaited(_pump());
  }

  /// Sıradaki konumu gönderir; parmak kalktıysa sonunda gizler. Hata önemsenmez: PC hareketsiz
  /// işaretçiyi kendisi gizler.
  Future<void> _pump() async {
    final s = _session;
    if (_sending || s == null) return;
    _sending = true;
    try {
      while (_next != null) {
        final p = _next!;
        _next = null;
        await s.movePointer(p.dx, p.dy);
      }
      if (!_down) await s.hidePointer();
    } on Exception {
      // bağlantı koptu
    } finally {
      _sending = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: LayoutBuilder(
            builder: (_, box) => Semantics(
              label: l10n.pointerPad,
              child: Listener(
                onPointerDown: (e) => _move(e.localPosition, box.biggest),
                onPointerMove: (e) => _move(e.localPosition, box.biggest),
                onPointerUp: (_) => _up(),
                onPointerCancel: (_) => _up(),
                // Sürükleme sayfayı kaydırmasın.
                child: RawGestureDetector(
                  gestures: {
                    EagerGestureRecognizer:
                        GestureRecognizerFactoryWithHandlers<
                          EagerGestureRecognizer
                        >(EagerGestureRecognizer.new, (_) {}),
                  },
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _down ? c.danger : c.line),
                    ),
                    child: ExcludeSemantics(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            l10n.pointerPad,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.muted),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `12:05` ya da `1:02:05`.
String clockText(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final h = d.inHours;
  return '${h > 0 ? '$h:' : ''}${h > 0 ? two(d.inMinutes % 60) : d.inMinutes}'
      ':${two(d.inSeconds % 60)}';
}

/// Geçen süre, planlanan süre seçiliyse kalan süre. Süre dolunca telefon titrer.
class PresentationTimer extends ConsumerWidget {
  const PresentationTimer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final text = Theme.of(context).textTheme;
    final clock = ref.watch(presentationClockProvider);
    final n = ref.read(presentationClockProvider.notifier);
    final minutes = ref.watch(
      appPrefsProvider.select((p) => p.presentationMinutes),
    );
    final plan = Duration(minutes: minutes);
    ref.listen(presentationClockProvider, (prev, next) {
      if (minutes > 0 &&
          prev != null &&
          prev.elapsed < plan &&
          next.elapsed >= plan) {
        unawaited(HapticFeedback.vibrate());
      }
    });
    final over = minutes > 0 && clock.elapsed >= plan;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          clockText(clock.elapsed),
          style: text.displaySmall?.copyWith(
            color: over ? c.danger : c.ink,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        IconButton(
          tooltip: clock.running ? l10n.timerPause : l10n.timerStart,
          icon: Icon(clock.running ? Icons.pause : Icons.play_arrow),
          onPressed: clock.running ? n.pause : n.start,
        ),
        IconButton(
          tooltip: l10n.timerReset,
          icon: const Icon(Icons.replay),
          onPressed: n.reset,
        ),
        PopupMenuButton<int>(
          tooltip: l10n.timerPlan,
          initialValue: minutes,
          onSelected: (v) =>
              savePref(context, ref, (p) => p.copyWith(presentationMinutes: v)),
          itemBuilder: (_) => [
            for (final m in kPresentationMinutes)
              PopupMenuItem(
                value: m,
                child: Text(m == 0 ? l10n.timerNoPlan : l10n.timerMinutes(m)),
              ),
          ],
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    minutes == 0
                        ? l10n.timerPlan
                        : over
                        ? l10n.timerOver(clockText(clock.elapsed - plan))
                        : l10n.timerLeft(clockText(plan - clock.elapsed)),
                    style: text.bodyMedium?.copyWith(
                      color: over ? c.danger : c.muted,
                    ),
                  ),
                ),
                Icon(Icons.arrow_drop_down, color: c.muted),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
