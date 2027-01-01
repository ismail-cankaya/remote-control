import 'dart:async';
import 'dart:math' show min;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../help/help_here.dart';
import '../l10n/rc_localizations.dart';
import '../screens/device/apps_page.dart';
import '../screens/error_text.dart';
import '../screens/messages/chat_view.dart';
import '../state/agent_session.dart';
import '../state/app_prefs.dart';
import '../state/chat.dart';
import '../state/desktop_tray.dart';
import '../state/elevation.dart';
import '../state/device_lock.dart';
import '../state/panel_providers.dart';
import '../state/phone_approval.dart';
import '../state/providers.dart';
import '../support/call_box.dart';
import '../support/call_page.dart';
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
import 'recording_badge.dart';
import 'screen_peer.dart';
import 'screen_session.dart';
import 'screen_top_bar.dart';
import 'screen_zoom.dart';
import 'screen_zoom_view.dart';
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
      'admin_required' => l10n.screenStopAdmin,
      'guest_expired' => l10n.screenStopGuest,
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
  late TouchToPcMapper _touch = _newTouch(
    ref.read(appPrefsProvider).touchMode,
    const Offset(.5, .5),
  );
  // "Tam ekran başlat": görüntü ilk canlandığında bir kez.
  late bool _fullPending = ref.read(appPrefsProvider).startFullscreen;
  final _pointer = PointerToPcMapper();
  final _touchAndroid = TouchToAndroidMapper();
  // Android: metin olarak gönderilen tuşların bırakılması yutulur.
  final _textKeys = <PhysicalKeyboardKey>{};
  final _kbCtl = TextEditingController(text: _sentinel);
  final _kbFocus = FocusNode();
  final _videoFocus = FocusNode();
  bool _popped = false;
  late bool _hide = widget.hideIndicator;
  // Tam ekran: sistem çubukları gizli, üst çubuk yerine küçük menü düğmesi (_menu: açık mı).
  bool _full = false;
  bool _menu = false;
  // Yan panel: yatayda sağda, dikte altta.
  _Side _side = _Side.none;
  bool _dialogOpen = false;
  ModalRoute<Object?>? _elevationRoute;
  bool _autoShown = false;
  String? _banner;

  // Uzun basma için sanal saat: son dokunuşun zamanı + geçen tikler.
  Timer? _tick;

  // Yakınlaştırma (7.8.0): yalnız telefonda ve Windows hedefinde.
  late final ScreenZoom _zoom;
  bool _zoomBar = false;
  bool _framing = false;
  Size _area = Size.zero, _videoSize = Size.zero;
  final _fingers = <int>{};
  Timer? _followTimer;

  // Bilgisayarın kendi imleci (ADR-0115): yalnız izlenirken istenir.
  late final ScreenSessionNotifier _session;
  bool _cursorOn = false;
  bool _cursorKnown = true; // false: bilgisayar eski
  int? _cursorAway; // imlecin durduğu öbür ekran
  Timer? _ownMove; // bu telefonun hareketi sürerken bilgisayardan dönen yer gecikmelidir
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
  static const _modifierCodes = {
    'ControlLeft',
    'ControlRight',
    'ShiftLeft',
    'ShiftRight',
    'AltLeft',
    'AltRight',
  };
  // Tam ekran geçişinde görüntü (ve odağı) yeniden kurulmadan taşınsın.
  final _videoKey = GlobalKey();

  ScreenSessionNotifier get _n =>
      ref.read(screenSessionProvider(widget.deviceId).notifier);

  /// Misafir yalnız izler (ADR-0097); karşı cihaz da girişini işlemez.
  bool get _viewOnly =>
      ref.read(capabilitiesProvider(widget.deviceId)).value?.guest == true;

  void _send(InputEvent e) {
    if (!_viewOnly) _n.send(e);
  }

  bool get _android =>
      ref.read(agentSessionProvider(widget.deviceId)).value?.info.platform ==
      'android';
  void _sendAll(List<InputEvent> es) => es.forEach(_send);

  // --- yakınlaştırma ---

  bool get _canZoom => _shell == null && !_android;

  TouchToPcMapper _newTouch(TouchMode mode, Offset cursor) => TouchToPcMapper(
    mode: mode,
    cursor: cursor,
    onPinch: _shell != null ? null : (f, from, to) => _zoom.pinch(f, from, to),
  );

  void _mapViewport() {
    for (final m in [_touch, _pointer, _touchAndroid]) {
      m.setViewport(_area, _videoSize, shown: _zoom.rect);
    }
  }

  void _onZoom() {
    _mapViewport();
    _watchCursor();
  }

  /// İmlecin yerini yalnız görüntü onu izlerken ister.
  void _watchCursor() {
    final live =
        ref.read(screenSessionProvider(widget.deviceId)).phase ==
        ScreenPhase.live;
    if (!live) {
      // Yeni yayında yeniden istenir.
      _cursorOn = false;
      return;
    }
    final want = _canZoom && _cursorKnown && _zoom.zoomed && _zoom.follow;
    if (want == _cursorOn) return;
    _cursorOn = want;
    if (!want && _cursorAway != null) setState(() => _cursorAway = null);
    unawaited(
      _session.watchCursor(want).then((known) {
        if (known || !want || !mounted) return;
        setState(() => _cursorKnown = _cursorOn = false);
        if (_viewOnly) _zoom.follow = false; // izlenecek imleç yok
      }),
    );
  }

  void _onPcCursor() {
    final c = _session.pcCursor.value;
    if (c == null || !mounted || !_cursorOn) return;
    final here =
        c.monitor == ref.read(screenSessionProvider(widget.deviceId)).monitor;
    final away = here ? null : c.monitor;
    if (away != _cursorAway) setState(() => _cursorAway = away);
    if (!here || (_ownMove?.isActive ?? false)) return;
    final p = Offset(c.x, c.y);
    _touch.cursor = p;
    _zoom.cursor(p);
  }

  void _holdPcCursor() {
    if (!_cursorOn || _viewOnly) return;
    _ownMove?.cancel();
    _ownMove = Timer(const Duration(milliseconds: 500), _onPcCursor);
  }

  /// Dokunmanın götürdüğü imleci izler. Doğrudan kipte tık bittikten biraz sonra kayar: çift
  /// tıklamanın ikincisi başka yere düşmesin.
  void _followTouch() {
    _followTimer?.cancel();
    if (_viewOnly || !_zoom.follow) return;
    if (_touch.mode == TouchMode.touchpad) {
      _zoom.cursor(_touch.cursor);
    } else if (_touch.idle) {
      _followTimer = Timer(const Duration(milliseconds: 500), () {
        if (_touch.idle) _zoom.cursor(_touch.cursor);
      });
    }
  }

  void _setFollow(bool v) {
    setState(() => _framing = false);
    v ? _zoom.startFollow(_touch.cursor) : _zoom.follow = false;
    if (_viewOnly) return;
    final pad = _touch.mode == TouchMode.touchpad;
    ref
        .read(appPrefsProvider.notifier)
        .changeQuietly(
          (p) => pad
              ? p.copyWith(zoomFollowPad: v)
              : p.copyWith(zoomFollowDirect: v),
        );
  }

  void _setFraming(bool v) {
    _sendAll(_touch.cancel());
    if (v) _zoom.fit();
    setState(() => _framing = v);
  }

  void _onFrame(Rect box) {
    if (!_zoom.frame(box)) return;
    _zoom.follow = false;
    setState(() => _framing = false);
  }

  void _onMapMoved() {
    if (!_zoom.follow) return;
    _zoom.follow = false;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(RcLocalizations.of(context).screenZoomFixedNow),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _zoom = ScreenZoom(
      follow: ref
          .read(appPrefsProvider)
          .zoomFollow(_viewOnly ? TouchMode.touchpad : _touch.mode),
    )..addListener(_onZoom);
    _session = _n;
    _session.pcCursor.addListener(_onPcCursor);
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
    // Pencere kapatıldı, uygulama saat yanında sürüyor: yayın görünmeden sürmez.
    if (ref.read(desktopTrayProvider) case final tray?) {
      _shellSubs.add(tray.hidden.listen((_) => _onBackground()));
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _n.start(
        monitor: widget.monitor,
        quality: widget.quality,
        hideIndicator: _hide,
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    // Bazı telefonlarda onay penceresi uygulamayı duraklatır; yayın ona rağmen sürer.
    if (s == AppLifecycleState.paused && !_approving) _onBackground();
  }

  bool _approving = false;

  void _onBackground() {
    _sendAll(_touch.cancel());
    _mods.releaseAll();
    unawaited(_n.stop(kStopPaused));
  }

  // --- klavye yakalama ---

  /// Görüntü canlı ve kontrol edilebilir mi (onaysız güvenli masaüstünde değil).
  bool _controllable(ScreenViewState s) =>
      s.phase == ScreenPhase.live && (!s.secure || s.approved);

  void _onVideoFocus() {
    if (!_videoFocus.hasFocus) unawaited(_stopCapture());
  }

  /// Üstte bir pencere var (parola, eşleştirme onayı): klavye onundur, karşıya tuş gitmez.
  bool get _covered =>
      _dialogOpen || !(ModalRoute.of(context)?.isCurrent ?? true);

  Future<void> _startCapture() async {
    final shell = _shell;
    if (shell == null || _android || _captured || _captureStarting) return;
    if (_covered ||
        _viewOnly ||
        !_controllable(ref.read(screenSessionProvider(widget.deviceId)))) {
      return;
    }
    // Buraya kadar basılı gönderilenler bırakılır; bundan sonrası kancadan gelir.
    _send(const InputReleaseAll());
    // Fiziksel olarak basılı duran değiştirici sürer: Ctrl+tık, yakalamayı başlatan tıkta da
    // Ctrl+tıktır. Bırakılması yerelde kalır ve Flutter'dan gider.
    for (final k in HardwareKeyboard.instance.physicalKeysPressed) {
      final code = w3cCode(k);
      if (code == null || !_modifierCodes.contains(code)) continue;
      _flutterKeys.add(code);
      _send(InputKey(code, true));
    }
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

  /// Masaüstünden Windows PC kontrolü (yakalama, PC düğmeleri).
  bool get _pc => _shell != null && !_android;

  void _toggleCapture() {
    if (_captured) {
      unawaited(_stopCapture());
    } else {
      _videoFocus.requestFocus();
      unawaited(_startCapture());
    }
  }

  /// Tam ekranda üst çubuk, imleç üst kenara gelince açılır, çubuğun altına inince kapanır.
  void _onHover(PointerHoverEvent e) {
    _sendAll(_pointer.move(e.localPosition));
    if (!_full || !_pc) return;
    final atTop = e.localPosition.dy <= 2;
    if (atTop != _menu) setState(() => _menu = atTop);
  }

  void _setFull(bool v) {
    setState(() {
      _full = v;
      _menu = false;
    });
    SystemChrome.setEnabledSystemUIMode(
      v ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
    if (_shell case final shell?) {
      unawaited(shell.setFullscreen(v));
      if (v && !_covered) {
        _videoFocus.requestFocus();
        unawaited(_startCapture());
      }
    }
  }

  /// Görüntü alanı değişir: süren dokunma bırakılır, yayın sürer.
  void _setSide(_Side v) {
    if (_side == v) return;
    _sendAll(_touch.cancel());
    setState(() => _side = v);
    if (v == _Side.none && _pc) _videoFocus.requestFocus();
  }

  void _toggleSide(_Side v) => _setSide(_side == v ? _Side.none : v);

  @override
  void dispose() {
    if (_full) SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _followTimer?.cancel();
    _ownMove?.cancel();
    _session.pcCursor.removeListener(_onPcCursor);
    _zoom.dispose();
    for (final s in _shellSubs) {
      unawaited(s.cancel());
    }
    _videoFocus.removeListener(_onVideoFocus);
    if (_captured || _captureStarting) unawaited(_shell?.stopCapture());
    if (_full) unawaited(_shell?.setFullscreen(false));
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
      _followTimer?.cancel();
      _fingers.add(e.pointer);
      _holdPcCursor();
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
      _holdPcCursor();
      _sendAll(_touch.move(e.pointer, e.localPosition, e.timeStamp));
      if (_viewOnly) {
        // Misafirin parmağı bilgisayara gitmez, büyütülmüş görüntüyü sürükler.
        if (_canZoom && _fingers.length == 1 && _zoom.zoomed) {
          _onMapMoved();
          _zoom.pan(e.localDelta);
        }
      } else if (_fingers.length == 1) {
        _followTouch();
      }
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
      _fingers.remove(e.pointer);
      _holdPcCursor();
      _sendAll(_touch.up(e.pointer, e.timeStamp));
      if (_touch.mode == TouchMode.direct) _followTouch();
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

  /// Dizüstü dokunmatik yüzeyi: parmak hareketi, tekerlek deltasının tersidir.
  void _onPanZoom(PointerPanZoomUpdateEvent e) {
    if (e.panDelta == Offset.zero) return;
    _captureKeys.beforePointer();
    _sendAll(_pointer.scroll(-e.panDelta));
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (_covered && e is! KeyUpEvent) return KeyEventResult.ignored;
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

  /// Görünümü kapatır. Üstünde başka pencere (eşleştirme onayı) varsa o açık kalır; yayınla
  /// ilgili parola penceresi ise görünümle birlikte kapanır.
  void _close(String? reason) {
    final nav = Navigator.of(context);
    if (_elevationRoute case final r? when r.isActive) nav.removeRoute(r);
    final route = ModalRoute.of(context);
    if (route == null || route.isCurrent) {
      nav.pop(reason);
    } else {
      nav.removeRoute(route, reason);
    }
  }

  // --- onay ---

  Future<void> _askElevation(ElevationMethod method) async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    // Pencereye yazılanlar (parola) karşı PC'ye gitmesin.
    await _stopCapture();
    if (!mounted) return;
    // Süre sınırı olan bilgisayarda yetki önce yönetici hesabıyla açılır, sonra yayına uygulanır.
    ElevationApi? api;
    PhoneApproval? approval;
    var parent = false;
    LimitNotice? notice;
    String? lockedBy;
    try {
      final a = ref.read(elevationProvider(widget.deviceId).notifier).api;
      if (await a?.status() case final st? when mounted) {
        if (st.accountRequired) {
          api = a;
          parent = st.parentPassword;
          notice = st.notice;
          lockedBy = st.lockedBy;
        }
        approval = PhoneApproval.of(
          ProviderScope.containerOf(context, listen: false),
          widget.deviceId,
          a!,
          st,
        );
        if (approval != null &&
            st.key == true &&
            await _approve(approval) &&
            mounted) {
          _dialogOpen = false;
          setState(() => _banner = null);
          return;
        }
      }
    } catch (_) {} // aşağıdaki pencere yine çalışır
    if (!mounted) return;
    final (ok, err) = await showElevationDialog(
      context,
      method: method,
      accountRequired: api != null,
      parentPassword: parent,
      notice: notice,
      lockedBy: lockedBy,
      hint: approval == null ? null : RcLocalizations.of(context).fingerOnce,
      elevate: (pw, account) async {
        await api?.begin(password: pw, account: account);
        await _n.elevate(password: api == null ? pw : null);
        if (pw != null) {
          try {
            await approval?.introduce(pw, account);
          } catch (_) {} // sonraki parolada yeniden denenir
        }
      },
      onRoute: (r) => _elevationRoute = r,
    );
    _elevationRoute = null;
    _dialogOpen = false;
    if (!mounted) return;
    if (!ok) _n.dismissElevation();
    setState(() => _banner = ok ? null : (err ?? ''));
  }

  /// Yetkiyi parmak iziyle açar ve yayına uygular. false: parola sorulmalı.
  Future<bool> _approve(PhoneApproval approval) async {
    _approving = true;
    try {
      if (!await approval.begin(RcLocalizations.of(context), null)) {
        return false;
      }
      await _n.elevate();
      return true;
    } finally {
      _approving = false;
      if (mounted &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) {
        _onBackground();
      }
    }
  }

  void _stop() {
    unawaited(_stopCapture());
    _sendAll(_touch.cancel());
    _mods.releaseAll();
    unawaited(_n.stop());
  }

  /// Android yan çubuğu: sistem eylemi ya da kilit; hata kısa bildirimle gösterilir.
  void _sideAction(
    Future<void> Function(AgentSession s) f, {
    String Function(RcLocalizations l10n, Object e) describe =
        describeActionError,
  }) {
    unawaited(() async {
      try {
        await f(await ref.read(agentSessionProvider(widget.deviceId).future));
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(describe(RcLocalizations.of(context), e))),
        );
      }
    }());
  }

  bool _recordStarting = false;

  /// Sonuç, görünüm kapandıktan sonra da (yayın kopsa bile) söylenir.
  Future<void> _toggleRecord(bool on) async {
    if (!on) return _n.stopRecording();
    if (_recordStarting) return;
    _recordStarting = true;
    final l10n = RcLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    void say(String text) =>
        messenger?.showSnackBar(SnackBar(content: Text(text)));
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    try {
      final r = await _n.startRecording(
        l10n.screenRecordFile(
          ref.read(pairedAgentProvider(widget.deviceId))?.displayName ?? '',
          '${now.year}-${two(now.month)}-${two(now.day)} '
          '${two(now.hour)}.${two(now.minute)}.${two(now.second)}',
        ),
      );
      if (r == null) return;
      say(l10n.screenRecordStarted);
      unawaited(
        r.done.then((res) {
          final files = res.files;
          if (files.isNotEmpty) {
            say(
              files.length == 1
                  ? l10n.screenRecordSaved(files.first)
                  : l10n.screenRecordSavedMany(files.length, files.first),
            );
          }
          if (res.error != null) {
            say(l10n.screenRecordFailed);
          } else if (files.isEmpty) {
            say(l10n.screenRecordEmpty);
          }
        }),
      );
    } catch (e) {
      say(switch (e) {
        RcRemoteException(reason: 'no_indicator') =>
          l10n.screenRecordNoIndicator,
        RcRemoteException(reason: 'unsupported') =>
          l10n.screenRecordUnsupported,
        _ => describeActionError(l10n, e),
      });
    } finally {
      _recordStarting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final st = ref.watch(screenSessionProvider(widget.deviceId));
    final android =
        ref.watch(agentSessionProvider(widget.deviceId)).value?.info.platform ==
        'android';
    // Bu cihazda Ekran kilitlendi: yayın sürmez.
    ref.listen(lockedFunctionsProvider, (_, locked) {
      if (locked.contains(LockFunction.screen)) unawaited(_n.stop('locked'));
    });
    ref.listen(screenSessionProvider(widget.deviceId), (prev, next) {
      if (prev != null && prev.monitor != next.monitor) {
        // İzlenen imlecin ekranına geçildiyse büyütme sürer.
        if (_cursorAway != next.monitor) _zoom.fit();
        _onPcCursor();
      }
      if (prev?.phase != next.phase) _watchCursor();
      if (!_controllable(next)) unawaited(_stopCapture());
      if (next.phase == ScreenPhase.live && _fullPending) {
        _fullPending = false;
        // Görüntü ağaca girdikten sonra: odak ve klavye yakalama onunla başlar.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_popped && !_full) _setFull(true);
        });
      }
      if (next.phase == ScreenPhase.stopped && !_popped) {
        _popped = true;
        _close(next.stopReason);
      }
      final need = next.elevation;
      if (need != null && prev?.elevation == null && !_autoShown) {
        _autoShown = true;
        unawaited(_askElevation(need.method));
      } else if (need != null && prev?.elevation == null) {
        setState(() => _banner ??= '');
      }
      if (prev != null &&
          prev.approved &&
          !next.approved &&
          prev.phase == ScreenPhase.live &&
          next.phase == ScreenPhase.live) {
        _autoShown = false; // yeniden gerekirse pencere kendiliğinden açılır
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(l10n.adminModeEndedStream)));
      }
      if (next.approved && !(prev?.approved ?? false)) {
        setState(() => _banner = null);
        if (_hide) {
          ScaffoldMessenger.maybeOf(
            context,
          )?.showSnackBar(SnackBar(content: Text(l10n.screenIndicatorHidden)));
        }
      }
    });
    final showStats = ref.watch(appPrefsProvider.select((p) => p.showStats));
    final method = st.elevation?.method ?? ElevationMethod.password;
    final pc = _shell != null && !android;
    final viewOnly =
        ref.watch(capabilitiesProvider(widget.deviceId)).value?.guest == true;
    final hasKeysBar = !android && !pc && !viewOnly;
    final keysBar = ref.watch(appPrefsProvider.select((p) => p.showKeysBar));
    ref.listen(appPrefsProvider.select((p) => p.showKeysBar), (_, shown) {
      // Çubuk gidince kilitli Ctrl/Alt/Shift/Win'i bırakacak yer kalmaz.
      if (!shown) _mods.releaseAll();
    });
    final caps = ref.watch(capabilitiesProvider(widget.deviceId)).value;
    final hasApps =
        !android &&
        caps != null &&
        [
          Cap.appLaunch,
          Cap.windowControl,
        ].any((c) => caps.of(c) == CapabilityState.available);
    final hasChat = caps?.of(Cap.messageChat) == CapabilityState.available;
    final showApps = _side == _Side.apps && hasApps;
    final showChat = _side == _Side.chat && hasChat;
    final hasCall = caps?.of(Cap.supportCall) == CapabilityState.available;
    final showCall = _side == _Side.call && hasCall;
    final showSide = showApps || showChat || showCall;
    final size = MediaQuery.sizeOf(context);
    final beside = pc || size.width > size.height;
    final topBar = ScreenTopBar(
      apps: showApps,
      onApps: hasApps ? () => _toggleSide(_Side.apps) : null,
      chat: showChat,
      unread: hasChat ? ref.watch(unreadProvider(widget.deviceId)) : 0,
      onChat: hasChat ? () => _toggleSide(_Side.chat) : null,
      call: showCall,
      onCall: hasCall ? () => _toggleSide(_Side.call) : null,
      pc: pc,
      viewOnly: viewOnly,
      captured: _captured,
      onCapture: _toggleCapture,
      onLock: () => _sideAction((s) => s.lock()),
      onSas: () =>
          _sideAction((s) => s.screenSendSas(), describe: describeSasError),
      st: st,
      monitors: widget.monitors,
      touchMode: _touch.mode,
      showTouchMode: !android,
      onMode: (m) {
        _sendAll(
          _touch.cancel(),
        ); // süren sürükleme sol düğmeyi basılı bırakmasın
        setState(() {
          _touch = _newTouch(m, _touch.cursor);
          _framing = false;
        });
        _zoom.follow = ref.read(appPrefsProvider).zoomFollow(m);
        ref
            .read(appPrefsProvider.notifier)
            .changeQuietly((p) => p.copyWith(touchMode: m));
      },
      zoom: _zoomBar,
      onZoom: _shell != null || android
          ? null
          : () {
              _sendAll(_touch.cancel());
              setState(() {
                _zoomBar = !_zoomBar;
                _framing = false;
              });
            },
      onKeyboard: () {
        _kbFocus.requestFocus();
        SystemChannels.textInput.invokeMethod<void>('TextInput.show');
      },
      showStats: showStats,
      keysBar: hasKeysBar ? keysBar : null,
      onKeysBar: () => ref
          .read(appPrefsProvider.notifier)
          .changeQuietly((p) => p.copyWith(showKeysBar: !p.showKeysBar)),
      onRecord: caps?.of(Cap.screenRecord) == CapabilityState.available
          ? () => unawaited(_toggleRecord(st.recordingSince == null))
          : null,
      onMonitor: (m) => _n.configure(monitor: m),
      onQuality: (q) => _n.configure(quality: q),
      onStop: _stop,
      fullscreen: _full,
      onFullscreen: () => _setFull(!_full),
    );
    return PopScope(
      // Geri önce yan paneli, sonra tam ekranı kapatır; yayını sonraki geri kapatır.
      canPop: !_full && !showSide && !_framing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          if (_framing) {
            _setFraming(false);
          } else if (showSide) {
            _setSide(_Side.none);
          } else if (_full) {
            _setFull(false);
          }
        } else if (!_popped) {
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
                child: Flex(
                  direction: beside || !showSide
                      ? Axis.horizontal
                      : Axis.vertical,
                  children: [
                    Expanded(
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: _video(context, st, l10n, method),
                          ),
                          if (hasCall && !showCall)
                            Positioned.fill(
                              child: CallBox(
                                onOpen: () => _setSide(_Side.call),
                              ),
                            ),
                          // Görüntü yokken (güvenli masaüstü, kopma, hata) çubuk
                          // hep açık: tam ekrandan çıkış yolu kalsın.
                          if (_full && (_menu || (pc && !_controllable(st))))
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              child: topBar,
                            ),
                          if (_full && !pc)
                            Positioned(
                              top: _menu ? 52 : 4,
                              right: 4,
                              child: Row(
                                children: [
                                  if (st.recordingSince case final since?
                                      when !_menu)
                                    RecordingBadge(
                                      since: since,
                                      onStop: () =>
                                          unawaited(_toggleRecord(false)),
                                    ),
                                  _MenuButton(
                                    open: _menu,
                                    stats: _menu || !showStats
                                        ? null
                                        : st.stats,
                                    onTap: () => setState(() => _menu = !_menu),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (showSide)
                      // Dikte kalan yerin yarısı: ekran klavyesi açılınca da sığar.
                      Expanded(
                        flex: beside ? 0 : 1,
                        child: _SidePanel(
                          key: Key(switch (_side) {
                            _Side.apps => 'screenApps',
                            _Side.call => 'screenCall',
                            _ => 'screenChat',
                          }),
                          title: switch (_side) {
                            _Side.apps => l10n.sectionApps,
                            _Side.call => l10n.sectionCall,
                            _ => l10n.sectionMessages,
                          },
                          closeTooltip: switch (_side) {
                            _Side.apps => l10n.screenAppsHide,
                            _Side.call => l10n.callHidePanel,
                            _ => l10n.messagesHide,
                          },
                          width: beside ? min(360, size.width * .45) : null,
                          onClose: () => _setSide(_Side.none),
                          child: showApps
                              ? AppsPage(
                                  deviceId: widget.deviceId,
                                  caps: caps,
                                  dense: pc,
                                  padding: 12,
                                  offerScreen: false,
                                  // Dikte panel yer kaplar: seçince görüntü büyüsün.
                                  onOpened: beside
                                      ? null
                                      : () => _setSide(_Side.none),
                                )
                              : showCall
                              ? CallPage(
                                  deviceId: widget.deviceId,
                                  name:
                                      ref
                                          .watch(
                                            pairedAgentProvider(
                                              widget.deviceId,
                                            ),
                                          )
                                          ?.displayName ??
                                      '',
                                  video:
                                      caps!.of(Cap.supportVideo) !=
                                      CapabilityState.unsupported,
                                  add:
                                      caps.of(Cap.supportAdd) !=
                                      CapabilityState.unsupported,
                                )
                              : ChatView(
                                  chat: (device: widget.deviceId, client: null),
                                ),
                        ),
                      ),
                    if (android && !viewOnly)
                      AndroidSideBar(
                        onAction: (g) => _sideAction((s) => s.globalAction(g)),
                        onLock: () => _sideAction((s) => s.lock()),
                      ),
                  ],
                ),
              ),
              if (_zoomBar && _shell == null && !android)
                ZoomBar(
                  zoom: _zoom,
                  cursor: () => _touch.cursor,
                  framing: _framing,
                  onFraming: _setFraming,
                  onFollow: viewOnly && !_cursorKnown ? null : _setFollow,
                ),
              if (hasKeysBar && keysBar) SpecialKeysBar(mods: _mods),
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
    final android =
        ref.read(agentSessionProvider(widget.deviceId)).value?.info.platform ==
        'android';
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
              HelpLinkButton(
                helpForScreenError(st.error, android: android),
                color: Colors.white,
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                describeScreenError(l10n, st.error!),
                style: white,
                textAlign: TextAlign.center,
              ),
              if (st.error case RcRemoteException(
                reason: 'indicator_not_allowed',
              )) ...[
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () {
                    _hide = false;
                    unawaited(
                      _n.start(monitor: st.monitor, quality: st.quality),
                    );
                  },
                  child: Text(l10n.screenStartWithIndicator),
                ),
              ],
              HelpLinkButton(
                helpForScreenError(st.error, android: android),
                color: Colors.white,
              ),
            ],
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
    if (st.noVideo) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.screenNoVideo,
                style: white,
                textAlign: TextAlign.center,
              ),
              HelpLinkButton(helpForNoPicture(android), color: Colors.white),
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
        _area = c.biggest;
        _videoSize = video;
        _zoom.setViewport(_area, _videoSize);
        _mapViewport();
        final view = Focus(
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
              onPointerHover: _onHover,
              onPointerUp: _onUp,
              onPointerCancel: _onUp,
              onPointerSignal: _onSignal,
              onPointerPanZoomUpdate: _onPanZoom,
              child: ClipRect(
                child: ListenableBuilder(
                  listenable: _zoom,
                  builder: (_, child) =>
                      Transform(transform: _zoom.transform, child: child),
                  child: SizedBox.expand(child: peer.view()),
                ),
              ),
            ),
          ),
        );
        if (!_canZoom) return view;
        return Stack(
          children: [
            Positioned.fill(child: view),
            if (_cursorAway case final monitor?)
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Center(
                  child: CursorAwayNote(
                    screen: monitor + 1,
                    onGo: () => unawaited(_n.configure(monitor: monitor)),
                  ),
                ),
              ),
            if (_framing)
              Positioned.fill(child: ZoomFrame(onFrame: _onFrame))
            else
              Positioned(
                // Tam ekranda sağ üstte menü düğmesi durur.
                top: !_full
                    ? 10
                    : _menu
                    ? 108
                    : 60,
                right: 10,
                child: ZoomMap(zoom: _zoom, video: video, onMoved: _onMapMoved),
              ),
          ],
        );
      },
    );
  }
}

/// Canlı ekranın yanında açık olan panel.
enum _Side { none, apps, chat, call }

class _SidePanel extends StatelessWidget {
  const _SidePanel({
    super.key,
    required this.title,
    required this.closeTooltip,
    required this.width,
    required this.onClose,
    required this.child,
  });
  final String title;
  final String closeTooltip;
  final double? width;
  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: closeTooltip,
                  icon: const Icon(Icons.close),
                  onPressed: onClose,
                ),
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    ),
  );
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
