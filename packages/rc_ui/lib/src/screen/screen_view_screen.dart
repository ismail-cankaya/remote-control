import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../screens/error_text.dart';
import '../state/agent_session.dart';
import '../state/panel_providers.dart';
import 'android_side_bar.dart';
import 'desktop_shell.dart';
import 'elevation_dialog.dart';
import 'input/capture_keys.dart';
import 'input/input_event.dart';
import 'input/key_codes.dart';
import 'input/pointer_to_pc.dart';
import 'input/scan_codes.dart';
import 'input/touch_to_android.dart';
import 'input/touch_to_pc.dart';
import 'screen_peer.dart';
import 'screen_session.dart';
import 'special_keys_bar.dart';
import 'stats_overlay.dart';

/// Yazılım klavyesi alanındaki görünmez yer tutucu: silme tuşu onu siler.
const _sentinel = '​';

/// Durma nedeninin kullanıcı metni.
String describeStopReason(RcLocalizations l10n, String? reason) =>
    switch (reason) {
      'client' => l10n.screenStopClient,
      'connection' => l10n.screenStopConnection,
      'ice' => l10n.screenStopIce,
      'session_change' => l10n.screenStopSession,
      'helper_exit' => l10n.screenStopHelper,
      'projection_revoked' => l10n.screenStopProjectionRevoked,
      kStopPaused => l10n.screenStopPaused,
      _ => l10n.screenStopError,
    };

/// Yayın başlatma hatasının kullanıcı metni.
String describeScreenError(RcLocalizations l10n, Object e) => switch (e) {
  RcRemoteException(reason: 'busy') => l10n.screenErrBusy,
  RcRemoteException(reason: 'indicator_not_allowed') =>
    l10n.screenErrIndicatorNotAllowed,
  RcRemoteException(reason: 'unsupported') => l10n.screenErrUnsupported,
  RcRemoteException(reason: 'consent_denied') => l10n.screenErrConsentDenied,
  RcRemoteException(reason: 'consent_timeout') => l10n.screenErrConsentTimeout,
  RcRemoteException(code: 'internal') => l10n.screenErrEncoder,
  _ => describeElevationError(l10n, e),
};

/// Tam ekran uzaktan görünüm ve kontrol. Yayın durunca nedeniyle (String) kapanır.
/// Android hedefinde (ADR-0030 §7–8) özel tuş çubuğu ve dokunma kipi yoktur; sağda sistem
/// eylemleri çubuğu durur, yazdırılabilir karakterler metin olarak gider.
class ScreenViewScreen extends ConsumerStatefulWidget {
  const ScreenViewScreen({
    super.key,
    required this.deviceId,
    this.monitor = 0,
    this.quality = ScreenQuality.medium,
    this.monitors = const [],
    this.hideIndicator = false,
  });

  /// "Yönetici olarak bağlan": onaydan sonra PC'deki gösterge kapanır (ADR-0029).
  final bool hideIndicator;
  final String deviceId;
  final int monitor;
  final ScreenQuality quality;
  final List<MonitorInfo> monitors;

  @override
  ConsumerState<ScreenViewScreen> createState() => _ScreenViewScreenState();
}

class _ScreenViewScreenState extends ConsumerState<ScreenViewScreen>
    with WidgetsBindingObserver {
  late final StickyModifiers _mods = StickyModifiers(_send);
  late TouchToPcMapper _touch = TouchToPcMapper(mode: TouchMode.direct);
  final _pointer = PointerToPcMapper();
  final _touchAndroid = TouchToAndroidMapper();
  // Android: metin olarak gönderilen tuşların bırakılması yutulur.
  final _textKeys = <PhysicalKeyboardKey>{};
  final _kbCtl = TextEditingController(text: _sentinel);
  final _kbFocus = FocusNode();
  final _videoFocus = FocusNode();
  bool _popped = false;
  // Tam ekran: sistem çubukları gizli, üst çubuk yerine küçük menü düğmesi (_menu: açık mı).
  bool _full = false;
  bool _menu = false;
  bool _dialogOpen = false;
  bool _autoShown = false;
  String? _banner;

  // Uzun basma için sanal saat: son dokunuşun zamanı + geçen tikler.
  Timer? _tick;
  Duration _downAt = Duration.zero;
  int _ticks = 0;
  final _mouseButtons = <int, int>{};

  // Klavye yakalama (ADR-0035): yalnız masaüstü uygulamasında ve Windows hedefinde.
  late final DesktopShell? _shell = ref.read(desktopShellProvider);
  late final CaptureKeys _captureKeys = CaptureKeys(
    send: _send,
    onRelease: () => unawaited(_stopCapture()),
  );
  final _shellSubs = <StreamSubscription<void>>[];
  bool _captured = false;
  bool _captureStarting = false;
  int _captureGen = 0; // durdurma, süren başlatmayı geçersiz kılar
  // Flutter'dan basılı gönderilen tuşlar: araya yakalama girse de bırakılmaları gider.
  final _flutterKeys = <String>{};
  // Tam ekran geçişinde görüntü (ve odağı) yeniden kurulmadan taşınsın.
  final _videoKey = GlobalKey();

  ScreenSessionNotifier get _n =>
      ref.read(screenSessionProvider(widget.deviceId).notifier);

  void _send(InputEvent e) => _n.send(e);

  bool get _android =>
      ref.read(agentSessionProvider(widget.deviceId)).value?.info.platform ==
      'android';
  void _sendAll(List<InputEvent> es) => es.forEach(_send);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_shell case final shell?) {
      _shellSubs
        ..add(
          shell.keys.listen((k) {
            if (_captured) _captureKeys.key(k.code, k.down);
          }),
        )
        ..add(shell.deactivated.listen((_) => unawaited(_stopCapture())));
      _videoFocus.addListener(_onVideoFocus);
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _n.start(
        monitor: widget.monitor,
        quality: widget.quality,
        hideIndicator: widget.hideIndicator,
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) {
      _sendAll(_touch.cancel());
      _mods.releaseAll();
      unawaited(_n.stop(kStopPaused));
    }
  }

  // --- klavye yakalama ---

  /// Görüntü canlı ve kontrol edilebilir mi (onaysız güvenli masaüstünde değil).
  bool _controllable(ScreenViewState s) =>
      s.phase == ScreenPhase.live && (!s.secure || s.approved);

  void _onVideoFocus() {
    if (!_videoFocus.hasFocus) unawaited(_stopCapture());
  }

  Future<void> _startCapture() async {
    final shell = _shell;
    if (shell == null || _android || _captured || _captureStarting) return;
    if (_dialogOpen ||
        !_controllable(ref.read(screenSessionProvider(widget.deviceId)))) {
      return;
    }
    // Buraya kadar basılı gönderilenler bırakılır; bundan sonrası kancadan gelir.
    _send(const InputReleaseAll());
    final gen = ++_captureGen;
    _captureStarting = true;
    final ok = await shell.startCapture(kScanCodes.keys);
    if (gen != _captureGen || !mounted) return; // bu arada durduruldu
    _captureStarting = false;
    if (!ok) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(RcLocalizations.of(context).screenCaptureFailed),
        ),
      );
      return;
    }
    _captureKeys.reset();
    setState(() => _captured = true);
  }

  /// Yakalamayı bitirir ve karşıdaki basılı tuşları bırakır. Tamamlanınca klavye bu PC'dedir.
  Future<void> _stopCapture() async {
    if (!_captured && !_captureStarting) return;
    _captureGen++;
    _captured = false;
    _captureStarting = false;
    _captureKeys.reset();
    if (mounted) {
      _send(const InputReleaseAll());
      setState(() {});
    }
    await _shell?.stopCapture();
  }

  void _setFull(bool v) {
    setState(() {
      _full = v;
      _menu = false;
    });
    SystemChrome.setEnabledSystemUIMode(
      v ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
    if (v && _shell != null) {
      _videoFocus.requestFocus();
      unawaited(_startCapture());
    }
  }

  @override
  void dispose() {
    if (_full) SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    for (final s in _shellSubs) {
      unawaited(s.cancel());
    }
    _videoFocus.removeListener(_onVideoFocus);
    if (_captured || _captureStarting) unawaited(_shell?.stopCapture());
    _kbCtl.dispose();
    _kbFocus.dispose();
    _videoFocus.dispose();
    _mods.dispose();
    super.dispose();
  }

  // --- işaretçi ---

  void _onDown(PointerDownEvent e) {
    _videoFocus.requestFocus();
    if (e.kind == PointerDeviceKind.touch && _android) {
      _sendAll(_touchAndroid.down(e.pointer, e.localPosition));
      return;
    }
    if (e.kind == PointerDeviceKind.touch) {
      _sendAll(_touch.down(e.pointer, e.localPosition, e.timeStamp));
      _downAt = e.timeStamp;
      _ticks = 0;
      _tick ??= Timer.periodic(const Duration(milliseconds: 100), (_) {
        _ticks++;
        _sendAll(_touch.tick(_downAt + Duration(milliseconds: 100 * _ticks)));
      });
      return;
    }
    unawaited(_startCapture());
    _captureKeys.beforePointer();
    _sendAll(_pointer.move(e.localPosition));
    _mouseButtons[e.pointer] = e.buttons;
    _sendAll(_buttons(0, e.buttons));
  }

  void _onMove(PointerMoveEvent e) {
    if (e.kind == PointerDeviceKind.touch && _android) {
      _sendAll(_touchAndroid.move(e.pointer, e.localPosition));
      return;
    }
    if (e.kind == PointerDeviceKind.touch) {
      _sendAll(_touch.move(e.pointer, e.localPosition, e.timeStamp));
      return;
    }
    _sendAll(_pointer.move(e.localPosition));
    final prev = _mouseButtons[e.pointer] ?? 0;
    if (prev != e.buttons) {
      _sendAll(_buttons(prev, e.buttons));
      _mouseButtons[e.pointer] = e.buttons;
    }
  }

  void _onUp(PointerEvent e) {
    if (e.kind == PointerDeviceKind.touch && _android) {
      _sendAll(_touchAndroid.up(e.pointer));
      return;
    }
    if (e.kind == PointerDeviceKind.touch) {
      _sendAll(_touch.up(e.pointer, e.timeStamp));
      if (e is PointerUpEvent || e is PointerCancelEvent) {
        // Başka parmak kalmadıysa tik durur.
        _tick?.cancel();
        _tick = null;
      }
      return;
    }
    final prev = _mouseButtons.remove(e.pointer) ?? 0;
    _sendAll(_buttons(prev, 0));
  }

  List<InputEvent> _buttons(int prev, int now) => [
    for (final (bit, b) in const [
      (kPrimaryButton, PcButton.left),
      (kSecondaryButton, PcButton.right),
      (kMiddleMouseButton, PcButton.middle),
      (kBackMouseButton, PcButton.back),
      (kForwardMouseButton, PcButton.forward),
    ])
      if ((prev & bit) != (now & bit)) InputButton(b, (now & bit) != 0),
  ];

  void _onSignal(PointerSignalEvent e) {
    if (e is PointerScrollEvent) {
      _captureKeys.beforePointer();
      _sendAll(_pointer.scroll(e.scrollDelta));
    }
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (_android) {
      // Telefonda klavye düzeni yok: yazdırılabilir karakter (Ctrl/Alt/Meta yokken) metin.
      final ch = e.character;
      final hw = HardwareKeyboard.instance;
      if ((e is KeyDownEvent || e is KeyRepeatEvent) &&
          ch != null &&
          ch.isNotEmpty &&
          ch.runes.every((r) => r >= 0x20 && r != 0x7f) &&
          !hw.isControlPressed &&
          !hw.isAltPressed &&
          !hw.isMetaPressed) {
        _textKeys.add(e.physicalKey);
        _send(InputText(ch));
        return KeyEventResult.handled;
      }
      if (e is KeyUpEvent && _textKeys.remove(e.physicalKey)) {
        return KeyEventResult.handled;
      }
    }
    final code = w3cCode(e.physicalKey);
    if (code == null) return KeyEventResult.ignored;
    if (e is KeyUpEvent) {
      if (_flutterKeys.remove(code) || !_captured) _send(InputKey(code, false));
    } else if (!_captured) {
      // Yakalarken tuşlar kancadan gelir; kancanın bıraktığı (ör. ajanın işaretli girişi)
      // gönderilmez.
      _flutterKeys.add(code);
      _send(InputKey(code, true));
    }
    return KeyEventResult.handled;
  }

  // --- yazılım klavyesi ---

  void _onSoftText(String v) {
    if (v == _sentinel) return;
    if (v.isEmpty) {
      _mods.press('Backspace');
    } else {
      final text = v.replaceAll(_sentinel, '');
      for (final part in text.split('\n').indexed) {
        if (part.$1 > 0) _mods.press('Enter');
        _typeText(part.$2);
      }
    }
    _kbCtl.value = const TextEditingValue(
      text: _sentinel,
      selection: TextSelection.collapsed(offset: 1),
    );
  }

  void _typeText(String text) {
    if (text.isEmpty) return;
    // Değiştirici etkinken harf ve rakam kısayol olarak (Ctrl+C) gider.
    if (_mods.anyActive && text.length == 1) {
      final c = text.toUpperCase();
      final code = RegExp(r'^[A-Z]$').hasMatch(c)
          ? 'Key$c'
          : RegExp(r'^[0-9]$').hasMatch(c)
          ? 'Digit$c'
          : null;
      if (code != null) {
        _mods.press(code);
        return;
      }
    }
    final runes = text.runes.toList();
    for (var i = 0; i < runes.length; i += 64) {
      _send(
        InputText(
          String.fromCharCodes(
            runes.sublist(i, i + 64 > runes.length ? runes.length : i + 64),
          ),
        ),
      );
    }
  }

  // --- onay ---

  Future<void> _askElevation(ElevationMethod method) async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    // Pencereye yazılanlar (parola) karşı PC'ye gitmesin.
    await _stopCapture();
    if (!mounted) return;
    final (ok, err) = await showElevationDialog(
      context,
      method: method,
      elevate: (pw) => _n.elevate(password: pw),
    );
    _dialogOpen = false;
    if (!mounted) return;
    if (!ok) _n.dismissElevation();
    setState(() => _banner = ok ? null : (err ?? ''));
  }

  void _stop() {
    unawaited(_stopCapture());
    _sendAll(_touch.cancel());
    _mods.releaseAll();
    unawaited(_n.stop());
  }

  /// Android yan çubuğu: sistem eylemi ya da kilit; hata kısa bildirimle gösterilir.
  void _sideAction(Future<void> Function(AgentSession s) f) {
    unawaited(() async {
      try {
        await f(await ref.read(agentSessionProvider(widget.deviceId).future));
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(describeActionError(RcLocalizations.of(context), e)),
          ),
        );
      }
    }());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final st = ref.watch(screenSessionProvider(widget.deviceId));
    final android =
        ref.watch(agentSessionProvider(widget.deviceId)).value?.info.platform ==
        'android';
    ref.listen(screenSessionProvider(widget.deviceId), (prev, next) {
      if (!_controllable(next)) unawaited(_stopCapture());
      if (next.phase == ScreenPhase.stopped && !_popped) {
        _popped = true;
        Navigator.of(context).pop(next.stopReason);
      }
      final need = next.elevation;
      if (need != null && prev?.elevation == null && !_autoShown) {
        _autoShown = true;
        unawaited(_askElevation(need.method));
      } else if (need != null && prev?.elevation == null) {
        setState(() => _banner ??= '');
      }
      if (next.approved && !(prev?.approved ?? false)) {
        setState(() => _banner = null);
        if (widget.hideIndicator) {
          ScaffoldMessenger.maybeOf(
            context,
          )?.showSnackBar(SnackBar(content: Text(l10n.screenIndicatorHidden)));
        }
      }
    });
    final method = st.elevation?.method ?? ElevationMethod.password;
    final topBar = _TopBar(
      st: st,
      monitors: widget.monitors,
      touchMode: _touch.mode,
      showTouchMode: !android,
      onMode: (m) {
        _sendAll(
          _touch.cancel(),
        ); // süren sürükleme sol düğmeyi basılı bırakmasın
        setState(() => _touch = TouchToPcMapper(mode: m));
      },
      onKeyboard: () {
        _kbFocus.requestFocus();
        SystemChannels.textInput.invokeMethod<void>('TextInput.show');
      },
      onMonitor: (m) => _n.configure(monitor: m),
      onQuality: (q) => _n.configure(quality: q),
      onStop: _stop,
      fullscreen: _full,
      onFullscreen: () => _setFull(!_full),
    );
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && !_popped) {
          _popped = true;
          _stop();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              if (!_full) topBar,
              if (_banner != null)
                MaterialBanner(
                  content: Text(
                    [
                      l10n.screenElevationNeeded,
                      if (_banner!.isNotEmpty) _banner!,
                    ].join(' · '),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => _askElevation(method),
                      child: Text(l10n.screenElevate),
                    ),
                  ],
                ),
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: _full
                          ? Stack(
                              children: [
                                Positioned.fill(
                                  child: _video(context, st, l10n, method),
                                ),
                                if (_menu)
                                  Positioned(
                                    top: 0,
                                    left: 0,
                                    right: 0,
                                    child: topBar,
                                  ),
                                Positioned(
                                  top: _menu ? 52 : 4,
                                  right: 4,
                                  child: _MenuButton(
                                    open: _menu,
                                    stats: _menu ? null : st.stats,
                                    onTap: () => setState(() => _menu = !_menu),
                                  ),
                                ),
                              ],
                            )
                          : _video(context, st, l10n, method),
                    ),
                    if (android)
                      AndroidSideBar(
                        onAction: (g) => _sideAction((s) => s.globalAction(g)),
                        onLock: () => _sideAction((s) => s.lock()),
                      ),
                  ],
                ),
              ),
              if (!android) SpecialKeysBar(mods: _mods),
              // Görünmez yazılım klavyesi alanı.
              SizedBox(
                height: 1,
                child: Opacity(
                  opacity: 0,
                  child: TextField(
                    key: const Key('softKeyboard'),
                    controller: _kbCtl,
                    focusNode: _kbFocus,
                    autocorrect: false,
                    enableSuggestions: false,
                    keyboardType: TextInputType.multiline,
                    maxLines: null,
                    onChanged: _onSoftText,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _video(
    BuildContext context,
    ScreenViewState st,
    RcLocalizations l10n,
    ElevationMethod method,
  ) {
    final white = Theme.of(context).textTheme.bodyLarge
        ?.copyWith(color: Colors.white);
    if (st.phase == ScreenPhase.error && st.resumed) {
      // Kopmadan sonra yeniden başlatma tutmadı (ADR-0034 §4).
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.screenInterrupted, style: white),
              const SizedBox(height: 8),
              Text(
                describeScreenError(l10n, st.error!),
                style: white,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => unawaited(_n.restart()),
                child: Text(l10n.screenRestart),
              ),
            ],
          ),
        ),
      );
    }
    if (st.phase == ScreenPhase.error) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            describeScreenError(l10n, st.error!),
            style: white,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final peer = _n.peer;
    if (st.phase == ScreenPhase.connecting || peer == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(
              st.phase == ScreenPhase.interrupted
                  ? l10n.screenReconnecting
                  : st.consentPending
                  ? l10n.screenConsentPending
                  : l10n.screenConnecting,
              style: white,
            ),
            if (st.consentPending && st.consentAuto) ...[
              const SizedBox(height: 4),
              Text(l10n.screenConsentAuto, style: white),
            ],
          ],
        ),
      );
    }
    if (st.secure && !st.approved) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.admin_panel_settings,
                color: Colors.white,
                size: 48,
              ),
              const SizedBox(height: 12),
              Text(
                l10n.screenSecureDesktop,
                style: white,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => _askElevation(method),
                child: Text(l10n.screenElevate),
              ),
            ],
          ),
        ),
      );
    }
    final offer = st.offer;
    return LayoutBuilder(
      builder: (context, c) {
        final video = Size(
          (offer?.width ?? 16).toDouble(),
          (offer?.height ?? 9).toDouble(),
        );
        _touch.setViewport(c.biggest, video);
        _pointer.setViewport(c.biggest, video);
        _touchAndroid.setViewport(c.biggest, video);
        return Focus(
          key: _videoKey,
          focusNode: _videoFocus,
          onKeyEvent: _onKey,
          child: MouseRegion(
            // Yakalarken yalnız karşı PC'nin görüntüye çizili imleci görünür.
            cursor: _captured ? SystemMouseCursors.none : MouseCursor.defer,
            child: Listener(
              key: const Key('screenVideo'),
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onDown,
              onPointerMove: _onMove,
              onPointerHover: (e) => _sendAll(_pointer.move(e.localPosition)),
              onPointerUp: _onUp,
              onPointerCancel: _onUp,
              onPointerSignal: _onSignal,
              child: SizedBox.expand(child: peer.view()),
            ),
          ),
        );
      },
    );
  }
}

/// Tam ekranda sağ üstte duran yarı saydam düğme: kapalıyken istatistikleri de gösterir.
class _MenuButton extends StatelessWidget {
  const _MenuButton({
    required this.open,
    required this.stats,
    required this.onTap,
  });
  final bool open;
  final ScreenStats? stats;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return Material(
      color: Colors.black54,
      shape: const StadiumBorder(),
      child: Padding(
        padding: const EdgeInsets.only(left: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatsOverlay(stats: stats),
            IconButton(
              tooltip: l10n.screenMenu,
              color: Colors.white,
              icon: Icon(open ? Icons.close : Icons.menu),
              onPressed: onTap,
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.st,
    required this.monitors,
    required this.touchMode,
    this.showTouchMode = true,
    required this.onMode,
    required this.onKeyboard,
    required this.onMonitor,
    required this.onQuality,
    required this.onStop,
    required this.fullscreen,
    required this.onFullscreen,
  });
  final bool fullscreen;
  final VoidCallback onFullscreen;
  final ScreenViewState st;
  final List<MonitorInfo> monitors;
  final TouchMode touchMode;
  final bool showTouchMode;
  final ValueChanged<TouchMode> onMode;
  final VoidCallback onKeyboard;
  final ValueChanged<int> onMonitor;
  final ValueChanged<ScreenQuality> onQuality;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return Material(
      color: Colors.black87,
      child: IconTheme(
        data: const IconThemeData(color: Colors.white),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              if (monitors.length > 1)
                PopupMenuButton<int>(
                  tooltip: l10n.screenMonitor,
                  icon: const Icon(Icons.monitor),
                  onSelected: onMonitor,
                  itemBuilder: (_) => [
                    for (final m in monitors)
                      CheckedPopupMenuItem(
                        value: m.index,
                        checked: m.index == st.monitor,
                        child: Text(
                          l10n.screenMonitorLabel(
                            m.index + 1,
                            m.width,
                            m.height,
                          ),
                        ),
                      ),
                  ],
                ),
              PopupMenuButton<ScreenQuality>(
                tooltip: l10n.screenQuality,
                icon: const Icon(Icons.high_quality),
                onSelected: onQuality,
                itemBuilder: (_) => [
                  for (final q in ScreenQuality.values)
                    CheckedPopupMenuItem(
                      value: q,
                      checked: q == st.quality,
                      child: Text(qualityLabel(l10n, q)),
                    ),
                ],
              ),
              if (showTouchMode)
                IconButton(
                  tooltip: touchMode == TouchMode.direct
                      ? l10n.screenModeDirect
                      : l10n.screenModeTouchpad,
                  icon: Icon(
                    touchMode == TouchMode.direct
                        ? Icons.touch_app
                        : Icons.mouse,
                  ),
                  onPressed: () => onMode(
                    touchMode == TouchMode.direct
                        ? TouchMode.touchpad
                        : TouchMode.direct,
                  ),
                ),
              IconButton(
                tooltip: l10n.screenKeyboard,
                icon: const Icon(Icons.keyboard),
                onPressed: onKeyboard,
              ),
              IconButton(
                tooltip: fullscreen
                    ? l10n.screenExitFullscreen
                    : l10n.screenFullscreen,
                icon: Icon(
                  fullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                ),
                onPressed: onFullscreen,
              ),
              StatsOverlay(stats: st.stats),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: onStop,
                icon: const Icon(
                  Icons.stop_circle_outlined,
                  color: Colors.redAccent,
                ),
                label: Text(
                  l10n.screenStop,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String qualityLabel(RcLocalizations l10n, ScreenQuality q) => switch (q) {
  ScreenQuality.low => l10n.screenQualityLow,
  ScreenQuality.medium => l10n.screenQualityMedium,
  ScreenQuality.high => l10n.screenQualityHigh,
};
