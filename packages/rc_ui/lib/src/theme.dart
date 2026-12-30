import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme/rc_palettes.dart';
import 'widgets/motion.dart';

/// Kutu ve düğme köşeleri (tasarım §6).
const kBoxRadius = 20.0;
const kButtonRadius = 12.0;

/// Dokunma alanının en küçük kenarı; PC'deki sık listelerde [kDenseRow].
const kTouchTarget = 44.0;
const kDenseRow = 32.0;

/// Açılan menünün arkasındaki karartma.
const kMenuShade = Color(0x66000000);

/// Tam ekran videonun zemini ve düğmelerinin arkası.
const kVideoGround = Color(0xFF000000);
const kVideoShade = Color(0x99000000);

/// Uygulamaların ortak teması (Material 3). Bütün renkler [rcPalette]'ten gelir.
ThemeData buildRcTheme(
  Brightness brightness, [
  RcThemeId id = RcThemeId.classic,
]) {
  final c = rcPalette(id, brightness);
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.accent,
    onPrimary: c.onAccent,
    primaryContainer: c.selected,
    onPrimaryContainer: c.onSelected,
    secondary: c.accent,
    onSecondary: c.onAccent,
    secondaryContainer: c.selected,
    onSecondaryContainer: c.onSelected,
    tertiary: c.accent,
    onTertiary: c.onAccent,
    tertiaryContainer: c.raised,
    onTertiaryContainer: c.ink,
    error: c.danger,
    onError: c.dangerSurface,
    errorContainer: c.dangerSurface,
    onErrorContainer: c.danger,
    surface: c.surface,
    onSurface: c.ink,
    onSurfaceVariant: c.muted,
    surfaceTint: Colors.transparent,
    surfaceContainerLowest: c.ground,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surface,
    surfaceContainerHigh: c.surface,
    surfaceContainerHighest: c.raised,
    outline: c.muted,
    outlineVariant: c.line,
    inverseSurface: c.ink,
    onInverseSurface: c.ground,
    inversePrimary: c.selected,
  );
  final button = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(kButtonRadius),
  );
  final box = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(kBoxRadius),
    side: BorderSide(color: c.line),
  );
  const minSize = Size(kTouchTarget, kTouchTarget);
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.ground,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final p in TargetPlatform.values) p: const RcPageTransitions(),
      },
    ),
    // Klavye odağı: varsayılan %12 gri, kutu zeminlerinde seçilmiyor.
    focusColor: c.accent.withValues(alpha: 0.28),
    fontFamily: 'Manrope',
    package: 'rc_ui',
    extensions: [c],
  );
  final text = base.textTheme;
  return base.copyWith(
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      titleSmall: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    ),
    dividerTheme: DividerThemeData(color: c.line, space: 1, thickness: 1),
    cardTheme: CardThemeData(
      color: c.surface,
      elevation: 0,
      shape: box,
      clipBehavior: Clip.antiAlias,
    ),
    dialogTheme: DialogThemeData(backgroundColor: c.surface, shape: box),
    appBarTheme: AppBarTheme(
      backgroundColor: c.ground,
      foregroundColor: c.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: button, minimumSize: minSize),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: button,
        minimumSize: minSize,
        foregroundColor: c.ink,
        side: BorderSide(color: c.line),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: button,
        minimumSize: minSize,
        // Vurgu rengi yazı olarak her zeminde yeterli karşıtlık vermez.
        foregroundColor: c.onSelected,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: button,
        minimumSize: minSize,
        backgroundColor: c.raised,
        foregroundColor: c.ink,
        selectedBackgroundColor: c.accent,
        selectedForegroundColor: c.onAccent,
        side: BorderSide(color: c.line),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: c.muted,
      selectedColor: c.onSelected,
      selectedTileColor: c.selected,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surface,
      indicatorColor: c.selected,
    ),
    popupMenuTheme: PopupMenuThemeData(color: c.surface, shape: box),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: c.surface),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.accent,
      linearTrackColor: c.raised,
    ),
  );
}

var _licensesRegistered = false;

/// Gömülü yazı tipinin lisansını lisans sayfasına ekler (uygulamaların `main`'i çağırır).
void registerRcLicenses() {
  if (_licensesRegistered) return;
  _licensesRegistered = true;
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Manrope',
    ], await rootBundle.loadString('packages/rc_ui/fonts/OFL.txt'));
  });
}
