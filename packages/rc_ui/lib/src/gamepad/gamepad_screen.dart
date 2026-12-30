import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:material_ui/material_ui.dart';

import '../bluetooth_input/bt_input_session.dart';
import '../l10n/rc_localizations.dart';
import '../theme/rc_colors.dart';
import '../widgets/motion.dart';
import 'gamepad_session.dart';
import 'landscape_scope.dart';
import 'pad_device.dart';
import 'pad_input.dart';
import 'pad_layout.dart';
import 'pad_painter.dart';
import 'pad_text.dart';

/// Tam ekran oyun kolu (ADR-0040). Açılınca kol PC'ye takılır, kapanınca çıkar. Arka plana
/// geçince kol çıkar, dönünce yeniden takılır.
class GamepadScreen extends ConsumerStatefulWidget {
  const GamepadScreen({
    super.key,
    required String this.deviceId,
    required this.layout,
  });

  /// Kol, telefonun Bluetooth bağlantısından gider (ADR-0041). Açan sayfa bağlantıyı tutar.
  const GamepadScreen.bluetooth({super.key, required this.layout})
    : deviceId = null;

  /// null ise Bluetooth.
  final String? deviceId;
  final PadLayout layout;

  @override
  ConsumerState<GamepadScreen> createState() => _GamepadScreenState();
}

class _GamepadScreenState extends ConsumerState<GamepadScreen>
    with WidgetsBindingObserver {
  late final _input = PadInput(widget.layout);
  late final PadDevice _device = ref.read(padDeviceProvider);
  StreamSubscription<MotionSample>? _motion;
  bool _noMotion = false;
  bool _background = false;
  bool _menuOpen = false;

  /// Ekran kapanıyor: kapanma geçişi sürerken gelen eğim kolu yeniden oynatmaz.
  bool _closing = false;

  /// Kol bağlanınca telefonun duruşu düz sayılır: açılırken telefon henüz dikey olabilir.
  bool _needCenter = true;

  ProviderListenable<PadSessionState> get _states => switch (widget.deviceId) {
    final id? => gamepadSessionProvider(id),
    null => btPadProvider,
  };

  PadLink get _session => switch (widget.deviceId) {
    final id? => ref.read(gamepadSessionProvider(id).notifier),
    null => ref.read(btPadProvider.notifier),
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _input.addListener(_onInput);
    // Bluetooth'ta ekranı bağlantıyı tutan sayfa açık tutar.
    if (widget.deviceId != null) unawaited(_device.keepScreenOn(true));
    unawaited(_startMotion());
    Future.microtask(() {
      if (mounted) unawaited(_session.start());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_motion?.cancel());
    if (widget.deviceId != null) unawaited(_device.keepScreenOn(false));
    _input.dispose();
    super.dispose();
  }

  void _onInput() {
    if (!_closing) _session.send(_input.report);
  }

  void _close() {
    if (_closing) return;
    unawaited(_motion?.cancel());
    _motion = null;
    _input.releaseAll();
    _closing = true;
  }

  Future<void> _startMotion() async {
    final gyro = widget.layout.usesGyro;
    if (!gyro && !widget.layout.usesTilt) return;
    final has = await _device.hasMotion(gyro: gyro);
    if (!mounted || _closing || _background || _motion != null) return;
    if (!has) {
      setState(() => _noMotion = true);
      _input.layout = widget.layout.withoutMotion();
      return;
    }
    _motion = _device
        .motion(gyro: gyro)
        .listen(_input.motion, onError: (Object _) {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused && !_background) {
      _background = true;
      _needCenter = true;
      unawaited(_motion?.cancel());
      _motion = null;
      _input.releaseAll();
      unawaited(_session.stop(kPadPaused));
    } else if (s == AppLifecycleState.resumed && _background) {
      _background = false;
      unawaited(_startMotion());
      final st = ref.read(_states);
      if (st.phase == PadPhase.stopped && st.reason == kPadPaused) {
        unawaited(_session.start());
      }
    }
  }

  Future<void> _menu() async {
    if (_menuOpen) return;
    _menuOpen = true;
    final l10n = RcLocalizations.of(context);
    final close = await showRcDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(padLayoutName(l10n, widget.layout)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.padClose),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.padResume),
          ),
        ],
      ),
    );
    _menuOpen = false;
    if (close == true && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final s = ref.watch(_states);
    ref.listen(_states, (_, next) {
      if (next.phase != PadPhase.live || !_needCenter) return;
      _needCenter = false;
      _input.resetPitch();
    });
    final failed = s.phase == PadPhase.stopped || s.phase == PadPhase.error;
    final status = switch (s.phase) {
      PadPhase.live => switch (s.player) {
        final n? => l10n.padPlayer(n),
        null => l10n.padConnected,
      },
      PadPhase.interrupted => l10n.padInterrupted,
      _ => l10n.padConnecting,
    };
    return LandscapeScope(
      child: PopScope(
        // Oyunda kenardan yanlışlıkla geri kaydırılabilir: önce menü.
        canPop: failed,
        onPopInvokedWithResult: (popped, _) {
          popped ? _close() : unawaited(_menu());
        },
        child: Scaffold(
          backgroundColor: c.ground,
          body: SafeArea(
            child: Stack(
              fit: StackFit.expand,
              children: [
                _PadSurface(input: _input),
                Align(
                  alignment: Alignment.topCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: l10n.padMenu,
                        icon: const Icon(Icons.more_horiz),
                        onPressed: _menu,
                      ),
                      if (!failed)
                        IgnorePointer(
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              status,
                              textScaler: MediaQuery.textScalerOf(context)
                                  .clamp(maxScaleFactor: 1.4),
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(color: c.muted),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (_noMotion && !failed)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: IgnorePointer(
                      child: Text(
                        l10n.padNoMotion,
                        textAlign: TextAlign.center,
                        textScaler: MediaQuery.textScalerOf(context)
                            .clamp(maxScaleFactor: 1.4),
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: c.muted),
                      ),
                    ),
                  ),
                if (failed)
                  _StoppedCard(
                    message: s.error != null
                        ? describePadError(l10n, s.error!)
                        : describePadStop(l10n, s.reason),
                    onRetry: s.canRetry
                        ? () => unawaited(_session.start())
                        : null,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Dokunulan yüzey: her parmak kendi parçasını sürer.
class _PadSurface extends StatelessWidget {
  const _PadSurface({required this.input});
  final PadInput input;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      input.resize(box.biggest);
      return Listener(
        key: const Key('padSurface'),
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => input.down(e.pointer, e.localPosition),
        onPointerMove: (e) => input.move(e.pointer, e.localPosition),
        onPointerUp: (e) => input.up(e.pointer),
        onPointerCancel: (e) => input.up(e.pointer),
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: PadPainter(
              layout: input.layout,
              colors: RcColors.of(context),
              l10n: RcLocalizations.of(context),
              input: input,
              repaint: input,
            ),
          ),
        ),
      );
    },
  );
}

class _StoppedCard extends StatelessWidget {
  const _StoppedCard({required this.message, required this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return ColoredBox(
      color: RcColors.of(context).ground.withValues(alpha: 0.85),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text(message, textAlign: TextAlign.center),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text(l10n.padClose),
                        ),
                        if (onRetry != null)
                          FilledButton(
                            onPressed: onRetry,
                            child: Text(l10n.reconnect),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
