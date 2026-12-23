import 'connection.dart';
import 'errors.dart';
import 'fs_models.dart';
import 'pc_models.dart' show asObject;

/// Ajanın dosya metotları (protocol/README.md §5.8). Eşleşmiş bir
/// [RcConnection] üzerinde çalışır; aktarım `TransferClient` ile yapılır.
class FsClient {
  FsClient(this._c);

  final RcConnection _c;
  String? _separator;

  Future<Map<String, Object?>> _call(
    String method, [
    Map<String, Object?> params = const {},
    Duration? timeout,
  ]) async {
    try {
      final r = timeout == null
          ? _c.request(method, params)
          : _c.requestWithTimeout(method, params, timeout);
      return asObject(await r, method);
    } on RcRemoteException catch (e) {
      if (e case RcRemoteException(
        code: 'unavailable',
        data: {'reason': 'no_session'},
      )) {
        throw RcNoSessionException(e.message, e.data);
      }
      rethrow;
    }
  }

  Future<FsRoots> roots() async {
    final r = FsRoots.fromJson(await _call('fs.roots'));
    _separator = r.separator;
    return r;
  }

  Future<FsListing> list(String path, {bool showHidden = false}) async =>
      FsListing.fromJson(
        await _call('fs.list', {'path': path, 'showHidden': showHidden}),
      );

  /// Ajanın arama süresinden (20 sn) uzun: sınırda bulunanlar yine gelir.
  static const searchTimeout = Duration(seconds: 35);

  /// Adıyla arar (ADR-0057); [path] null ise bütün bilgisayarda. Yeni arama
  /// süren aramayı ajanda durdurur.
  Future<FsSearchResult> search(
    String query, {
    String? path,
    bool showHidden = false,
  }) async => FsSearchResult.fromJson(
    await _call('fs.search', {
      'path': ?path,
      'query': query,
      'showHidden': showHidden,
    }, searchTimeout),
  );

  Future<FsEntry> stat(String path) async =>
      FsEntry.fromJson(await _call('fs.stat', {'path': path}));

  Future<void> mkdir(String path) => _call('fs.mkdir', {'path': path});

  /// Yeni tam yolu döner.
  Future<String> rename(String path, String newName) async {
    final p = (await _call('fs.rename', {
      'path': path,
      'newName': newName,
    }))['path'];
    if (p is String) return p;
    throw const RcProtocolMismatchException('path String değil');
  }

  /// [permanent] false ise Geri Dönüşüm Kutusu'na gönderir; kullanıcı
  /// oturumu yoksa [RcNoSessionException] (arayüz kalıcı silmeyi sorar).
  Future<List<DeleteResult>> delete(
    List<String> paths, {
    bool permanent = false,
  }) async {
    final list = (await _call('fs.delete', {
      'paths': paths,
      'permanent': permanent,
    }))['results'];
    if (list is! List) {
      throw const RcProtocolMismatchException('results liste değil');
    }
    return [for (final r in list) DeleteResult.fromJson(r)];
  }

  /// [dir] içindeki [name] yolu. Ayırıcı yolun biçiminden (`C:\…` → `\`),
  /// belli değilse `fs.roots`'un bildirdiğinden çıkarılır.
  String join(String dir, String name) {
    final sep = dir.contains(r'\') || RegExp(r'^[A-Za-z]:').hasMatch(dir)
        ? r'\'
        : dir.contains('/')
        ? '/'
        : (_separator ?? '/');
    return dir.endsWith(sep) ? '$dir$name' : '$dir$sep$name';
  }
}
