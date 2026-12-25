import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../state/transfers.dart';
import 'h264_mp4.dart';

/// Biten kaydın sonucu. Görüntü boyutu değişirse (monitör, kalite, telefonun dönmesi)
/// yeni dosyaya geçilir: [files] birden çok olabilir.
class RecordingResult {
  const RecordingResult(this.files, {this.error});
  final List<String> files;

  /// Dosya yazılamadı ya da taşınamadı; [files] o ana kadar kaydedilenler.
  final Object? error;
}

/// Yayının ayrıca gelen karelerini indirme yerine MP4 olarak yazar (ADR-0096).
class ScreenRecorder {
  ScreenRecorder(this._sink, this._deviceId, this._name, {this.onFailed});

  final DownloadSink _sink;
  final String _deviceId;
  final String _name; // uzantısız

  /// Yazma hatasında bir kez: kayıt durdurulmalı.
  final void Function()? onFailed;

  final _assembler = RecordAssembler();
  final _done = Completer<RecordingResult>();
  final _files = <String>[];
  Future<void> _queue = Future.value();
  Mp4Writer? _w;
  File? _partial;
  Uint8List? _params; // dosyanın SPS ve PPS'leri
  var _part = 0;
  var _lastMs = 0;
  final _sinceLast = Stopwatch();
  var _closed = false;
  Object? _error;

  /// Kayıt neden biterse bitsin tamamlanır; hata fırlatmaz.
  Future<RecordingResult> get done => _done.future;

  void add(Uint8List message) {
    if (_closed) return;
    final f = _assembler.add(message);
    if (f == null) return;
    _lastMs = f.ms;
    _sinceLast
      ..reset()
      ..start();
    _enqueue(() => _write(f));
  }

  void _enqueue(Future<void> Function() work) {
    _queue = _queue.then((_) async {
      if (_error != null) return;
      try {
        await work();
      } catch (e) {
        _error = e;
        onFailed?.call();
      }
    });
  }

  Future<void> _write(RecordedFrame f) async {
    final slices = <Uint8List>[];
    Uint8List? sps;
    final pps = <Uint8List>[];
    for (final n in splitNals(f.data)) {
      switch (n[0] & 0x1f) {
        case 7:
          sps ??= Uint8List.fromList(n);
        case 8:
          pps.add(Uint8List.fromList(n));
        case 9:
          break;
        default:
          slices.add(n);
      }
    }
    if (sps != null && pps.isNotEmpty) {
      final params = Uint8List.fromList([...sps, for (final p in pps) ...p]);
      if (!_same(params, _params)) {
        // Boyut ya da kodlayıcı değişti: bir MP4 izinde ikisi birden her oynatıcıda açılmaz.
        await _finishFile(f.ms);
        final file = await _sink.partialFile(
          _deviceId,
          'screen-record-${++_part}',
          0,
          DateTime.fromMillisecondsSinceEpoch(0),
        );
        _w = await Mp4Writer.create(file, sps, pps);
        _partial = file;
        _params = params;
      }
    }
    if (slices.isEmpty) return;
    final w = _w;
    if (w == null || (w.frames == 0 && !f.key)) return;
    await w.add(slices, f.ms, key: f.key);
  }

  static bool _same(Uint8List a, Uint8List? b) {
    if (b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _finishFile(int endMs) async {
    final w = _w, file = _partial;
    _w = _partial = null;
    if (w == null || file == null) return;
    if (w.frames == 0) {
      await w.abort();
      await _drop(file);
      return;
    }
    try {
      await w.finish(endMs);
    } catch (_) {
      await _drop(file); // dizini yazılamayan dosya açılmaz
      rethrow;
    }
    final name = _files.isEmpty ? _name : '$_name (${_files.length + 1})';
    _files.add(await _sink.finish(file, '$name.mp4'));
  }

  static Future<void> _drop(File f) async {
    try {
      await f.delete();
    } on FileSystemException {
      // önbellek; aynı adla yeniden yazılır
    }
  }

  /// Kaydı bitirir ve dosyayı yerine taşır; ikinci çağrı etkisizdir.
  Future<RecordingResult> finish() {
    if (_closed) return done;
    _closed = true;
    final end = _lastMs + _sinceLast.elapsedMilliseconds;
    unawaited(
      _queue.then((_) async {
        try {
          // Yazma hatasından sonra da o ana kadarki görüntü kurtarılmaya çalışılır.
          await _finishFile(end);
        } catch (e) {
          _error ??= e;
        }
        _done.complete(
          RecordingResult(List.unmodifiable(_files), error: _error),
        );
      }),
    );
    return done;
  }
}
