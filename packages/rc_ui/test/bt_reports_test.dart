import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Tanımı baştan ayrıştırır: rapor kimliği → (giriş, çıkış) bit sayısı.
Map<int, (int, int)> parseDescriptor(Uint8List d) {
  final out = <int, (int, int)>{};
  var (id, size, count, depth) = (0, 0, 0, 0);
  for (var i = 0; i < d.length;) {
    final p = d[i];
    final n = p & 3 == 3 ? 4 : p & 3;
    var v = 0;
    for (var k = 0; k < n; k++) {
      v |= d[i + 1 + k] << (8 * k);
    }
    final (a, b) = out[id] ?? (0, 0);
    switch (p & 0xFC) {
      case 0x84:
        id = v;
      case 0x74:
        size = v;
      case 0x94:
        count = v;
      case 0x80:
        out[id] = (a + size * count, b);
      case 0x90:
        out[id] = (a, b + size * count);
      case 0xA0:
        depth++;
      case 0xC0:
        depth--;
    }
    i += 1 + n;
  }
  expect(depth, 0);
  return out;
}

/// Gelen raporları toplar.
class Pc {
  final sent = <(int, List<int>)>[];
  var result = true;

  Future<bool> send(int id, Uint8List d) async {
    sent.add((id, d.toList()));
    return result;
  }

  List<List<int>> of(int id) => [
    for (final (i, d) in sent)
      if (i == id) d,
  ];
}

void main() {
  test('tanımdaki rapor boyları gönderilenle aynı', () {
    final p = parseDescriptor(hidDescriptor);
    expect(p.keys, HidId.all);
    for (final id in HidId.all) {
      expect(p[id]!.$1, hidIdle[id]!.length * 8, reason: 'rapor $id');
    }
    expect(p[HidId.keyboard]!.$2, 8);
  });

  test('klavye en çok 6 tuş taşır', () {
    expect(keyboardReport(3, [4, 5, 6, 7, 8, 9, 10]), [3, 0, 4, 5, 6, 7, 8, 9]);
  });

  test('fare: işaret, bölünme, yatay tekerlek', () {
    expect(const MouseReport(buttons: 1, dx: -2, dy: 300).encode(), [
      [1, 0xFE, 0xFF, 0x2C, 0x01, 0, 0],
    ]);
    final big = const MouseReport(dx: 40000, wheel: -130, pan: 1).encode();
    expect(big, [
      [0, 0xFF, 0x7F, 0, 0, 0x81, 1],
      [0, 0x41, 0x1C, 0, 0, 0xFD, 0],
    ]);
  });

  test('kol: eksen uçları, yön tuşları, düğme sırası, boşta', () {
    expect(hidIdle[HidId.pad], [0, 0, 8, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
    final r = padHidReport(
      const PadReport(lx: 32767, ly: 32767, rx: -32768, ry: -32768, lt: 255),
    );
    expect(r.sublist(3), [
      0xFF, 0x7F, 0x01, 0x80, // sağ, yukarı (HID'de eksi)
      0x01, 0x80, 0xFF, 0x7F, // sol, aşağı
      255, 0,
    ]);
    int hat(List<PadButton> b) =>
        padHidReport(PadReport(buttons: b.fold(0, (a, x) => a | x.bit)))[2];
    expect(
      [
        [PadButton.up],
        [PadButton.up, PadButton.right],
        [PadButton.right],
        [PadButton.down, PadButton.right],
        [PadButton.down],
        [PadButton.down, PadButton.left],
        [PadButton.left],
        [PadButton.up, PadButton.left],
        [PadButton.up, PadButton.down],
      ].map(hat),
      [0, 1, 2, 3, 4, 5, 6, 7, 8],
    );
    expect(padHidReport(PadReport(buttons: PadButton.a.bit)).first, 1);
    expect(padHidReport(PadReport(buttons: PadButton.start.bit)).first, 0x80);
    expect(padHidReport(PadReport(buttons: PadButton.guide.bit))[1], 4);
  });

  group('düzenler', () {
    KeyStroke one(BtKeyLayout l, String c) => strokesFor(l, c)!.single;

    test('Türkçe Q harf ve işaretleri', () {
      const q = BtKeyLayout.turkishQ;
      for (final (c, usage, mods) in [
        ('ı', 0x0C, 0),
        ('I', 0x0C, HidMod.shift),
        ('i', 0x34, 0),
        ('İ', 0x34, HidMod.shift),
        ('ğ', 0x2F, 0),
        ('ü', 0x30, 0),
        ('ş', 0x33, 0),
        ('ö', 0x36, 0),
        ('ç', 0x37, 0),
        ('Ç', 0x37, HidMod.shift),
        ('@', 0x14, HidMod.altGr),
        ('€', 0x08, HidMod.altGr),
        ('₺', 0x17, HidMod.altGr),
        ('#', 0x20, HidMod.altGr),
        ('/', 0x24, HidMod.shift),
        ('?', 0x2D, HidMod.shift),
        (r'\', 0x2D, HidMod.altGr),
        ('"', 0x35, 0),
        ('.', 0x38, 0),
        (':', 0x38, HidMod.shift),
        (',', 0x31, 0),
      ]) {
        final s = one(q, c);
        expect((s.usage, s.mods), (usage, mods), reason: c);
      }
      expect(strokesFor(q, '~')!.map((s) => s.usage), [0x30, 0x2C]);
      expect(strokesFor(q, 'â')!.map((s) => s.usage), [0x20, 0x04]);
    });

    test('ASCII iki düzende de tam; aynı tuşa iki karakter düşmez', () {
      for (final l in BtKeyLayout.values) {
        final seen = <String, String>{};
        for (var c = 0x20; c < 0x7F; c++) {
          final ch = String.fromCharCode(c);
          final s = strokesFor(l, ch);
          expect(s, isNotNull, reason: '$l "$ch"');
          final old = seen['$s'];
          expect(old, isNull, reason: '$l "$ch" ile "$old"');
          seen['$s'] = ch;
        }
      }
    });

    test('olmayan karakter', () {
      expect(strokesFor(BtKeyLayout.turkishQ, '😀'), isNull);
      expect(strokesFor(BtKeyLayout.usEnglish, 'ğ'), isNull);
    });
  });

  group('gönderici', () {
    void run(
      String name,
      Future<void> Function(WidgetTester t, Pc pc, BtSender s) body,
    ) => testWidgets(name, (t) async {
      final pc = Pc();
      final s = BtSender(pc.send, onStuck: () => pc.sent.add((0, const [])));
      s.open = true;
      await body(t, pc, s);
      await t.pump(const Duration(seconds: 1));
    });

    run('metin: bas ve bırak; olmayan karakter söylenir', (t, pc, s) async {
      expect(s.type(BtKeyLayout.turkishQ, 'aa😀İ'), {'😀'});
      await t.pump(const Duration(seconds: 1));
      const up = [0, 0, 0, 0, 0, 0, 0, 0];
      expect(pc.of(HidId.keyboard), [
        [0, 0, 4, 0, 0, 0, 0, 0],
        up,
        [0, 0, 4, 0, 0, 0, 0, 0],
        up,
        [2, 0, 0x34, 0, 0, 0, 0, 0],
        up,
      ]);
    });

    run('Caps Lock açıkken harfte Shift tersine döner, işarette dönmez', (
      t,
      pc,
      s,
    ) async {
      s.capsLock = true;
      s.type(BtKeyLayout.turkishQ, 'aA!');
      await t.pump(const Duration(seconds: 1));
      expect(
        [
          for (final r in pc.of(HidId.keyboard))
            if (r[2] != 0) r[0],
        ],
        [2, 0, 2],
      );
    });

    run('değiştirici basılıyken tuş; bırakma', (t, pc, s) async {
      s
        ..key('ControlLeft', true)
        ..key('KeyC', true)
        ..key('KeyC', false)
        ..key('ControlLeft', false)
        ..key('Bilinmeyen', true);
      await t.pump(const Duration(seconds: 1));
      expect(pc.of(HidId.keyboard).map((r) => (r[0], r[2])), [
        (1, 0),
        (1, 6),
        (1, 0),
        (0, 0),
      ]);
    });

    run('bekleyen hareketler birleşir, düğme değişimi atlanmaz', (
      t,
      pc,
      s,
    ) async {
      s
        ..move(1, 0)
        ..move(2, 0)
        ..move(3, 0)
        ..button(PcButton.left, true)
        ..button(PcButton.left, false)
        ..move(4, 0);
      await t.pump(const Duration(seconds: 1));
      expect(pc.of(HidId.mouse).map((r) => (r[0], r[1])), [
        (0, 1),
        (0, 5),
        (1, 0),
        (0, 4),
      ]);
    });

    run('kol: son durum gider, kısa basış atlanmaz', (t, pc, s) async {
      s
        ..pad(const PadReport(lx: 1))
        ..pad(const PadReport(lx: 2))
        ..pad(const PadReport(lx: 3))
        ..pad(PadReport(lx: 3, buttons: PadButton.a.bit))
        ..pad(const PadReport(lx: 3));
      await t.pump(const Duration(seconds: 1));
      expect(pc.of(HidId.pad).map((r) => (r[0], r[3])), [
        (0, 1),
        (0, 3),
        (1, 3),
        (0, 3),
      ]);
    });

    run('bırakma bekleyen metni atar ve üç boş rapor yollar', (t, pc, s) async {
      s.type(BtKeyLayout.turkishQ, 'a' * 100);
      await t.pump(const Duration(milliseconds: 25));
      pc.sent.clear();
      s.releaseAll();
      await t.pump(const Duration(seconds: 1));
      expect(pc.sent.length, lessThanOrEqualTo(4));
      final last = pc.sent.sublist(pc.sent.length - 3);
      expect(last.map((r) => r.$1), HidId.all);
      expect(last.map((r) => r.$2), hidIdle.values);
    });

    run('rapor gitmezse bağlantı kesilmesi istenir; kapalıyken gönderilmez', (
      t,
      pc,
      s,
    ) async {
      pc.result = false;
      s.key('KeyA', true);
      await t.pump(const Duration(seconds: 1));
      expect(pc.of(HidId.keyboard), hasLength(3));
      expect(pc.of(0), hasLength(1));
      s.open = false;
      pc.sent.clear();
      s.type(BtKeyLayout.turkishQ, 'abc');
      await t.pump(const Duration(seconds: 1));
      expect(pc.sent, isEmpty);
    });

    run('kopunca sıra yeni bağlantıya taşınmaz', (t, pc, s) async {
      s
        ..key('ShiftLeft', true)
        ..type(BtKeyLayout.turkishQ, 'aaaa');
      await t.pump(const Duration(milliseconds: 5));
      s.open = false;
      s.open = true;
      pc.sent.clear();
      s.type(BtKeyLayout.turkishQ, 'b');
      await t.pump(const Duration(seconds: 1));
      expect(pc.of(HidId.keyboard).map((r) => (r[0], r[2])), [(0, 5), (0, 0)]);
    });
  });

  group('dokunmatik yüzey', () {
    late _Mouse m;
    late BtTouchpad p;
    const ms = Duration(milliseconds: 1);
    setUp(() => p = BtTouchpad(m = _Mouse()));

    test('dokunma sol tık, iki parmak sağ tık, uzun dokunma hiçbiri', () {
      p.down(1, Offset.zero, Duration.zero);
      p.up(1, ms * 100);
      p.down(1, Offset.zero, ms * 1000);
      p.down(2, const Offset(50, 0), ms * 1010);
      p.up(1, ms * 1100);
      p.up(2, ms * 1110);
      p.down(1, Offset.zero, ms * 2000);
      p.up(1, ms * 2500);
      expect(m.log, ['left+', 'left-', 'right+', 'right-']);
    });

    test('hareket hızla çarpılır, kesirler birikir', () {
      p.down(1, Offset.zero, Duration.zero);
      p.move(1, const Offset(5, 0));
      expect(m.log, isEmpty);
      for (var i = 1; i <= 20; i++) {
        p.move(1, Offset(i.toDouble(), 0));
      }
      expect(m.dx, 32); // 20 × 1,6
    });

    test('iki parmakla kaydırma', () {
      p.down(1, Offset.zero, Duration.zero);
      p.down(2, const Offset(40, 0), Duration.zero);
      p.move(1, const Offset(0, 48));
      p.move(2, const Offset(40, 48));
      expect(m.log, ['w1,0', 'w1,0']);
    });

    test('dokun ve sürükle; iptalde bırakır', () {
      p.down(1, Offset.zero, Duration.zero);
      p.up(1, ms * 50);
      p.down(1, Offset.zero, ms * 150);
      p.move(1, const Offset(20, 0));
      p.cancel();
      expect(m.log, ['left+', 'left-', 'left+', 'm', 'left-']);
      p.move(1, const Offset(90, 0));
      expect(m.log, hasLength(5));
    });
  });
}

class _Mouse implements BtMouse {
  final log = <String>[];
  var dx = 0;
  @override
  void button(PcButton b, bool down) => log.add('${b.name}${down ? '+' : '-'}');
  @override
  void move(int x, int y) {
    dx += x;
    log.add('m');
  }

  @override
  void wheel(int wheel, int pan) => log.add('w$wheel,$pan');
}
