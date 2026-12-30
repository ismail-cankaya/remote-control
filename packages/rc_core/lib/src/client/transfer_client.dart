import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'connection.dart';
import 'errors.dart';
import 'paired_agent.dart';

/// Aktarım ilerlemesi. [total] bilinmiyorsa null.
class TransferProgress {
  const TransferProgress(this.transferred, this.total);
  final int transferred;
  final int? total;
}

/// Aktarımın sonu. [completed] false ise iptal edildi; yarım dosya durur ve
/// aynı çağrı (indirmede [etag] ile) kaldığı yerden sürdürür.
class TransferResult {
  const TransferResult({
    required this.completed,
    this.etag,
    this.restarted = false,
  });

  final bool completed;

  /// İndirilen dosyanın ETag'i (devam için saklanır).
  final String? etag;

  /// Yarım dosya kullanılamadı (dosya ajanda değişmiş veya ETag yok) ve
  /// baştan alındı.
  final bool restarted;
}

/// Süren bir aktarım. [done] hata olarak [RcClientException] verir:
/// [RcTransferConflict], [RcRemoteException], [RcConnectionClosedException],
/// [RcUnreachableException], [RcPinMismatchException].
class Transfer {
  Transfer._();

  final _progress = StreamController<TransferProgress>.broadcast();
  final _done = Completer<TransferResult>();
  void Function()? _onCancel;
  bool _cancelled = false;
  String? _etag;

  /// İndirmede ajanın bildirdiği ETag (yanıt gelince dolar). Aktarım hatayla
  /// bitse de kalır: yarım dosya bununla sürdürülür.
  String? get etag => _etag;

  Stream<TransferProgress> get progress => _progress.stream;
  Future<TransferResult> get done => _done.future;

  /// Aktarımı durdurur; [done] `completed: false` ile biter.
  void cancel() {
    if (_cancelled || _done.isCompleted) return;
    _cancelled = true;
    _onCancel?.call();
  }

  void _emit(int transferred, int? total) {
    if (!_progress.isClosed) {
      _progress.add(TransferProgress(transferred, total));
    }
  }

  void _finish(TransferResult r) {
    _progress.close();
    if (!_done.isCompleted) _done.complete(r);
  }

  void _fail(Object e, StackTrace st) {
    _progress.close();
    if (!_done.isCompleted) _done.completeError(e, st);
  }
}

/// Fotoğrafın küçük hali ve asıl boyu ([TransferClient.preview]).
class RemotePreview {
  const RemotePreview(this.jpeg, this.width, this.height);
  final Uint8List jpeg;
  final int width;
  final int height;
}

/// Uzak dosyanın bir aralığı ([TransferClient.range]).
class RemoteRange {
  const RemoteRange(this.start, this.total, this.etag, this.data, this.cancel);

  /// İlk baytın dosyadaki yeri. İstenenden farklıysa (0) dosya değişmiştir.
  final int start;

  /// Dosyanın bütün boyu.
  final int total;
  final String? etag;

  /// Veri gelmezse ya da bağlantı koparsa [RcConnectionClosedException] verir.
  final Stream<List<int>> data;

  /// [data] dinlenmeden ya da yarıda bırakılacaksa bağlantıyı kapatır.
  final void Function() cancel;
}

/// Ajanın `/files` uçlarıyla devam ettirilebilir indirme ve yükleme
/// (protocol/README.md §9). Bağlantı kontrol kanalıyla aynı parmak izine
/// sabitlenir; kimlik eşleştirme token'ıdır.
class TransferClient {
  /// [idleTimeout]: bu süre boyunca yanıt veya veri gelmezse aktarım
  /// [RcConnectionClosedException] ile biter (RST'siz ağ kopuşunda askıda
  /// kalmamak için); yarım dosya sürdürülebilir.
  TransferClient(this.agent, {this.idleTimeout = const Duration(seconds: 30)}) {
    _client = pinnedHttpClient(
      agent.fingerprint,
      onCertificate: (fp) => _lastSeen = fp,
    );
  }

  final PairedAgent agent;
  final Duration idleTimeout;
  late final HttpClient _client;
  String? _lastSeen;

  void close() => _client.close(force: true);

  /// [remotePath]'i [partial] dosyasına indirir. [partial] doluysa ve önceki
  /// [etag] verilmişse kaldığı yerden sürer; dosya ajanda değişmişse baştan.
  Transfer download(String remotePath, File partial, {String? etag}) {
    final t = Transfer._();
    _run(t, () => _download(t, remotePath, partial, etag));
    return t;
  }

  /// [local]'i ajandaki [remotePath]'e yükler; ajanda yarım parça varsa
  /// kaldığı yerden sürer. Hedef varsa ve [overwrite] kapalıysa
  /// [RcTransferConflict].
  Transfer upload(File local, String remotePath, {bool overwrite = false}) {
    final t = Transfer._();
    _run(t, () => _upload(t, local, remotePath, overwrite));
    return t;
  }

  Future<void> _run(Transfer t, Future<TransferResult> Function() body) async {
    // Hatalar yalnız [Transfer.done]'dan bildirilir.
    try {
      t._finish(await body());
    } catch (e, st) {
      if (t._cancelled) {
        t._finish(const TransferResult(completed: false));
      } else {
        t._fail(_map(e), st);
      }
    }
  }

  RcClientException _map(Object e) {
    if (e is RcClientException) return e;
    if ((e is HandshakeException || e is TlsException) &&
        _lastSeen != null &&
        _lastSeen != agent.fingerprint) {
      return RcPinMismatchException(agent.fingerprint, _lastSeen!);
    }
    if (e is _ConnectError) {
      return RcUnreachableException(agent.host, agent.port, e.cause);
    }
    return const RcConnectionClosedException();
  }

  Uri _uri(String endpoint, Map<String, String> query) => Uri(
    scheme: 'https',
    host: agent.host,
    port: agent.port,
    path: '/files/$endpoint',
    queryParameters: query,
  );

  Future<HttpClientRequest> _open(
    String method,
    String endpoint,
    Map<String, String> query,
  ) async {
    final HttpClientRequest req;
    try {
      req = await _client.openUrl(method, _uri(endpoint, query));
    } on SocketException catch (e) {
      throw _ConnectError(e);
    }
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${agent.token}');
    return req;
  }

  /// [remotePath]'in [start]'tan [end]'e (hariç) kadar olan baytları. [etag] verilirse ve dosya
  /// değiştiyse yanıt baştan başlar.
  Future<RemoteRange> range(
    String remotePath,
    int start,
    int end, {
    String? etag,
  }) async {
    try {
      final req = await _open('GET', 'download', {'path': remotePath});
      req.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-${end - 1}');
      if (etag != null) req.headers.set(HttpHeaders.ifRangeHeader, etag);
      final res = await req.close().timeout(
        idleTimeout,
        onTimeout: () {
          req.abort();
          throw const RcConnectionClosedException();
        },
      );
      final tag = res.headers.value(HttpHeaders.etagHeader);
      final int at, total;
      if (res.statusCode == HttpStatus.partialContent) {
        final m = RegExp(
          r'^bytes (\d+)-(\d+)/(\d+)$',
        ).firstMatch(res.headers.value(HttpHeaders.contentRangeHeader) ?? '');
        if (m == null) {
          req.abort();
          throw const RcProtocolMismatchException('Content-Range yok');
        }
        at = int.parse(m[1]!);
        total = int.parse(m[3]!);
      } else if (res.statusCode == HttpStatus.ok) {
        at = 0;
        total = res.contentLength;
      } else {
        throw await _error(res);
      }
      StreamSubscription<List<int>>? sub;
      late final StreamController<List<int>> out;
      out = StreamController<List<int>>(
        sync: true,
        onListen: () => sub = res
            .timeout(idleTimeout)
            .listen(
              out.add,
              onError: (Object e, StackTrace st) {
                out.addError(_map(e), st);
                unawaited(out.close());
              },
              onDone: out.close,
              cancelOnError: true,
            ),
        onPause: () => sub?.pause(),
        onResume: () => sub?.resume(),
        onCancel: () => sub?.cancel(),
      );
      return RemoteRange(at, total, tag, out.stream, () {
        if (out.isClosed) return;
        // Dinlenmemiş yanıt da kapanmalı, yoksa bağlantı açık kalır.
        unawaited((sub ?? res.listen(null)).cancel());
        unawaited(out.close());
      });
    } catch (e, st) {
      Error.throwWithStackTrace(_map(e), st);
    }
  }

  /// Fotoğrafın küçük hali (ADR-0104). Ajan veremiyorsa (eski sürüm, saydam ya da bozuk resim)
  /// null.
  Future<RemotePreview?> preview(String remotePath) async {
    try {
      final req = await _open('GET', 'preview', {'path': remotePath});
      final res = await req.close().timeout(idleTimeout);
      final width = int.tryParse(res.headers.value('image-width') ?? '') ?? 0;
      final height = int.tryParse(res.headers.value('image-height') ?? '') ?? 0;
      if (res.statusCode != HttpStatus.ok || width <= 0 || height <= 0) {
        await res.drain<void>();
        return null;
      }
      final out = BytesBuilder(copy: false);
      await for (final c in res.timeout(idleTimeout)) {
        out.add(c);
        if (out.length > 8 << 20) return null;
      }
      return RemotePreview(out.takeBytes(), width, height);
    } catch (e, st) {
      Error.throwWithStackTrace(_map(e), st);
    }
  }

  Future<TransferResult> _download(
    Transfer t,
    String remotePath,
    File partial,
    String? etag,
  ) async {
    var offset = await partial.exists() ? await partial.length() : 0;
    final resume = offset > 0 && etag != null;
    if (!resume) offset = 0;
    final req = await _open('GET', 'download', {'path': remotePath});
    if (resume) {
      req.headers.set(HttpHeaders.rangeHeader, 'bytes=$offset-');
      req.headers.set(HttpHeaders.ifRangeHeader, etag);
    }
    t._onCancel = req.abort;
    if (t._cancelled) req.abort();
    final res = await req.close().timeout(idleTimeout);
    final newEtag = res.headers.value(HttpHeaders.etagHeader);
    t._etag = newEtag;
    final int start;
    int? total;
    if (res.statusCode == HttpStatus.partialContent && resume) {
      final m = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$')
          .firstMatch(res.headers.value(HttpHeaders.contentRangeHeader) ?? '');
      if (m == null || int.parse(m[1]!) != offset) {
        await res.drain<void>();
        throw const RcProtocolMismatchException(
          'Content-Range beklenen ofsette değil',
        );
      }
      start = offset;
      total = int.parse(m[3]!);
    } else if (res.statusCode == HttpStatus.ok) {
      start = 0;
      total = res.contentLength >= 0 ? res.contentLength : null;
    } else if (res.statusCode == HttpStatus.requestedRangeNotSatisfiable &&
        resume) {
      // Yarım dosya ajandakinden uzun (ör. ajanda dosya kısaldı): baştan al.
      await res.drain<void>();
      return _download(t, remotePath, partial, null).then(
        (r) => TransferResult(
          completed: r.completed,
          etag: r.etag,
          restarted: true,
        ),
      );
    } else {
      throw await _error(res);
    }
    final restarted =
        partial.existsSync() && partial.lengthSync() > 0 && start == 0;

    final raf = await partial.open(
      mode: start == 0 ? FileMode.write : FileMode.append,
    );
    var got = start;
    final finished = Completer<bool>();
    Future<void> writing = Future.value();
    late final StreamSubscription<List<int>> sub;
    sub = res
        .timeout(
          idleTimeout,
          onTimeout: (sink) {
            sink.addError(TimeoutException('veri gelmedi', idleTimeout));
            sink.close();
          },
        )
        .listen(
          (chunk) {
            sub.pause();
            writing = raf
                .writeFrom(chunk)
                .then(
                  (_) {
                    got += chunk.length;
                    t._emit(got, total);
                    if (!finished.isCompleted) sub.resume();
                  },
                  onError: (Object e, StackTrace st) {
                    if (!finished.isCompleted) finished.completeError(e, st);
                  },
                );
          },
          onError: (Object e, StackTrace st) {
            if (!finished.isCompleted) finished.completeError(e, st);
          },
          onDone: () => writing.then((_) {
            if (!finished.isCompleted) finished.complete(true);
          }),
          cancelOnError: true,
        );
    t._onCancel = () {
      if (finished.isCompleted) return;
      unawaited(sub.cancel());
      finished.complete(false);
    };
    try {
      final ok = await finished.future;
      await writing;
      if (ok && total != null && got != total) {
        throw const RcConnectionClosedException();
      }
      return TransferResult(completed: ok, etag: newEtag, restarted: restarted);
    } finally {
      await writing.catchError((_) {});
      await raf.close();
    }
  }

  /// Ajandaki yarım parçanın boyu. [overwrite] ile ajan çakışmayı (hedef var,
  /// aynı hedefe başka yükleme) gövde gönderilmeden 409 ile bildirir: PUT
  /// hatası gövde okunmadan geldiğinde istemci yanıtı göremez.
  Future<int> _uploadOffset(String remotePath, bool overwrite) async {
    final req = await _open('HEAD', 'upload', {
      'path': remotePath,
      'overwrite': overwrite ? '1' : '0',
    });
    final res = await req.close().timeout(idleTimeout);
    if (res.statusCode != HttpStatus.ok) throw await _error(res);
    await res.drain<void>();
    return int.tryParse(res.headers.value('upload-offset') ?? '') ??
        (throw const RcProtocolMismatchException('Upload-Offset yok'));
  }

  Future<TransferResult> _upload(
    Transfer t,
    File local,
    String remotePath,
    bool overwrite,
  ) async {
    final size = await local.length();
    var offset = await _uploadOffset(remotePath, overwrite);
    for (var attempt = 0; ; attempt++) {
      // Ajandaki parça bu dosyaya ait olamaz: baştan (Content-Range'siz PUT).
      if (offset < 0 || offset > size) offset = 0;
      if (t._cancelled) return const TransferResult(completed: false);
      final req = await _open('PUT', 'upload', {
        'path': remotePath,
        'size': '$size',
        'overwrite': overwrite ? '1' : '0',
      });
      req.contentLength = size - offset;
      if (offset > 0) {
        req.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $offset-${size - 1}/$size',
        );
      }
      var sent = offset;
      t._emit(sent, size);
      // Ajan gövdeyi okumayı bırakırsa (sessiz ağ kopuşu) yazma geri basınçla
      // asılı kalır ve `abort` sonrası da `addStream` dönmez: dosya aboneliği
      // elde tutulur, boşta kalmada kapatılıp bekleme bırakılır. İptal yalnız
      // isteği keser ve `addStream`'in bitmesini bekler: hemen dönülürse ajan
      // kopan PUT'u fark etmeden gelen HEAD "hedef meşgul" (409) alır.
      final stopped = Completer<void>();
      StreamSubscription<List<int>>? file;
      Timer? idle;
      void stop(Object reason) {
        idle?.cancel();
        file?.cancel();
        req.abort(reason);
        if (!stopped.isCompleted) stopped.completeError(reason);
      }

      void kick() {
        idle?.cancel();
        idle = Timer(
          idleTimeout,
          () => stop(TimeoutException('veri gönderilemedi', idleTimeout)),
        );
      }

      late final StreamController<List<int>> body;
      body = StreamController<List<int>>(
        onListen: () => file = local
            .openRead(offset)
            .listen(
              (c) {
                kick();
                sent += c.length;
                t._emit(sent, size);
                body.add(c);
              },
              onError: body.addError,
              onDone: body.close,
            ),
        onPause: () => file?.pause(),
        onResume: () => file?.resume(),
        onCancel: () => file?.cancel(),
      );
      t._onCancel = req.abort;
      kick();
      try {
        final adding = req.addStream(body.stream)..ignore();
        await Future.any([adding, stopped.future]);
      } finally {
        idle?.cancel();
      }
      final res = await req.close().timeout(idleTimeout);
      final agentOffset = int.tryParse(
        res.headers.value('upload-offset') ?? '',
      );
      switch (res.statusCode) {
        case HttpStatus.created:
          await res.drain<void>();
          return const TransferResult(completed: true);
        case HttpStatus.conflict when agentOffset != null && attempt == 0:
        case HttpStatus.noContent when agentOffset != null && attempt == 0:
          // Ofset kaydı eskiydi veya parça yarım kaldı: ajanın bildirdiğinden bir kez daha.
          await res.drain<void>();
          offset = agentOffset;
        case HttpStatus.noContent:
          await res.drain<void>();
          throw const RcConnectionClosedException();
        default:
          throw await _error(res);
      }
    }
  }

  /// Hata gövdesini (`{code, message}`) okur; gövde yoksa durum koduna göre.
  Future<RcClientException> _error(HttpClientResponse res) async {
    var code = switch (res.statusCode) {
      400 => 'invalid_params',
      401 => 'unauthorized',
      403 => 'permission_denied',
      404 => 'not_found',
      409 => 'conflict',
      416 => 'invalid_params',
      429 || 503 => 'unavailable',
      _ => 'internal',
    };
    var message = 'HTTP ${res.statusCode}';
    try {
      final buf = <int>[];
      await for (final c in res) {
        if (buf.length < 64 * 1024) buf.addAll(c);
      }
      final j = jsonDecode(utf8.decode(buf));
      if (j case {'code': final String c, 'message': final String m}) {
        code = c;
        message = m;
      }
    } catch (_) {
      // gövde JSON değil; durum kodu yeterli
    }
    if (res.statusCode == HttpStatus.conflict) {
      return RcTransferConflict(message);
    }
    return RcRemoteException(code, message);
  }
}

class _ConnectError implements Exception {
  _ConnectError(this.cause);
  final Object cause;
}
