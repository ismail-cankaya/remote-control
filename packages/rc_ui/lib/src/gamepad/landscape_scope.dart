import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Açıkken ekran yatay ve tam ekrandır; kapanınca eski hâline döner.
class LandscapeScope extends StatefulWidget {
  const LandscapeScope({super.key, required this.child});
  final Widget child;

  @override
  State<LandscapeScope> createState() => _LandscapeScopeState();
}

class _LandscapeScopeState extends State<LandscapeScope> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    // Boş liste yönü "belirsiz" bırakır; otomatik döndürme kapalıyken bazı telefonlar (Samsung,
    // Android 16) yan kalır. Bu üçü yönü telefonun kendi ayarına bırakır.
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
