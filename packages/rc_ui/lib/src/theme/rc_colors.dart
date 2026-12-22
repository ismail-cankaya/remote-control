import 'package:material_ui/material_ui.dart';

/// Uygulamanın anlamlı renkleri. Ekranlar renge yalnız buradan ([RcColors.of]) ya da
/// bundan türeyen `ColorScheme`'den ulaşır; sabit renk yazılmaz (ADR-0036 §5).
@immutable
class RcColors extends ThemeExtension<RcColors> {
  const RcColors({
    required this.ground,
    required this.surface,
    required this.raised,
    required this.ink,
    required this.muted,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.selected,
    required this.onSelected,
    required this.online,
    required this.danger,
    required this.dangerSurface,
    required this.hero,
    required this.onHero,
    required this.heroMuted,
    required this.heroButton,
    required this.onHeroButton,
  });

  /// Sayfa zemini.
  final Color ground;

  /// Kutu ve menü zemini.
  final Color surface;

  /// Kutu içindeki düğme ve ray zemini.
  final Color raised;

  /// Ana metin.
  final Color ink;

  /// İkincil metin.
  final Color muted;

  /// İnce çizgi ve kutu kenarı.
  final Color line;

  /// Vurgu (ana düğme, çubuk).
  final Color accent;
  final Color onAccent;

  /// Seçili satır ve ikincil düğme zemini.
  final Color selected;
  final Color onSelected;

  /// "Bağlı / ağda" noktası.
  final Color online;

  /// Tehlikeli eylem ve hata.
  final Color danger;
  final Color dangerSurface;

  /// Büyük Ekran kutusu ve görünüm çubuğu.
  final Color hero;
  final Color onHero;
  final Color heroMuted;
  final Color heroButton;
  final Color onHeroButton;

  static RcColors of(BuildContext context) =>
      Theme.of(context).extension<RcColors>()!;

  /// Anahtar → renk (`palettes.json` ile aynı adlar).
  Map<String, Color> toMap() => {
    'ground': ground,
    'surface': surface,
    'raised': raised,
    'ink': ink,
    'muted': muted,
    'line': line,
    'accent': accent,
    'onAccent': onAccent,
    'selected': selected,
    'onSelected': onSelected,
    'online': online,
    'danger': danger,
    'dangerSurface': dangerSurface,
    'hero': hero,
    'onHero': onHero,
    'heroMuted': heroMuted,
    'heroButton': heroButton,
    'onHeroButton': onHeroButton,
  };

  static RcColors _fromMap(Map<String, Color> m) => RcColors(
    ground: m['ground']!,
    surface: m['surface']!,
    raised: m['raised']!,
    ink: m['ink']!,
    muted: m['muted']!,
    line: m['line']!,
    accent: m['accent']!,
    onAccent: m['onAccent']!,
    selected: m['selected']!,
    onSelected: m['onSelected']!,
    online: m['online']!,
    danger: m['danger']!,
    dangerSurface: m['dangerSurface']!,
    hero: m['hero']!,
    onHero: m['onHero']!,
    heroMuted: m['heroMuted']!,
    heroButton: m['heroButton']!,
    onHeroButton: m['onHeroButton']!,
  );

  @override
  RcColors copyWith({
    Color? ground,
    Color? surface,
    Color? raised,
    Color? ink,
    Color? muted,
    Color? line,
    Color? accent,
    Color? onAccent,
    Color? selected,
    Color? onSelected,
    Color? online,
    Color? danger,
    Color? dangerSurface,
    Color? hero,
    Color? onHero,
    Color? heroMuted,
    Color? heroButton,
    Color? onHeroButton,
  }) => RcColors(
    ground: ground ?? this.ground,
    surface: surface ?? this.surface,
    raised: raised ?? this.raised,
    ink: ink ?? this.ink,
    muted: muted ?? this.muted,
    line: line ?? this.line,
    accent: accent ?? this.accent,
    onAccent: onAccent ?? this.onAccent,
    selected: selected ?? this.selected,
    onSelected: onSelected ?? this.onSelected,
    online: online ?? this.online,
    danger: danger ?? this.danger,
    dangerSurface: dangerSurface ?? this.dangerSurface,
    hero: hero ?? this.hero,
    onHero: onHero ?? this.onHero,
    heroMuted: heroMuted ?? this.heroMuted,
    heroButton: heroButton ?? this.heroButton,
    onHeroButton: onHeroButton ?? this.onHeroButton,
  );

  @override
  RcColors lerp(RcColors? other, double t) {
    if (other == null) return this;
    final b = other.toMap();
    return _fromMap({
      for (final MapEntry(:key, :value) in toMap().entries)
        key: Color.lerp(value, b[key], t)!,
    });
  }
}
