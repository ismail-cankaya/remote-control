import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// H.264 parametre kümesinden (SPS) okunan görüntü boyutu.
typedef VideoSize = ({int width, int height});

/// Annex-B baytlarını NAL birimlerine ayırır (başlangıç kodları atılır).
List<Uint8List> splitNals(Uint8List b) {
  final out = <Uint8List>[];
  var start = -1;
  void end(int at) {
    while (at > start && b[at - 1] == 0) {
      at--; // 4 baytlık başlangıç kodunun sıfırı ve dolgu
    }
    if (at > start) out.add(Uint8List.sublistView(b, start, at));
  }

  for (var i = 0; i + 2 < b.length; i++) {
    if (b[i] != 0 || b[i + 1] != 0 || b[i + 2] != 1) continue;
    if (start >= 0) end(i);
    start = i + 3;
    i += 2;
  }
  if (start >= 0) end(b.length);
  return out;
}

const _highProfiles = {100, 110, 122, 244, 44, 83, 86, 118, 128};

/// SPS'ten boyutu çözer; çözülemezse null.
VideoSize? parseSps(Uint8List sps) {
  // Öykünme önleme baytları (00 00 03) çıkarılır.
  final r = <int>[];
  for (var i = 1; i < sps.length; i++) {
    if (i > 2 && sps[i] == 3 && sps[i - 1] == 0 && sps[i - 2] == 0) {
      continue;
    }
    r.add(sps[i]);
  }
  try {
    final b = _Bits(r);
    final profile = b.u(8);
    b.u(16); // kısıtlar ve düzey
    b.ue();
    var chroma = 1;
    if (_highProfiles.contains(profile)) {
      chroma = b.ue();
      if (chroma == 3) b.u(1);
      b
        ..ue()
        ..ue()
        ..u(1);
      if (b.u(1) == 1) {
        for (var i = 0; i < (chroma == 3 ? 12 : 8); i++) {
          if (b.u(1) == 0) continue;
          var last = 8, next = 8;
          for (var j = 0; j < (i < 6 ? 16 : 64); j++) {
            if (next != 0) next = (last + b.se() + 256) % 256;
            if (next != 0) last = next;
          }
        }
      }
    }
    b.ue();
    final poc = b.ue();
    if (poc == 0) {
      b.ue();
    } else if (poc == 1) {
      b
        ..u(1)
        ..se()
        ..se();
      final n = b.ue();
      for (var i = 0; i < n; i++) {
        b.se();
      }
    }
    b
      ..ue()
      ..u(1);
    final w = (b.ue() + 1) * 16;
    final mapH = b.ue() + 1;
    final frameOnly = b.u(1);
    if (frameOnly == 0) b.u(1);
    b.u(1);
    var cropW = 0, cropH = 0;
    if (b.u(1) == 1) {
      final unitX = chroma == 1 || chroma == 2 ? 2 : 1;
      final unitY = (chroma == 1 ? 2 : 1) * (2 - frameOnly);
      cropW = (b.ue() + b.ue()) * unitX;
      cropH = (b.ue() + b.ue()) * unitY;
    }
    final h = mapH * 16 * (2 - frameOnly) - cropH;
    if (w - cropW <= 0 || h <= 0) return null;
    return (width: w - cropW, height: h);
  } on RangeError {
    return null;
  }
}

class _Bits {
  _Bits(this._b);
  final List<int> _b;
  var _i = 0;

  int u(int n) {
    var v = 0;
    for (var k = 0; k < n; k++) {
      v = v << 1 | (_b[_i >> 3] >> (7 - (_i & 7)) & 1);
      _i++;
    }
    return v;
  }

  int ue() {
    var zeros = 0;
    while (u(1) == 0) {
      if (++zeros > 32) throw RangeError('ue');
    }
    return (1 << zeros) - 1 + u(zeros);
  }

  int se() {
    final v = ue();
    return v.isOdd ? (v + 1) ~/ 2 : -(v ~/ 2);
  }
}

/// H.264 karelerini tek görüntü izli, sessiz bir MP4 dosyasına yazar (ADR-0096). Kareler
/// geldikçe diske gider; dizin (`moov`) [finish] ile sona yazılır, bu yüzden bitirilmeyen
/// dosya açılmaz. Zaman birimi milisaniyedir; kare aralığı değişebilir.
class Mp4Writer {
  Mp4Writer._(this._f, this._sps, this._pps, this.size);

  static const _ftyp = 32, _mdatHeader = 16;
  static const _perChunk = 30;
  static const _flushAt = 256 << 10;

  /// [sps] ve her [pps] başlangıç kodu olmadan verilir.
  static Future<Mp4Writer> create(
    File file,
    Uint8List sps,
    List<Uint8List> pps,
  ) async {
    final size = parseSps(sps);
    if (size == null) throw const FormatException('SPS çözülemedi');
    final f = await file.open(mode: FileMode.write);
    final w = Mp4Writer._(f, sps, pps, size);
    w._buf
      ..add(
        _box('ftyp', [
          ...ascii.encode('isom'),
          ..._u32(0x200),
          ...ascii.encode('isomiso2avc1mp41'),
        ]),
      )
      ..add([..._u32(1), ...ascii.encode('mdat'), ..._u64(0)]);
    return w;
  }

  final RandomAccessFile _f;
  final Uint8List _sps;
  final List<Uint8List> _pps;
  final VideoSize size;
  final _buf = BytesBuilder();
  final _sizes = <int>[];
  final _times = <int>[];
  final _keys = <int>[]; // 1'den başlayan kare numaraları
  final _chunks = <int>[]; // dosyadaki yerleri
  var _pos = _ftyp + _mdatHeader;

  int get frames => _sizes.length;

  /// Yazılan video baytları.
  int get bytes => _pos;

  /// Bir kareyi ekler; [nals] parametre kümesi içermez. [ms] artan zamandır.
  Future<void> add(List<Uint8List> nals, int ms, {required bool key}) async {
    if (_sizes.length % _perChunk == 0) _chunks.add(_pos);
    var n = 0;
    for (final x in nals) {
      _buf
        ..add(_u32(x.length))
        ..add(x);
      n += 4 + x.length;
    }
    _sizes.add(n);
    if (key) _keys.add(_sizes.length);
    _times.add(_times.isEmpty || ms > _times.last ? ms : _times.last + 1);
    _pos += n;
    if (_buf.length >= _flushAt) await _f.writeFrom(_buf.takeBytes());
  }

  /// Dizini yazar ve dosyayı kapatır. Son kare [endMs]'e kadar ekranda kalır.
  Future<void> finish(int endMs) async {
    try {
      await _f.writeFrom(_buf.takeBytes());
      await _f.writeFrom(_moov(endMs));
      await _f.setPosition(_ftyp + 8);
      await _f.writeFrom(_u64(_pos - _ftyp));
    } finally {
      await _f.close();
    }
  }

  /// Yazmadan kapatır (hata yolu).
  Future<void> abort() => _f.close();

  Uint8List _moov(int endMs) {
    final durations = [
      for (var i = 1; i < _times.length; i++) _times[i] - _times[i - 1],
      endMs > _times.last ? endMs - _times.last : 33,
    ];
    final total = _times.last - _times.first + durations.last;
    final stts = <int>[];
    var runs = 0;
    for (var i = 0; i < durations.length;) {
      var j = i;
      while (j < durations.length && durations[j] == durations[i]) {
        j++;
      }
      stts
        ..addAll(_u32(j - i))
        ..addAll(_u32(durations[i]));
      runs++;
      i = j;
    }
    final last = (_sizes.length - 1) % _perChunk + 1;
    final full = _chunks.length - (last == _perChunk ? 0 : 1);
    final stsc = [
      if (full > 0) ...[..._u32(1), ..._u32(_perChunk), ..._u32(1)],
      if (last != _perChunk) ...[..._u32(full + 1), ..._u32(last), ..._u32(1)],
    ];
    const matrix = [1 << 16, 0, 0, 0, 1 << 16, 0, 0, 0, 1 << 30];
    final m = [for (final v in matrix) ..._u32(v)];
    final high = _highProfiles.contains(_sps[1]);
    final avcC = _box('avcC', [
      1, _sps[1], _sps[2], _sps[3], 0xff, 0xe1, //
      ..._u16(_sps.length), ..._sps,
      _pps.length,
      for (final p in _pps) ...[..._u16(p.length), ...p],
      if (high) ...[0xfd, 0xf8, 0xf8, 0], // 4:2:0, 8 bit
    ]);
    final avc1 = _box('avc1', [
      0, 0, 0, 0, 0, 0, 0, 1, //
      ...List.filled(16, 0),
      ..._u16(size.width), ..._u16(size.height),
      ..._u32(0x480000), ..._u32(0x480000), ..._u32(0), ..._u16(1),
      ...List.filled(32, 0), ..._u16(24), 0xff, 0xff,
      ...avcC,
    ]);
    final stbl = _box('stbl', [
      ..._full('stsd', [..._u32(1), ...avc1]),
      ..._full('stts', [..._u32(runs), ...stts]),
      ..._full('stss', [
        ..._u32(_keys.length),
        for (final k in _keys) ..._u32(k),
      ]),
      ..._full('stsc', [..._u32(stsc.length ~/ 12), ...stsc]),
      ..._full('stsz', [
        ..._u32(0),
        ..._u32(_sizes.length),
        for (final s in _sizes) ..._u32(s),
      ]),
      ..._full('co64', [
        ..._u32(_chunks.length),
        for (final c in _chunks) ..._u64(c),
      ]),
    ]);
    final minf = _box('minf', [
      ..._full('vmhd', List.filled(8, 0), flags: 1),
      ..._box(
        'dinf',
        _full('dref', [..._u32(1), ..._full('url ', const [], flags: 1)]),
      ),
      ...stbl,
    ]);
    final mdia = _box('mdia', [
      ..._full('mdhd', [
        ..._u32(0), ..._u32(0), ..._u32(1000), ..._u32(total), //
        0x55, 0xc4, 0, 0, // dil: und
      ]),
      ..._full('hdlr', [
        ..._u32(0),
        ...ascii.encode('vide'),
        ...List.filled(12, 0),
        ...ascii.encode('Video'),
        0,
      ]),
      ...minf,
    ]);
    final tkhd = _full('tkhd', [
      ..._u32(0), ..._u32(0), ..._u32(1), ..._u32(0), ..._u32(total), //
      ...List.filled(16, 0),
      ...m,
      ..._u32(size.width << 16), ..._u32(size.height << 16),
    ], flags: 3);
    return _box('moov', [
      ..._full('mvhd', [
        ..._u32(0), ..._u32(0), ..._u32(1000), ..._u32(total), //
        ..._u32(1 << 16), 1, 0, ...List.filled(10, 0),
        ...m,
        ...List.filled(24, 0),
        ..._u32(2),
      ]),
      ..._box('trak', [...tkhd, ...mdia]),
    ]);
  }
}

List<int> _u16(int v) => [v >> 8 & 0xff, v & 0xff];
List<int> _u32(int v) => [..._u16(v >> 16), ..._u16(v)];
List<int> _u64(int v) => [..._u32(v >> 32), ..._u32(v)];

Uint8List _box(String type, List<int> body) => Uint8List.fromList([
  ..._u32(8 + body.length),
  ...ascii.encode(type),
  ...body,
]);

Uint8List _full(String type, List<int> body, {int flags = 0}) =>
    _box(type, [..._u32(flags), ...body]);

/// `record` kanalının mesajlarından tamamlanan kare.
typedef RecordedFrame = ({Uint8List data, int ms, bool key});

/// Kanal mesajlarını karelere birleştirir (protocol/README.md §5.10 "Kayıt").
class RecordAssembler {
  static const first = 1, last = 2, keyFlag = 4;
  final _parts = BytesBuilder(copy: false);
  var _open = false;

  RecordedFrame? add(Uint8List m) {
    if (m.length < 5) return null;
    final flags = m[0];
    if (flags & first != 0) {
      _parts.clear();
      _open = true;
    }
    if (!_open) return null;
    _parts.add(Uint8List.sublistView(m, 5));
    if (flags & last == 0) return null;
    _open = false;
    return (
      data: _parts.takeBytes(),
      ms: ByteData.sublistView(m, 1, 5).getUint32(0),
      key: flags & keyFlag != 0,
    );
  }
}
