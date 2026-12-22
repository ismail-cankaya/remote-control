import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

const sizes = [
  Size(600, 320),
  Size(640, 360),
  Size(760, 360),
  Size(914, 411),
  Size(1280, 752),
];

bool overlaps(Rect a, Rect b) {
  if (!a.overlaps(b)) return false;
  final round = PadLayout.isRound(a) && PadLayout.isRound(b);
  return !round || (a.center - b.center).distance < (a.width + b.width) / 2;
}

void main() {
  test('hazır düzenlerde parçalar çakışmaz, taşmaz, en az 44', () {
    for (final size in sizes) {
      // Üst ortadaki menü düğmesi.
      final menu = Rect.fromLTWH(size.width / 2 - 24, 0, 48, 48);
      for (final p in PadProfile.values) {
        for (final l in [
          PadLayout.preset(p),
          PadLayout.preset(p).withoutMotion(),
        ]) {
          final r = l.rects(size).entries.toList();
          for (var i = 0; i < r.length; i++) {
            final why = '${p.name} $size ${r[i].key.name}';
            expect(r[i].value.shortestSide, greaterThan(43.99));
            expect(
              (Offset.zero & size).expandToInclude(r[i].value),
              Offset.zero & size,
              reason: why,
            );
            expect(r[i].value.overlaps(menu), isFalse, reason: why);
            for (var k = i + 1; k < r.length; k++) {
              expect(
                overlaps(r[i].value, r[k].value),
                isFalse,
                reason: '$why - ${r[k].key.name}',
              );
            }
          }
        }
      }
    }
  });

  final mine = PadLayout.preset(PadProfile.race)
      .copyWith(id: 'k1', name: 'Ralli', opacity: .5, tiltMax: 25)
      .place(
        PadControl.a,
        const PadPlace(.74, .8, 64, 64).copyWith(x: .4, scale: 1.5),
      );

  test('kayıt geri okunur; tercihlerde saklanır', () {
    expect(PadLayout.tryParse(jsonDecode(jsonEncode(mine.toJson()))), mine);
    final p = const AppPrefs().copyWith(
      padLayouts: [mine],
      padLayoutId: 'k1',
      padVibration: false,
    );
    expect(AppPrefs.fromJson(jsonDecode(jsonEncode(p.toJson()))), p);
  });

  test('bozuk kayıt atlanır, bozuk parça hazır yerine döner', () {
    final j = jsonDecode(jsonEncode(mine.toJson())) as Map<String, Object?>;
    for (final bad in [
      null,
      'x',
      {...j, 'id': ''},
      {...j, 'name': 5},
      {...j, 'profile': 'yok'},
    ]) {
      expect(PadLayout.tryParse(bad), isNull);
    }
    final l = PadLayout.tryParse({
      ...j,
      'opacity': 99,
      'places': {
        'a': ['x'],
        'b': [9, -9, 50, false],
        'yok': 1,
      },
    })!;
    expect(l.opacity, 1);
    expect(l.places[PadControl.a], mine.reset().places[PadControl.a]);
    expect(l.places[PadControl.b]!.x, 1);
    expect(l.places[PadControl.b]!.scale, PadPlace.maxScale);
  });

  test('silinmiş düzen seçiliyse Genel', () {
    expect(padLayoutById('k1', [mine]), mine);
    expect(padLayoutById('race', []).profile, PadProfile.race);
    expect(padLayoutById('k1', []).profile, PadProfile.general);
  });

  group('düzenleyici', () {
    const area = Size(760, 360);
    test('taşıma ekran dışına çıkmaz ve geri alınır', () {
      final e = PadEditor(mine)..select(PadControl.y);
      final at = e.place;
      e.moveBy(const Offset(5000, -5000), area);
      final r = e.layout.rects(area)[PadControl.y]!;
      expect(r.right, closeTo(760, .001));
      expect(r.top, closeTo(0, .001));
      // Kenardan dönüş hemen başlar.
      e.moveBy(const Offset(-10, 0), area);
      expect(e.layout.rects(area)[PadControl.y]!.right, closeTo(750, .001));
      e
        ..undo()
        ..undo();
      expect(e.place, at);
      expect(e.canUndo, isFalse);
      expect(e.dirty, isFalse);
    });

    test('boyut, gizleme, ilk hâl', () {
      final e = PadEditor(mine)..select(PadControl.a);
      for (var i = 0; i < 20; i++) {
        e.resize(.1);
      }
      expect(e.place.scale, PadPlace.maxScale);
      e.toggleHidden();
      expect(e.layout.rects(area), isNot(contains(PadControl.a)));
      e.apply(e.layout.reset());
      expect(e.layout.places, PadLayout.preset(PadProfile.race).places);
      expect((e.layout.id, e.layout.name), ('k1', 'Ralli'));
    });

    test('sürükleme tek adımdır; yerinden oynamayan adım sayılmaz', () {
      final e = PadEditor(mine)..select(PadControl.a);
      e
        ..beginDrag()
        ..endDrag();
      expect(e.canUndo, isFalse);
      e
        ..beginDrag()
        ..moveBy(const Offset(5, 0), area, step: false)
        ..moveBy(const Offset(5, 0), area, step: false)
        ..endDrag()
        ..undo();
      expect(e.layout, mine);
    });
  });
}
