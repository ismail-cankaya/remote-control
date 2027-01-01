import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/screen/screen_zoom.dart';

const ms = Duration(milliseconds: 1);

Matcher near(Offset o) => within(
  distance: 1e-6,
  from: o,
  distanceFunction: (Offset a, Offset b) => (a - b).distance,
);

void main() {
  // Dik telefon: 400×800 alanda 1600×900 video 400×225 görünür.
  ScreenZoom zoom({bool follow = false}) =>
      ScreenZoom(follow: follow)
        ..setViewport(const Size(400, 800), const Size(1600, 900));

  /// Ekrandaki noktanın videodaki yeri.
  Offset at(ScreenZoom z, Offset p) => Offset(
    (p.dx - z.rect.left) / z.rect.width,
    (p.dy - z.rect.top) / z.rect.height,
  );

  test('sığdırılmış görüntü ortadadır', () {
    final z = zoom();
    expect(z.rect, const Rect.fromLTWH(0, 287.5, 400, 225));
    expect(z.visible, const Rect.fromLTWH(0, 0, 1, 1));
    expect(z.zoomed, isFalse);
  });

  test('dönüşüm, sığdırılmış görüntüyü rect yerine taşır', () {
    final z = zoom()..pinch(3, const Offset(100, 380), const Offset(120, 400));
    Offset map(Offset p) => MatrixUtils.transformPoint(z.transform, p);
    expect(map(const Offset(0, 287.5)), near(z.rect.topLeft));
    expect(map(const Offset(400, 512.5)), near(z.rect.bottomRight));
  });

  test('doldur boşluk bırakmaz', () {
    final z = zoom()..fill(const Offset(.9, .5));
    expect(z.rect.height, closeTo(800, 1e-9));
    expect(z.rect.top, closeTo(0, 1e-9));
    expect(z.rect.right, greaterThanOrEqualTo(400));
    expect(z.visible.right, closeTo(1, 1e-9), reason: 'kenara dayandı');
  });

  test('iki parmağın arasındaki nokta parmaklarla kalır', () {
    final z = zoom()..fill(const Offset(.5, .5));
    final p = at(z, const Offset(150, 300));
    z.pinch(1.4, const Offset(150, 300), const Offset(170, 320));
    expect(at(z, const Offset(170, 320)), near(p));
  });

  test('1 ile 6 kat arasında, görüntünün dışı görünmez', () {
    final z = zoom()..pinch(100, Offset.zero, Offset.zero);
    expect(z.scale, 6);
    expect(z.atMax, isTrue);
    z.pan(const Offset(1e5, 1e5));
    expect(z.rect.left, closeTo(0, 1e-9));
    expect(z.rect.top, closeTo(0, 1e-9));
    z.pinch(.001, Offset.zero, Offset.zero);
    expect(z.scale, 1);
    expect(z.rect, const Rect.fromLTWH(0, 287.5, 400, 225));
  });

  test('çok geniş ekranda doldur 6 katı aşabilir', () {
    final z = ScreenZoom()
      ..setViewport(const Size(400, 800), const Size(5120, 1440))
      ..fill(const Offset(.5, .5));
    expect(z.scale, closeTo(z.fillScale, 1e-9));
    expect(z.scale, greaterThan(6));
  });

  test('çerçevelenen alan ortaya gelir ve sığar', () {
    final z = zoom();
    // Videonun sağ üst çeyreği.
    expect(z.frame(const Rect.fromLTWH(200, 287.5, 200, 112.5)), isTrue);
    expect(z.scale, closeTo(2, 1e-9));
    expect(z.visible.left, closeTo(.5, 1e-9));
    expect(z.visible.right, closeTo(1, 1e-9));
    expect(z.frame(const Rect.fromLTWH(10, 10, 5, 5)), isFalse);
    expect(
      zoom().frame(const Rect.fromLTWH(0, 0, 400, 200)),
      isFalse,
      reason: 'boşlukta',
    );
  });

  test('imleç kenara gelince görüntü kayar, ortadayken durur', () {
    final z = zoom(follow: true)..fill(const Offset(.5, .5));
    final before = z.visible;
    z.cursor(before.center + Offset(before.width * .2, 0));
    expect(z.visible, before);
    z.cursor(const Offset(.8, .5));
    expect(z.visible.contains(const Offset(.8, .5)), isTrue);
    expect(z.visible.left, greaterThan(before.left));

    z.follow = false;
    final fixed = z.visible;
    z.cursor(const Offset(.1, .5));
    expect(z.visible, fixed, reason: 'sabit alan');
  });

  test('izlemeye sığdırılmışken geçilince imlecin çevresi büyür', () {
    final z = zoom()..startFollow(const Offset(.7, .6));
    expect(z.scale, ScreenZoom.followScale);
    expect(z.visible.contains(const Offset(.7, .6)), isTrue);
  });

  test('telefon dönünce bakılan yer ve büyütme sürer', () {
    final z = zoom()..fill(const Offset(.3, .5));
    final s = z.scale;
    z.setViewport(const Size(800, 400), const Size(1600, 900));
    expect(z.scale, s);
    expect(z.visible.center.dx, closeTo(.3, 1e-9));
  });

  group('dokunma', () {
    late ScreenZoom z;
    late TouchToPcMapper m;
    void sync() => m.setViewport(
      const Size(400, 800),
      const Size(1600, 900),
      shown: z.rect,
    );

    void use(TouchMode mode) {
      z = zoom();
      m = TouchToPcMapper(mode: mode, onPinch: z.pinch);
      z.addListener(sync);
      sync();
    }

    List<Object?> js(List<InputEvent> es) => [for (final e in es) e.toJson()];

    test('büyütülmüşken dokunulan yer bilgisayarda doğru noktaya gider', () {
      use(TouchMode.direct);
      z.frame(const Rect.fromLTWH(200, 287.5, 200, 112.5));
      // Görünen bölüm videonun sağ yarısı: ortası 0,75.
      m.down(1, const Offset(200, 400), Duration.zero);
      final tap = m.up(1, ms * 50).first as InputMove;
      expect(tap.x, closeTo(.75, 1e-9));
      expect(tap.y, closeTo(z.visible.center.dy, 1e-9));
      expect(m.cursor, near(Offset(tap.x, tap.y)));
    });

    test('dokunurken görüntü kaysa da tık dokunulan yere gider', () {
      use(TouchMode.direct);
      z.fill(const Offset(.5, .5));
      final p = at(z, const Offset(200, 400));
      m.down(1, const Offset(200, 400), Duration.zero);
      z.centerAt(const Offset(.8, .5));
      final tap = m.up(1, ms * 50).first as InputMove;
      expect(Offset(tap.x, tap.y), near(p));
    });

    test('touchpad: büyütülünce imleç aynı oranda yavaşlar', () {
      use(TouchMode.touchpad);
      z.pinch(2, const Offset(200, 400), const Offset(200, 400));
      m.down(1, const Offset(100, 400), Duration.zero);
      m.move(1, const Offset(140, 400), ms * 10);
      // 40 px × 1,5 / (400 × 2)
      expect(m.cursor.dx, closeTo(.575, 1e-9));
    });

    test('parmaklar açılınca büyür, bilgisayara bir şey gitmez', () {
      for (final mode in TouchMode.values) {
        use(mode);
        m.down(1, const Offset(180, 400), Duration.zero);
        m.down(2, const Offset(220, 400), ms * 5);
        final out = <InputEvent>[];
        for (var i = 1; i <= 10; i++) {
          out
            ..addAll(m.move(1, Offset(180 - i * 6, 400), ms * (10 * i)))
            ..addAll(m.move(2, Offset(220 + i * 6, 400), ms * (10 * i)));
        }
        expect(z.scale, greaterThan(2), reason: mode.name);
        out
          ..addAll(m.up(1, ms * 120))
          ..addAll(m.move(2, const Offset(300, 420), ms * 130))
          ..addAll(m.up(2, ms * 140));
        expect(out, isEmpty, reason: mode.name);
      }
    });

    test('bir parmak dururken öteki uzaklaşınca da büyür', () {
      use(TouchMode.touchpad);
      m.down(1, const Offset(180, 400), Duration.zero);
      m.down(2, const Offset(220, 400), ms * 5);
      for (var i = 1; i <= 12; i++) {
        m.move(2, Offset(220 + i * 6, 400), ms * (10 * i));
      }
      expect(z.scale, greaterThan(1.2));
    });

    test('hızlı iki parmak kaydırma yakınlaştırma sayılmaz', () {
      use(TouchMode.touchpad);
      // Parmaklar alt alta; her karede 30 px, olaylar tek tek gelir.
      m.down(1, const Offset(200, 300), Duration.zero);
      m.down(2, const Offset(200, 360), ms * 5);
      final out = <InputEvent>[];
      for (var i = 1; i <= 4; i++) {
        out
          ..addAll(m.move(1, Offset(200, 300 + i * 30), ms * (10 * i)))
          ..addAll(m.move(2, Offset(200, 360 + i * 30), ms * (10 * i)));
      }
      expect(z.scale, 1);
      expect(js(out), [
        for (var i = 0; i < 5; i++) {'t': 'wheel', 'dx': 0, 'dy': 120},
      ]);
    });

    test('üçüncü parmak yakınlaştırmayı bitirir', () {
      use(TouchMode.touchpad);
      m.down(1, const Offset(180, 400), Duration.zero);
      m.down(2, const Offset(220, 400), ms * 5);
      for (var i = 1; i <= 6; i++) {
        m.move(2, Offset(220 + i * 10, 400), ms * (10 * i));
      }
      final s = z.scale;
      expect(s, greaterThan(1));
      m.down(3, const Offset(50, 50), ms * 80);
      expect(m.move(3, const Offset(50, 200), ms * 90), isEmpty);
      m.up(3, ms * 95);
      expect(m.move(2, const Offset(380, 400), ms * 100), isEmpty);
      expect(z.scale, s);
    });
  });
}
