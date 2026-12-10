import 'package:material_ui/material_ui.dart';

/// Uygulamaların ortak teması (Material 3). Tohum renk tek yerden değişir.
ThemeData buildRcTheme(Brightness brightness) => ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF1E6FD9),
        brightness: brightness,
      ),
    );
