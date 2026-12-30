import 'dart:ui' show FlutterView;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Açıkken ekran yatay ([portrait] ise dik) ve tam ekrandır; kapanınca eski hâline döner.
class LandscapeScope extends StatefulWidget {
  const LandscapeScope({super.key, this.portrait = false, required this.child});
  final bool portrait;
  final Widget child;

  @override
  State<LandscapeScope> createState() => _LandscapeScopeState();
}

class _LandscapeScopeState extends State<LandscapeScope> {
  @override
  void initState() {
    super.initState();
    _PortraitRelease.cancel();
    SystemChrome.setPreferredOrientations(
      widget.portrait
          ? const [DeviceOrientation.portraitUp]
          : const [
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ],
    );
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  late FlutterView _view;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _view = View.of(context);
  }

  @override
  void dispose() {
    _PortraitRelease.start(_view);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Otomatik döndürme kapalıyken Samsung kilitli yönü ekranınkine eşitler: yön hemen telefona
/// bırakılırsa ekran yan kalır. Önce dik istenir, ekran dikleşince yön telefona bırakılır.
class _PortraitRelease with WidgetsBindingObserver {
  _PortraitRelease(this._view);
  final FlutterView _view;
  static _PortraitRelease? _pending;

  static void start(FlutterView view) {
    cancel();
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    final r = _pending = _PortraitRelease(view);
    WidgetsBinding.instance.addObserver(r);
    r.didChangeMetrics();
  }

  static void cancel() {
    final r = _pending;
    if (r != null) WidgetsBinding.instance.removeObserver(r);
    _pending = null;
  }

  @override
  void didChangeMetrics() {
    if (_view.physicalSize.width > _view.physicalSize.height) return;
    cancel();
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }
}
