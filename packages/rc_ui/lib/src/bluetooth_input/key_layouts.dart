import 'hid_reports.dart';

/// Bilgisayarda seçili klavye düzeni: HID tuş gönderir, harfi bilgisayar belirler (ADR-0041 §4).
enum BtKeyLayout { turkishQ, usEnglish }

/// Bir tuş basımı. [letter]: Caps Lock'tan etkilenir.
class KeyStroke {
  const KeyStroke(this.usage, {this.mods = 0, this.letter = false});
  final int usage, mods;
  final bool letter;

  @override
  bool operator ==(Object other) =>
      other is KeyStroke &&
      other.usage == usage &&
      other.mods == mods &&
      other.letter == letter;

  @override
  int get hashCode => Object.hash(usage, mods, letter);

  @override
  String toString() => 'KeyStroke(0x${usage.toRadixString(16)}, $mods)';
}

/// Karakterin tuşları (ölü tuşta iki basım); düzende yoksa null.
List<KeyStroke>? strokesFor(BtKeyLayout l, String char) => _tables[l]![char];

const _space = KeyStroke(0x2C);

final _tables = {
  BtKeyLayout.turkishQ: _turkishQ(),
  BtKeyLayout.usEnglish: _usEnglish(),
};

int _letter(String c) => 0x04 + c.codeUnitAt(0) - 0x61;

Map<String, List<KeyStroke>> _common(String letters) => {
  ' ': const [_space],
  '\n': const [KeyStroke(0x28)],
  '\t': const [KeyStroke(0x2B)],
  for (final c in letters.split('')) ...{
    c: [KeyStroke(_letter(c), letter: true)],
    c.toUpperCase(): [KeyStroke(_letter(c), mods: HidMod.shift, letter: true)],
  },
};

/// Tuşlar: kod → yalın, Shift, AltGr karakteri (yoksa boşluk).
void _keys(Map<String, List<KeyStroke>> t, Map<int, String> keys) {
  for (final MapEntry(key: usage, value: chars) in keys.entries) {
    for (final (i, mods) in const [0, HidMod.shift, HidMod.altGr].indexed) {
      if (i >= chars.length || chars[i] == ' ') continue;
      t[chars[i]] = [KeyStroke(usage, mods: mods)];
    }
  }
}

Map<String, List<KeyStroke>> _usEnglish() {
  final t = _common('abcdefghijklmnopqrstuvwxyz');
  _keys(t, const {
    0x1E: '1!',
    0x1F: '2@',
    0x20: '3#',
    0x21: r'4$',
    0x22: '5%',
    0x23: '6^',
    0x24: '7&',
    0x25: '8*',
    0x26: '9(',
    0x27: '0)',
    0x2D: '-_',
    0x2E: '=+',
    0x2F: '[{',
    0x30: ']}',
    0x31: r'\|',
    0x33: ';:',
    0x34: '\'"',
    0x35: '`~',
    0x36: ',<',
    0x37: '.>',
    0x38: '/?',
  });
  return t;
}

Map<String, List<KeyStroke>> _turkishQ() {
  // "i" ayrı tuştadır; İngilizcedeki "i" tuşu "ı" yazar.
  final t = _common('abcdefghjklmnopqrstuvwxyz');
  for (final (usage, low, high) in const [
    (0x0C, 'ı', 'I'),
    (0x34, 'i', 'İ'),
    (0x2F, 'ğ', 'Ğ'),
    (0x30, 'ü', 'Ü'),
    (0x33, 'ş', 'Ş'),
    (0x36, 'ö', 'Ö'),
    (0x37, 'ç', 'Ç'),
  ]) {
    t[low] = [KeyStroke(usage, letter: true)];
    t[high] = [KeyStroke(usage, mods: HidMod.shift, letter: true)];
  }
  _keys(t, const {
    0x35: '"é<',
    0x1E: '1!>',
    0x1F: "2'£",
    0x20: '3 #',
    0x21: r'4+$',
    0x22: '5%½',
    0x23: '6&',
    0x24: '7/{',
    0x25: '8([',
    0x26: '9)]',
    0x27: '0=}',
    0x2D: r'*?\',
    0x2E: '-_|',
    0x31: ',;',
    0x38: '.:',
    0x14: '  @', // Q
    0x08: '  €', // E
    0x17: '  ₺', // T
  });
  // Ölü tuşlar: ardından boşluk işaretin kendisini, sesli harf şapkalısını yazar.
  const hat = KeyStroke(0x20, mods: HidMod.shift);
  for (final (char, dead) in const [
    ('^', hat),
    ('¨', KeyStroke(0x2F, mods: HidMod.altGr)),
    ('~', KeyStroke(0x30, mods: HidMod.altGr)),
    ('´', KeyStroke(0x33, mods: HidMod.altGr)),
    ('`', KeyStroke(0x31, mods: HidMod.altGr)),
  ]) {
    t[char] = [dead, _space];
  }
  for (final (char, base) in const [
    ('â', 'a'),
    ('Â', 'A'),
    ('î', 'i'),
    ('Î', 'I'),
    ('û', 'u'),
    ('Û', 'U'),
    ('ê', 'e'),
    ('ô', 'o'),
  ]) {
    t[char] = [hat, ...t[base]!];
  }
  return t;
}

/// W3C tuş kodu → HID tuşu. Değiştiriciler [kHidModifiers]'tadır.
final Map<String, int> kHidUsages = {
  for (var i = 0; i < 26; i++) 'Key${String.fromCharCode(0x41 + i)}': 0x04 + i,
  for (var i = 1; i <= 9; i++) 'Digit$i': 0x1D + i,
  'Digit0': 0x27,
  'Enter': 0x28,
  'Escape': 0x29,
  'Backspace': 0x2A,
  'Tab': 0x2B,
  'Space': 0x2C,
  'Minus': 0x2D,
  'Equal': 0x2E,
  'BracketLeft': 0x2F,
  'BracketRight': 0x30,
  'Backslash': 0x31,
  'Semicolon': 0x33,
  'Quote': 0x34,
  'Backquote': 0x35,
  'Comma': 0x36,
  'Period': 0x37,
  'Slash': 0x38,
  'CapsLock': 0x39,
  for (var i = 1; i <= 12; i++) 'F$i': 0x39 + i,
  'PrintScreen': 0x46,
  'Insert': 0x49,
  'Home': 0x4A,
  'PageUp': 0x4B,
  'Delete': 0x4C,
  'End': 0x4D,
  'PageDown': 0x4E,
  'ArrowRight': 0x4F,
  'ArrowLeft': 0x50,
  'ArrowDown': 0x51,
  'ArrowUp': 0x52,
  'ContextMenu': 0x65,
};

const Map<String, int> kHidModifiers = {
  'ControlLeft': HidMod.ctrl,
  'ShiftLeft': HidMod.shift,
  'AltLeft': HidMod.alt,
  'MetaLeft': HidMod.win,
  'AltRight': HidMod.altGr,
};
