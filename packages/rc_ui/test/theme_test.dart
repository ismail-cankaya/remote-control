import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

double _lum(Color c) {
  double f(double v) =>
      v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
}

double contrast(Color a, Color b) {
  final x = _lum(a), y = _lum(b);
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final json = jsonDecode(
    File('../../docs/design/ui-redesign/palettes.json').readAsStringSync(),
  ) as Map<String, Object?>;

  test('paletler palettes.json ile birebir aynı', () {
    expect(json.keys, [for (final t in RcThemeId.values) t.name]);
    for (final t in RcThemeId.values) {
      for (final b in Brightness.values) {
        final want = (json[t.name]! as Map)[b.name] as Map;
        final got = rcPalette(t, b).toMap();
        expect(got.keys.toSet(), want.keys.toSet());
        for (final k in want.keys) {
          final hex = int.parse((want[k] as String).substring(1), radix: 16);
          expect(
            got[k]!.toARGB32(),
            0xFF000000 | hex,
            reason: '${t.name}/${b.name}/$k',
          );
        }
      }
    }
  });

  test("karanlık Klasik'in zemini siyahtır", () {
    expect(
      rcPalette(RcThemeId.classic, Brightness.dark).ground,
      const Color(0xFF000000),
    );
  });

  test('metin karşıtlığı on palette de en az 4,5:1', () {
    for (final t in RcThemeId.values) {
      for (final b in Brightness.values) {
        final c = rcPalette(t, b);
        for (final (name, fg, bg) in [
          ('ink/ground', c.ink, c.ground),
          ('ink/surface', c.ink, c.surface),
          ('ink/raised', c.ink, c.raised),
          ('muted/ground', c.muted, c.ground),
          ('muted/surface', c.muted, c.surface),
          ('onAccent/accent', c.onAccent, c.accent),
          ('onSelected/selected', c.onSelected, c.selected),
          ('danger/surface', c.danger, c.surface),
          ('danger/dangerSurface', c.danger, c.dangerSurface),
          ('onHero/hero', c.onHero, c.hero),
          ('heroMuted/hero', c.heroMuted, c.hero),
          ('onHeroButton/heroButton', c.onHeroButton, c.heroButton),
        ]) {
          expect(
            contrast(fg, bg),
            greaterThanOrEqualTo(4.5),
            reason: '${t.name}/${b.name} $name',
          );
        }
      }
    }
  });

  test('ThemeData paletten türer, yazı tipi gömülü Manrope', () {
    final t = buildRcTheme(Brightness.dark, RcThemeId.forest);
    final c = rcPalette(RcThemeId.forest, Brightness.dark);
    expect(t.useMaterial3, isTrue);
    expect(t.brightness, Brightness.dark);
    expect(t.scaffoldBackgroundColor, c.ground);
    expect(t.colorScheme.primary, c.accent);
    expect(t.colorScheme.error, c.danger);
    expect(t.textTheme.bodyMedium!.fontFamily, 'packages/rc_ui/Manrope');
    expect(t.extension<RcColors>(), c);
  });

  test('varsayılan tema Klasik', () {
    expect(
      buildRcTheme(Brightness.light).scaffoldBackgroundColor,
      rcPalette(RcThemeId.classic, Brightness.light).ground,
    );
  });

  test('Manrope lisansı lisans listesindedir', () async {
    registerRcLicenses();
    registerRcLicenses(); // iki kez eklenmez
    final all = await LicenseRegistry.licenses
        .where((l) => l.packages.contains('Manrope'))
        .toList();
    expect(all, hasLength(1));
    expect(
      all.single.paragraphs.map((p) => p.text).join(' '),
      contains('SIL Open Font License'),
    );
  });
}
