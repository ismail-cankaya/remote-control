import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

const area = Size(760, 360);

PadInput pad(PadProfile p, [PadLayout Function(PadLayout)? f]) {
  final l = PadLayout.preset(p);
  return PadInput(f?.call(l) ?? l)..resize(area);
}

/// Telefon yüzü kullanıcıya dönük ve dik; saat yönüne [roll], üst kenar ileri [pitch] derece.
GravitySample up({double roll = 0, double pitch = 0}) {
  final r = roll * pi / 180, p = pitch * pi / 180;
  return GravitySample(
    -9.8 * sin(r),
    9.8 * cos(r) * cos(p),
    9.8 * cos(r) * sin(p),
  );
}

void main() {
  group('dokunma', () {
    test('aynı anda çok parmak: çubuk ve iki düğme', () {
      final i = pad(PadProfile.general);
      final ls = i.rects[PadControl.ls]!;
      i
        ..down(1, ls.center)
        ..move(1, ls.centerRight)
        ..down(2, i.rects[PadControl.a]!.center)
        ..down(3, i.rects[PadControl.rt]!.center);
      expect(i.report.lx, 32767);
      expect(i.report.ly, 0);
      expect(i.report.buttons, PadButton.a.bit);
      expect(i.report.rt, 255);
      i.up(2);
      expect(i.report.buttons, 0);
      expect(i.report.lx, 32767);
      i
        ..up(1)
        ..up(3);
      expect(i.report, PadReport.neutral);
    });

    test('ölü bölge ve daire sınırı', () {
      final i = pad(PadProfile.general);
      final r = i.rects[PadControl.ls]!;
      i.down(1, r.center + const Offset(2, 0));
      expect(i.report, PadReport.neutral);
      // Köşeye çekmek çubuğu dairenin dışına çıkarmaz.
      i.move(1, r.center + const Offset(500, -500));
      final v = i.value(PadControl.ls);
      expect(v.distance, closeTo(1, 1e-9));
      expect(i.report.lx, closeTo(23170, 2));
      expect(i.report.ly, closeTo(23170, 2));
    });

    test('ikinci parmak aynı çubuğu zıplatmaz', () {
      final i = pad(PadProfile.general);
      final r = i.rects[PadControl.ls]!;
      i
        ..down(1, r.center)
        ..down(2, r.centerRight);
      expect(i.report.lx, 0);
    });

    test('yön tuşu sekiz yön', () {
      final i = pad(PadProfile.fight);
      final r = i.rects[PadControl.dpad]!;
      i.down(1, r.center + const Offset(40, -40));
      expect(i.report.buttons, PadButton.up.bit | PadButton.right.bit);
      i.move(1, r.center + const Offset(-60, 5));
      expect(i.report.buttons, PadButton.left.bit);
      i.move(1, r.center);
      expect(i.report.buttons, 0);
    });

    test('parmak düğmeden düğmeye kayar, boşlukta basılı kalır', () {
      final i = pad(PadProfile.fight);
      i
        ..down(1, i.rects[PadControl.a]!.center)
        ..move(1, i.rects[PadControl.b]!.center);
      expect(i.report.buttons, PadButton.b.bit);
      i.move(1, const Offset(380, 10));
      expect(i.report.buttons, PadButton.b.bit);
    });

    test('pedal kademeli; gaz kolu bırakınca yerinde kalır', () {
      final race = pad(PadProfile.race);
      final g = race.rects[PadControl.gas]!;
      race.down(1, g.center);
      expect(race.report.rt, closeTo(128, 1));
      race.move(1, g.topCenter);
      expect(race.report.rt, 255);
      race.up(1);
      expect(race.report.rt, 0);

      final fly = pad(PadProfile.flight);
      fly
        ..down(1, fly.rects[PadControl.throttle]!.center)
        ..up(1);
      expect(fly.report.rt, closeTo(128, 1));
      fly.releaseAll();
      expect(fly.report.rt, 0);
    });
  });

  group('eğme', () {
    test('sağa çevirince sol çubuk sağa; ölü bölge ve en büyük açı', () {
      final i = pad(PadProfile.race);
      i.motion(up(roll: 1));
      expect(i.report.lx, 0);
      i.motion(up(roll: 21));
      expect(i.report.lx, closeTo(32767 / 2, 2));
      i.motion(up(roll: -60));
      expect(i.report.lx, -32768);
      expect(i.report.ly, 0);
      // Telefon geriye yatıkken de aynı.
      i.motion(up(roll: 21, pitch: 50));
      expect(i.report.lx, closeTo(32767 / 2, 2));
    });

    test('ortala şu anki açıyı sıfır yapar', () {
      final i = pad(PadProfile.race);
      i.motion(up(roll: 10));
      expect(i.report.lx, greaterThan(0));
      i.down(1, i.rects[PadControl.center]!.center);
      expect(i.report, PadReport.neutral);
      i.motion(up(roll: -11));
      expect(i.report.lx, lessThan(-10000));
    });

    test('uçuş: ilk duruş sıfırdır, ileri itmek çubuğu yukarı iter', () {
      final i = pad(PadProfile.flight);
      i.motion(up(pitch: 40));
      expect(i.report, PadReport.neutral);
      i.motion(up(pitch: 56));
      expect(i.report.ly, closeTo(32767 / 2, 2));
      final inv = pad(PadProfile.flight, (l) => l.copyWith(invertY: true))
        ..motion(up(pitch: 40))
        ..motion(up(pitch: 56));
      expect(inv.report.ly, lessThan(0));
    });

    test('yalnız eğmeli profiller eğmeyi kullanır', () {
      final i = pad(PadProfile.general)..motion(up(roll: 30));
      expect(i.report, PadReport.neutral);
    });
  });

  group('jiroskop', () {
    test('yalnız LT basılıyken; dururken sıfır', () {
      final i = pad(PadProfile.shooter)..motion(up());
      i.motion(const GyroSample(0, -1, 0));
      expect(i.report.rx, 0);
      i.down(1, i.rects[PadControl.lt]!.center);
      expect(i.report.rx, greaterThan(6000));
      expect(i.report.ry, 0);
      i.motion(const GyroSample(0.02, 0.02, 0.02));
      expect(i.report.rx, 0);
      expect(i.report.ry, 0);
    });

    test('hep açık, hassasiyet, ters eksen, yukarı bakma', () {
      PadReport at(PadLayout Function(PadLayout) f) =>
          (pad(PadProfile.shooter, (l) => f(l.copyWith(gyroAlways: true)))
                ..motion(up())
                ..motion(const GyroSample(1, -1, 0)))
              .report;
      final n = at((l) => l);
      expect(n.rx, n.ry);
      expect(n.ry, greaterThan(0));
      final fast = at((l) => l.copyWith(gyroSensX: 2));
      expect(fast.rx, greaterThan(n.rx));
      expect(fast.ry, n.ry);
      expect(at((l) => l.copyWith(invertY: true)).ry, lessThan(0));
    });

    test('telefon yatık tutulurken sağa dönüş yine sağa', () {
      final i = pad(PadProfile.shooter, (l) => l.copyWith(gyroAlways: true))
        ..motion(up(pitch: 90))
        ..motion(const GyroSample(0, 0, -1));
      expect(i.report.rx, greaterThan(6000));
    });
  });

  test('algılayıcı ekran yönüne çevrilir', () {
    // Yatay (dönüş 1): cihazın sağı ekranın yukarısı.
    final a = parseMotion([0, 9.8, 0.0, 0.0, 1])!;
    expect((a.x, a.y), (0.0, 9.8));
    final b = parseMotion([0, -9.8, 0.0, 0.0, 3])!;
    expect((b.x, b.y), (0.0, 9.8));
    expect(parseMotion([1, 0, 0, 0, 0]), isA<GyroSample>());
    expect(parseMotion('bozuk'), isNull);
    expect(parseMotion([0, 'x', 0, 0, 0]), isNull);
  });
}
