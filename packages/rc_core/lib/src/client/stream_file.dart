import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'errors.dart';
import 'transfer_client.dart';

/// Sıralı, birbirine değmeyen yarı açık bayt aralıkları.
class ByteRanges {
  ByteRanges([Iterable<(int, int)> from = const []]) {
    for (final (a, b) in from) {
      add(a, b);
    }
  }
  final _r = <(int, int)>[];

  List<(int, int)> get list => List.unmodifiable(_r);
  int get bytes => _r.fold(0, (n, r) => n + r.$2 - r.$1);

  void add(int a, int b) {
    if (b <= a) return;
    var i = 0;
    while (i < _r.length && _r[i].$2 < a) {
      i++;
    }
    while (i < _r.length && _r[i].$1 <= b) {
      a = min(a, _r[i].$1);
      b = max(b, _r[i].$2);
      _r.removeAt(i);
    }
    _r.insert(i, (a, b));
  }

  /// [at]'ten başlayan hazır parçanın sonu; hazır değilse [at].
  int endFrom(int at) {
    for (final (a, b) in _r) {
      if (a <= at && at < b) return b;
    }
    return at;
  }

  /// [at] ve sonrasındaki ilk boşluk; yoksa null.
  (int, int)? gapFrom(int at, int size) {
    final a = endFrom(at);
    if (a >= size) return null;
    for (final (s, _) in _r) {
      if (s > a) return (a, s);
    }
    return (a, size);
  }
}

/// Dosyanın aralığını ajandan ister ([TransferClient.range]).
typedef RangeSource = Future<RemoteRange> Function(
  int start,
  int end,
  String? etag,
);

/// İnerken oynatılan dosya (ADR-0103). Oynatıcı [url]'yi okur: hazır parça diskten verilir,
/// olmayan yer ajandan hemen istenir. Oynatıcı beklemiyorken kalan boşluklar iner. Kapanınca
/// inen parçalar kalır, sonraki açılış oradan sürer; dosya tamamsa asıl adını alır.
///
/// Sunucu yalnız 127.0.0.1'i dinler ve adresinde rastgele bir anahtar vardır: başka uygulama
/// dosyayı okuyamaz.
class StreamFile {
  StreamFile._(this.file, this.size, this._source, this._sparse);

  /// Tamamlanınca dosyanın yeri; yarım parçalar yanında durur.
  final File file;
  final int size;
  final RangeSource _source;
  final Future<void> Function(File)? _sparse;

  /// Aynı dosya iki yerde birden açılırsa ikincisi null alır.
  static final _open = <String>{};

  static const _block = 64 << 10;

  /// Bu kadar yakındaki yer beklenir, yeni istek açılmaz.
  static const _near = 1 << 20;
  static const _idle = Duration(seconds: 3);

  late final File _part = File('${file.path}.stream');
  late final File _map = File('${file.path}.stream.json');
  late final HttpServer _server;
  late final String _secret;
  RandomAccessFile? _raf;
  Future<void> _io = Future.value();
  var _ranges = ByteRanges();
  String? _etag;
  final _fetches = <_Fetch>[];
  final _sockets = <Socket>{};
  final _passing = <RemoteRange>{};
  final _changes = StreamController<void>.broadcast();
  var _tick = Completer<void>();
  var _closed = false;
  var _saved = DateTime.now();

  /// Son bağlantı hatası; veri yeniden gelince null.
  RcClientException? error;

  /// Yeniden denemenin çözmeyeceği hata (dosya silindi, izin yok, dosya değişti).
  RcClientException? fatal;

  /// Dosya izlenirken değişti: inen parçalar atılır, baştan alınmalı.
  bool changed = false;

  /// Diske yazılamadı (yer yok): inen parça saklanmadan oynatılır.
  bool unsaved = false;

  int get bytes => _ranges.bytes;
  bool get complete => !unsaved && bytes >= size;

  /// İnen yerler, dosyanın oranı olarak (0–1).
  List<(double, double)> get parts => [
    for (final (a, b) in _ranges.list) (a / size, b / size),
  ];

  /// İlerleme ya da hata değişti.
  Stream<void> get changes => _changes.stream;

  Uri get url => Uri(
    scheme: 'http',
    host: '127.0.0.1',
    port: _server.port,
    pathSegments: [_secret, file.uri.pathSegments.last],
  );

  /// [sparse]: yeni açılan yarım dosyayı seyrek yapar (Windows'ta sona yazmak aradaki yeri
  /// doldurmasın).
  static Future<StreamFile?> open(
    File file,
    int size,
    RangeSource source, {
    Future<void> Function(File)? sparse,
  }) async {
    if (size <= 0 || !_open.add(file.path)) return null;
    final f = StreamFile._(file, size, source, sparse);
    try {
      await f._start();
      return f;
    } catch (_) {
      _open.remove(file.path);
      await f._raf?.close();
      rethrow;
    }
  }

  Future<void> _start() async {
    try {
      final m = jsonDecode(await _map.readAsString()) as Map<String, Object?>;
      if (m['size'] == size && await _part.exists()) {
        final have = await _part.length();
        _etag = m['etag'] as String?;
        _ranges = ByteRanges([
          for (final r in m['ranges']! as List)
            ((r as List)[0] as int, min(r[1] as int, have)),
        ]);
      }
    } on Object {
      _ranges = ByteRanges(); // yok ya da bozuk
    }
    try {
      if (_ranges.bytes == 0) {
        await _part.writeAsBytes(const []);
        await _sparse?.call(_part);
      }
      _raf = await _part.open(mode: FileMode.append);
    } on FileSystemException {
      _giveUpSaving();
    }
    final rnd = Random.secure();
    _secret = [
      for (var i = 0; i < 16; i++)
        rnd.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((r) => unawaited(_serve(r).catchError((_) {})));
    if (!unsaved && !complete) _fetch(0);
  }

  /// Durur ve inen parçayı saklar. Dosya tamamsa true: artık [file] vardır.
  Future<bool> close() async {
    if (_closed) return false;
    _closed = true;
    _wake();
    for (final f in _fetches.toList()) {
      f.stop();
    }
    for (final p in _passing.toList()) {
      p.cancel();
    }
    await _server.close(force: true);
    for (final s in _sockets.toList()) {
      s.destroy();
    }
    try {
      if (unsaved || changed) {
        await _discard();
        return false;
      }
      await _save();
      await _locked(() async => _raf?.close());
      if (!complete) return false;
      await _part.rename(file.path);
      await _map.delete();
      return true;
    } on FileSystemException {
      return false;
    } finally {
      _open.remove(file.path);
      await _changes.close();
    }
  }

  Future<void> _discard() async {
    final raf = _raf;
    _raf = null;
    for (final step in [
      () => _locked(() async => raf?.close()),
      _part.delete,
      _map.delete,
    ]) {
      try {
        await step();
      } on FileSystemException {
        // yok ya da kapalı
      }
    }
  }

  void _wake() {
    if (!_changes.isClosed) _changes.add(null);
    final t = _tick;
    _tick = Completer<void>();
    t.complete();
  }

  /// Aynı dosyada iki işlem birden yürümez.
  Future<T> _locked<T>(Future<T> Function() run) {
    final r = _io.then((_) => run());
    _io = r.then((_) {}, onError: (_) {});
    return r;
  }

  Future<void> _save() async {
    _saved = DateTime.now();
    final text = jsonEncode({
      'size': size,
      'etag': _etag,
      'ranges': [
        for (final (a, b) in _ranges.list) [a, b],
      ],
    });
    await _locked(() async {
      await _raf?.flush();
      final tmp = File('${_map.path}.tmp');
      await tmp.writeAsString(text);
      await tmp.rename(_map.path);
    });
  }

  void _giveUpSaving() {
    if (unsaved) return;
    unsaved = true;
    for (final f in _fetches.toList()) {
      f.stop();
    }
    _ranges = ByteRanges();
    unawaited(_discard()); // yer açılsın
    _wake();
  }

  // --- İndirme

  void _fetch(int at) {
    final f = _Fetch(at);
    _fetches.add(f);
    unawaited(
      _run(f).whenComplete(() {
        _fetches.remove(f);
        if (_closed || unsaved || fatal != null) return;
        if (_fetches.isEmpty && !complete) _fetch(0);
      }),
    );
  }

  /// Oynatıcı [at]'i bekliyor: oraya varmak üzere olan indirme yoksa hemen istenir. En çok iki
  /// indirme olur (görüntü ve ses ayrı yerlerden okunabilir).
  void _want(int at) {
    final now = DateTime.now();
    for (final f in _fetches) {
      if (!f.stopped && f.at <= at && at - f.at <= _near) {
        f.used = now;
        return;
      }
    }
    final live = _fetches.where((f) => !f.stopped).toList()
      ..sort((a, b) => a.used.compareTo(b.used));
    var left = live.length;
    for (final f in live) {
      if (left > 1 || now.difference(f.used) > _idle) {
        f.stop();
        left--;
      }
    }
    _fetch(at);
    _fetches.last.used = now;
  }

  Future<void> _run(_Fetch f) async {
    var failures = 0;
    while (!f.stopped && !_closed) {
      final gap = _ranges.gapFrom(f.at, size) ?? _ranges.gapFrom(0, size);
      if (gap == null) {
        try {
          await _save();
        } on FileSystemException {
          // parçalar zaten yazıldı; kapanışta yeniden denenir
        }
        return;
      }
      if (_fetches.any((o) => o != f && !o.stopped && o.at == gap.$1)) return;
      f.at = gap.$1;
      RemoteRange? src;
      try {
        src = await _source(gap.$1, gap.$2, _etag);
        if (f.stopped || _closed) return src.cancel();
        f.source = src;
        _check(src, gap.$1);
        _etag ??= src.etag;
        await for (final chunk in src.data) {
          if (f.stopped || _closed) return;
          await _write(f, chunk);
          failures = 0;
          error = null;
          _wake();
          if (DateTime.now().difference(_saved) > const Duration(seconds: 5)) {
            await _save();
          }
          if (f.at >= gap.$2) break;
        }
        if (f.at < gap.$2 && !f.stopped) {
          throw const RcConnectionClosedException();
        }
      } on FileSystemException {
        if (!_closed) _giveUpSaving();
        return;
      } on RcClientException catch (e) {
        if (f.stopped || _closed) return;
        if (_final(e)) {
          fatal = e;
          _wake();
          return;
        }
        error = e;
        _wake();
        failures++;
        await Future.any([
          Future<void>.delayed(Duration(seconds: min(failures, 3))),
          f.done.future,
        ]);
      } finally {
        f.source = null;
        src?.cancel();
      }
    }
  }

  static bool _final(RcClientException e) =>
      e is RcRemoteException ||
      e is RcPinMismatchException ||
      e is RcProtocolMismatchException;

  void _check(RemoteRange r, int start) {
    if (r.start != start ||
        r.total != size ||
        _etag != null && r.etag != _etag) {
      changed = true;
      throw const RcProtocolMismatchException('dosya değişti');
    }
  }

  Future<void> _write(_Fetch f, List<int> chunk) => _locked(() async {
    final raf = _raf;
    if (raf == null) throw const FileSystemException('kapalı');
    await raf.setPosition(f.at);
    await raf.writeFrom(chunk);
    _ranges.add(f.at, f.at + chunk.length);
    f.at += chunk.length;
  });

  // --- Oynatıcıya verme

  Future<void> _serve(HttpRequest q) async {
    final res = q.response;
    final p = q.uri.pathSegments;
    if (p.isEmpty ||
        p.first != _secret ||
        (q.method != 'GET' && q.method != 'HEAD')) {
      res.statusCode = HttpStatus.notFound;
      return res.close();
    }
    var start = 0, end = size;
    final range = q.headers.value(HttpHeaders.rangeHeader);
    final m = range == null
        ? null
        : RegExp(r'^bytes=(\d*)-(\d*)$').firstMatch(range.trim());
    if (m != null && (m[1]!.isNotEmpty || m[2]!.isNotEmpty)) {
      if (m[1]!.isEmpty) {
        start = max(0, size - int.parse(m[2]!));
      } else {
        start = int.parse(m[1]!);
        if (m[2]!.isNotEmpty) end = min(size, int.parse(m[2]!) + 1);
      }
      if (start >= end) {
        res.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        res.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$size');
        return res.close();
      }
      res.statusCode = HttpStatus.partialContent;
      res.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $start-${end - 1}/$size',
      );
    }
    res.headers
      ..set(HttpHeaders.acceptRangesHeader, 'bytes')
      ..set(HttpHeaders.contentTypeHeader, _mime(file.path))
      ..set(HttpHeaders.connectionHeader, 'close')
      ..contentLength = end - start;
    if (q.method == 'HEAD') return res.close();

    // Yuva elde tutulur: oynatıcı vazgeçince beklemek biter.
    final socket = await res.detachSocket();
    _sockets.add(socket);
    var gone = false;
    void leave() {
      gone = true;
      _wake();
    }

    final sub = socket.listen(
      (_) {},
      onError: (_) => leave(),
      onDone: leave,
      cancelOnError: true,
    );
    unawaited(socket.done.then((_) => leave(), onError: (_) => leave()));
    try {
      await _send(socket, start, end, () => gone || _closed);
      if (!gone) await socket.close();
    } finally {
      _sockets.remove(socket);
      unawaited(sub.cancel());
      socket.destroy();
    }
  }

  Future<void> _send(Socket out, int at, int end, bool Function() gone) async {
    while (at < end && !gone()) {
      if (unsaved) return _pass(out, at, end, gone);
      final ready = min(_ranges.endFrom(at), end);
      if (ready > at) {
        final Uint8List data;
        try {
          data = await _locked(() async {
            final raf = _raf;
            if (raf == null) throw const FileSystemException('kapalı');
            await raf.setPosition(at);
            return raf.read(min(ready - at, _block));
          });
        } on FileSystemException {
          if (unsaved) continue;
          rethrow;
        }
        if (data.isEmpty) return;
        out.add(data);
        await out.flush();
        at += data.length;
        continue;
      }
      if (fatal != null) return;
      _want(at);
      await _tick.future;
    }
  }

  /// Diskte yer yokken doğrudan ajandan.
  Future<void> _pass(Socket out, int at, int end, bool Function() gone) async {
    var failures = 0;
    while (at < end && !gone()) {
      RemoteRange? src;
      try {
        src = await _source(at, end, _etag);
        if (gone()) return;
        _passing.add(src);
        _check(src, at);
        _etag ??= src.etag;
        await for (final chunk in src.data) {
          if (gone()) return;
          final c = chunk.length > end - at
              ? chunk.sublist(0, end - at)
              : chunk;
          out.add(c);
          await out.flush();
          at += c.length;
          failures = 0;
          error = null;
          if (at >= end) break;
        }
      } on RcClientException catch (e) {
        if (gone()) return;
        if (_final(e)) {
          fatal = e;
          _wake();
          return;
        }
        error = e;
        _wake();
        if (++failures > 5) return;
        await Future<void>.delayed(const Duration(seconds: 1));
      } finally {
        if (src != null) {
          _passing.remove(src);
          src.cancel();
        }
      }
    }
  }

  static String _mime(String path) =>
      switch (path.substring(path.lastIndexOf('.') + 1).toLowerCase()) {
        'mp4' || 'm4v' => 'video/mp4',
        'mov' => 'video/quicktime',
        'mkv' => 'video/x-matroska',
        'webm' => 'video/webm',
        'avi' => 'video/x-msvideo',
        'wmv' => 'video/x-ms-wmv',
        '3gp' => 'video/3gpp',
        'mpg' || 'mpeg' => 'video/mpeg',
        _ => 'application/octet-stream',
      };
}

class _Fetch {
  _Fetch(this.at);
  int at;

  /// Oynatıcı buna en son ne zaman ihtiyaç duydu.
  DateTime used = DateTime.fromMillisecondsSinceEpoch(0);
  RemoteRange? source;
  var stopped = false;
  final done = Completer<void>();

  void stop() {
    if (stopped) return;
    stopped = true;
    done.complete();
    source?.cancel();
  }
}
