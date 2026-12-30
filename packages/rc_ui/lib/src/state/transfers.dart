import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import 'agent_session.dart';
import 'folder_download.dart';
import 'network_info.dart';
import 'panel_providers.dart';
import 'providers.dart';
import 'reconnect.dart';
import 'view_cache.dart' show safeLocalName;

/// Süren bir aktarım (`rc_core` [Transfer] üzerinde ince katman; testler sahtesini verir).
abstract class TransferHandle {
  Stream<TransferProgress> get progress;
  Future<TransferResult> get done;

  /// İndirmede ajanın bildirdiği ETag; hata olsa da kalır.
  String? get currentEtag;
  void cancel();
}

/// Ajanın `/files` uçlarına erişim.
abstract class TransferGateway {
  TransferHandle download(
    PairedAgent a,
    String remotePath,
    File partial, {
    String? etag,
  });
  TransferHandle upload(
    PairedAgent a,
    File local,
    String remotePath, {
    bool overwrite = false,
  });

  /// Dosyanın [start]–[end] (hariç) arası; inerken izlemek için (ADR-0103).
  Future<RemoteRange> range(
    PairedAgent a,
    String remotePath,
    int start,
    int end, {
    String? etag,
  });

  /// Fotoğrafın küçük hali; ajan veremiyorsa null (ADR-0104).
  Future<RemotePreview?> preview(PairedAgent a, String remotePath);
}

/// İndirmelerin yarım dosyası ve son yeri (uygulamalar sağlar: Android
/// MediaStore, Windows İndirilenler).
abstract class DownloadSink {
  /// Aynı dosya için hep aynı yarım dosya (devam edebilmek için).
  Future<File> partialFile(
    String deviceId,
    String remotePath,
    int size,
    DateTime modified,
  );

  /// Tamamlanan dosyayı son yerine taşır; kullanıcıya gösterilecek yolu döner.
  Future<String> finish(File partial, String fileName);

  /// İndirilecek klasör için indirme yerinde yeni, çakışmayan bir klasör açar; yerini döner.
  Future<String> createFolder(String name);

  /// Tamamlanan dosyayı [createFolder]'ın döndürdüğü [folder]'ın altına taşır. [subfolders]
  /// ve [fileName] [safeLocalName]'den geçmiştir.
  Future<void> finishInFolder(
    File partial,
    String folder,
    List<String> subfolders,
    String fileName,
  );
}

/// Çakışmayan ad: `rapor.pdf` → `rapor (1).pdf`, `rapor (2).pdf`…
/// (Android'deki Kotlin kanalı aynı kuralı uygular.)
///
/// [folder] ise nokta uzantı sayılmaz: `v1.2` → `v1.2 (1)`.
String uniqueFileName(
  String name,
  bool Function(String name) taken, {
  bool folder = false,
}) {
  if (!taken(name)) return name;
  final dot = folder ? -1 : name.lastIndexOf('.');
  final base = dot > 0 ? name.substring(0, dot) : name;
  final ext = dot > 0 ? name.substring(dot) : '';
  for (var i = 1; ; i++) {
    final c = '$base ($i)$ext';
    if (!taken(c)) return c;
  }
}

/// Aynı uzak dosya (cihaz, yol, boyut, değişiklik zamanı) için hep aynı
/// yarım dosya adı: FNV-1a 64 → 16 hex + `.rcdl`.
String partialFileName(
  String deviceId,
  String remotePath,
  int size,
  DateTime modified,
) {
  final key =
      '$deviceId\u0000$remotePath\u0000$size\u0000${modified.toUtc().microsecondsSinceEpoch}';
  var h = BigInt.parse('cbf29ce484222325', radix: 16);
  final prime = BigInt.parse('100000001b3', radix: 16);
  final mask = (BigInt.one << 64) - BigInt.one;
  for (final b in utf8.encode(key)) {
    h = ((h ^ BigInt.from(b)) * prime) & mask;
  }
  return '${h.toRadixString(16).padLeft(16, '0')}.rcdl';
}

class PickedFile {
  const PickedFile(this.name, this.file);
  final String name;
  final File file;
}

/// Yüklenecek dosyaların seçimi.
abstract class UploadSource {
  Future<List<PickedFile>> pick();
}

/// `file_picker` ile seçim (Android'de seçilenler önbelleğe kopyalanır).
class FilePickerUploadSource implements UploadSource {
  @override
  Future<List<PickedFile>> pick() async {
    final files = await FilePicker.pickFiles();
    return [
      for (final f in files)
        if (f.path != null) PickedFile(f.name, File(f.path!)),
    ];
  }
}

class _RcHandle implements TransferHandle {
  _RcHandle(this._t);
  final Transfer _t;
  @override
  Stream<TransferProgress> get progress => _t.progress;
  @override
  Future<TransferResult> get done => _t.done;
  @override
  String? get currentEtag => _t.etag;
  @override
  void cancel() => _t.cancel();
}

/// `rc_core` [TransferClient] ile; ajan başına bir istemci.
class RcTransferGateway implements TransferGateway {
  final _clients = <String, TransferClient>{};

  TransferClient _client(PairedAgent a) {
    final key = '${a.deviceId}|${a.host}|${a.port}';
    return _clients.putIfAbsent(key, () => TransferClient(a));
  }

  @override
  TransferHandle download(
    PairedAgent a,
    String remotePath,
    File partial, {
    String? etag,
  }) => _RcHandle(_client(a).download(remotePath, partial, etag: etag));

  @override
  TransferHandle upload(
    PairedAgent a,
    File local,
    String remotePath, {
    bool overwrite = false,
  }) => _RcHandle(_client(a).upload(local, remotePath, overwrite: overwrite));

  @override
  Future<RemoteRange> range(
    PairedAgent a,
    String remotePath,
    int start,
    int end, {
    String? etag,
  }) => _client(a).range(remotePath, start, end, etag: etag);

  @override
  Future<RemotePreview?> preview(PairedAgent a, String remotePath) =>
      _client(a).preview(remotePath);

  void close() {
    for (final c in _clients.values) {
      c.close();
    }
    _clients.clear();
  }
}

final transferGatewayProvider = Provider<TransferGateway>((ref) {
  final g = RcTransferGateway();
  ref.onDispose(g.close);
  return g;
});

/// Uygulama geçersiz kılmalıdır (Android/Windows hedefi farklı).
final downloadSinkProvider = Provider<DownloadSink>(
  (ref) => throw UnsupportedError('downloadSinkProvider uygulamada verilmeli'),
);

final uploadSourceProvider = Provider<UploadSource>(
  (ref) => FilePickerUploadSource(),
);

/// Aktarım mobil veri onayı olmadığı için başlatılmadı.
class MobileDataHold implements Exception {
  const MobileDataHold();
}

enum TransferDirection { download, upload }

enum TransferStatus { queued, running, paused, done, failed }

class TransferItem {
  const TransferItem({
    required this.id,
    required this.agent,
    required this.direction,
    required this.remotePath,
    required this.name,
    required this.status,
    this.transferred = 0,
    this.total,
    this.modified,
    this.local,
    this.etag,
    this.overwrite = false,
    this.conflict = false,
    this.restarted = false,
    this.error,
    this.savedPath,
    this.autoResumed = false,
    this.mobileOk = false,
    this.folder,
  });

  final int id;
  final PairedAgent agent;
  final TransferDirection direction;
  final String remotePath;
  final String name;
  final TransferStatus status;
  final int transferred;
  final int? total;

  /// İndirmede uzak dosyanın değişiklik zamanı (yarım dosyanın adı için).
  final DateTime? modified;

  /// İndirmede yarım dosya, yüklemede kaynak dosya.
  final File? local;
  final String? etag;
  final bool overwrite;

  /// Yükleme hedefi var: "Üzerine yaz / Atla" sorulur.
  final bool conflict;

  /// Dosya PC'de değişmişti; indirme baştan yapıldı.
  final bool restarted;
  final Object? error;

  /// İndirilen dosyanın kaydedildiği yer.
  final String? savedPath;

  /// Kopmadan sonra yeniden bağlanınca bir kez kendiliğinden sürdürüldü (ADR-0034 §5);
  /// yine koparsa elle "Devam et" beklenir. Elle sürdürünce sıfırlanır.
  final bool autoResumed;

  /// Kullanıcı bu aktarım için mobil veriye onay verdi; kendiliğinden sürdürmede geçmez.
  final bool mobileOk;

  /// Klasör indirmede dolu; [local] o an inen dosyanın yarım dosyasıdır.
  final FolderJob? folder;

  /// Bağlantı kopması, ulaşılamama ya da mobil veri yüzünden duraklatıldı (kullanıcı
  /// duraklatmadı).
  bool get interrupted =>
      status == TransferStatus.paused &&
      (error is RcConnectionClosedException ||
          error is RcUnreachableException ||
          error is MobileDataHold);

  String get deviceId => agent.deviceId;
  bool get isDownload => direction == TransferDirection.download;

  TransferItem copyWith({
    TransferStatus? status,
    int? transferred,
    int? total,
    File? local,
    String? etag,
    bool? overwrite,
    bool? conflict,
    bool? restarted,
    Object? error,
    bool clearError = false,
    String? savedPath,
    bool? autoResumed,
    bool? mobileOk,
    FolderJob? folder,
  }) => TransferItem(
    id: id,
    agent: agent,
    direction: direction,
    remotePath: remotePath,
    name: name,
    status: status ?? this.status,
    transferred: transferred ?? this.transferred,
    total: total ?? this.total,
    modified: modified,
    local: local ?? this.local,
    etag: etag ?? this.etag,
    overwrite: overwrite ?? this.overwrite,
    conflict: conflict ?? this.conflict,
    restarted: restarted ?? this.restarted,
    error: clearError ? null : (error ?? this.error),
    savedPath: savedPath ?? this.savedPath,
    autoResumed: autoResumed ?? this.autoResumed,
    mobileOk: mobileOk ?? this.mobileOk,
    folder: folder ?? this.folder,
  );
}

/// Aktarım kuyruğu: en fazla [maxConcurrent] eşzamanlı. Bağlantı kopunca
/// veya iptalde "duraklatıldı" (yarım dosya kalır, "Devam et" sürdürür);
/// diğer hatalarda "hata" ("Yeniden dene"); yükleme çakışmasında
/// "Üzerine yaz / Atla". Liste uygulama açıkken bellekte tutulur.
class TransfersNotifier extends Notifier<List<TransferItem>> {
  static const maxConcurrent = 2;
  static const _progressInterval = Duration(milliseconds: 100);

  final _handles = <int, TransferHandle>{};
  final _autoTimers = <int, Timer>{};

  /// Durdurulması istenenler. Tutamaç yokken (liste alınırken, dosya taşınırken) ya da son baytı
  /// gelmiş dosyada iptal etkisizdir; klasör sonraki dosyaya geçmeden buna bakar.
  final _stopping = <int>{};

  /// Yarım dosya yolu → onu yazan aktarım: aynı dosya iki satırdan birden inerse sıra beklenir.
  final _writing = <String, int>{};

  /// Mobil veriye geçildiği için durdurulan, henüz bitmemiş tutamaçlar.
  final _held = <int>{};
  Timer? _netTimer;
  var _netChecking = false;
  var _nextId = 1;

  @override
  List<TransferItem> build() {
    ref.onDispose(() {
      for (final h in _handles.values) {
        h.cancel();
      }
      for (final t in _autoTimers.values) {
        t.cancel();
      }
      _netTimer?.cancel();
    });
    return const [];
  }

  /// [mobileOk]: kullanıcı mobil veriye onay verdi. Verilmediyse aktarım ölçülü ağda başlamaz.
  int download(
    PairedAgent a,
    String remotePath,
    FsEntry entry, {
    bool mobileOk = false,
  }) => _add(
    TransferItem(
      id: _nextId++,
      agent: a,
      direction: TransferDirection.download,
      remotePath: remotePath,
      name: entry.name,
      status: TransferStatus.queued,
      total: entry.size,
      modified: entry.modified,
      mobileOk: mobileOk,
    ),
  );

  /// [remotePath] klasörünü alt klasörleriyle tek satırda indirir (ADR-0057).
  int downloadFolder(
    PairedAgent a,
    String remotePath,
    String name, {
    required bool showHidden,
    bool mobileOk = false,
  }) => _add(
    TransferItem(
      id: _nextId++,
      agent: a,
      direction: TransferDirection.download,
      remotePath: remotePath,
      name: name,
      status: TransferStatus.queued,
      mobileOk: mobileOk,
      folder: FolderJob(showHidden: showHidden),
    ),
  );

  int upload(
    PairedAgent a,
    PickedFile f,
    String remotePath, {
    bool mobileOk = false,
  }) => _add(
    TransferItem(
      id: _nextId++,
      agent: a,
      direction: TransferDirection.upload,
      remotePath: remotePath,
      name: f.name,
      status: TransferStatus.queued,
      total: f.file.existsSync() ? f.file.lengthSync() : null,
      local: f.file,
      mobileOk: mobileOk,
    ),
  );

  int _add(TransferItem t) {
    state = [...state, t];
    _pump();
    return t.id;
  }

  TransferItem? _get(int id) {
    for (final t in state) {
      if (t.id == id) return t;
    }
    return null;
  }

  void _set(int id, TransferItem Function(TransferItem) f) {
    state = [
      for (final t in state)
        if (t.id == id) f(t) else t,
    ];
  }

  /// Süren aktarımı durdurur (yarım dosya kalır) veya bekleyeni duraklatır.
  void cancel(int id) {
    final h = _handles[id];
    if (_get(id)?.status == TransferStatus.running) _stopping.add(id);
    if (h != null) {
      h.cancel(); // sonuç "duraklatıldı" olarak işlenir
    } else if (_get(id)?.status == TransferStatus.queued) {
      _set(id, (t) => t.copyWith(status: TransferStatus.paused));
    }
  }

  /// Duraklatılmış veya hatalı aktarımı yeniden kuyruğa alır.
  void resume(int id, {bool mobileOk = false}) =>
      _resume(id, auto: false, mobileOk: mobileOk);

  /// Aktarım başlarken ajanın **güncel** kaydı: panel bağlanırken birincil adres
  /// değişmiş olabilir (ör. evdeki IP'den Tailscale'e); eski adrese gidilmez.
  PairedAgent _agentOf(TransferItem t) =>
      ref
          .read(pairedAgentsProvider)
          .value
          ?.where((a) => a.deviceId == t.deviceId)
          .firstOrNull ??
      t.agent;

  /// Ajana yeniden bağlanınca: kopma yüzünden duraklayan aktarımları bir kez sürdürür.
  void resumeInterrupted(String deviceId) {
    for (final t in state) {
      if (t.deviceId == deviceId && t.interrupted && !t.autoResumed) {
        unawaited(_autoResume(t.id));
      }
    }
  }

  /// Aktarımın HTTP bağlantısı kopmayı kontrol oturumundan geç fark edebilir (TCP zaman
  /// aşımı): oturum çoktan yeniden bağlanmış, [resumeInterrupted] çağrılmış olur. O yüzden
  /// kopma yüzünden duraklayan aktarım, bağlantı ayaktaysa kısa beklemeyle bir kez
  /// sürdürülür. Yeniden bağlanma sürüyorsa bırakılır: bağlanınca [resumeInterrupted] sürdürür.
  void _scheduleAutoResume(int id) {
    final t = _get(id);
    if (t == null || !t.interrupted || t.autoResumed) return;
    _autoTimers.remove(id)?.cancel();
    _autoTimers[id] = Timer(ref.read(transferAutoResumeDelayProvider), () {
      _autoTimers.remove(id);
      if (!ref.mounted) return;
      final x = _get(id);
      if (x == null || ref.read(linkStatusProvider(x.deviceId)).reconnecting) {
        return;
      }
      unawaited(_autoResume(id));
    });
  }

  /// Kendiliğinden sürdürme hakkı yalnız gerçekten sürdürülünce harcanır: mobil veride bekleyen
  /// aktarım Wi‑Fi'ye dönülünce yine sürer.
  Future<void> _autoResume(int id) async {
    if (await ref.read(mobileDataAskProvider)()) return;
    if (!ref.mounted) return;
    final t = _get(id);
    if (t == null || !t.interrupted || t.autoResumed) return;
    _resume(id, auto: true);
  }

  /// Ağ, aktarım sürerken Wi‑Fi'den mobil veriye geçebilir ve bağlantı (ör. VPN üzerinden)
  /// kopmayabilir. Onaysız aktarım sürdükçe ya da mobil veri yüzünden bekledikçe ağ türüne
  /// aralıklarla bakılır: ölçülüyse durdurulur, değilse bekleyen sürdürülür.
  bool _watched(TransferItem t) =>
      (t.status == TransferStatus.running && !t.mobileOk) ||
      (t.interrupted && t.error is MobileDataHold && !t.autoResumed);

  void _watchNetwork() {
    if (_netTimer != null || !state.any(_watched)) return;
    _netTimer = Timer.periodic(
      ref.read(transferNetworkCheckProvider),
      (_) => unawaited(_checkNetwork()),
    );
  }

  Future<void> _checkNetwork() async {
    if (_netChecking) return;
    if (!state.any(_watched)) {
      _netTimer?.cancel();
      _netTimer = null;
      return;
    }
    _netChecking = true;
    final bool hold;
    try {
      hold = await ref.read(mobileDataAskProvider)();
    } finally {
      _netChecking = false;
    }
    if (!ref.mounted) return;
    for (final t in state.where(_watched).toList()) {
      if (t.status == TransferStatus.running) {
        final h = _handles[t.id];
        if (hold && (h != null || t.folder != null) && _held.add(t.id)) {
          _stopping.add(t.id);
          h?.cancel();
        }
      } else if (!hold &&
          !ref.read(linkStatusProvider(t.deviceId)).reconnecting) {
        _resume(t.id, auto: true);
      }
    }
  }

  void _resume(int id, {required bool auto, bool mobileOk = false}) {
    final t = _get(id);
    if (t == null ||
        t.status == TransferStatus.running ||
        t.status == TransferStatus.done) {
      return;
    }
    _set(
      id,
      (t) => t.copyWith(
        status: TransferStatus.queued,
        conflict: false,
        clearError: true,
        autoResumed: auto,
        mobileOk: mobileOk,
      ),
    );
    _pump();
  }

  /// Çakışan yüklemeyi üzerine yazarak yeniden başlatır.
  void overwrite(int id, {bool mobileOk = false}) {
    _set(id, (t) => t.copyWith(overwrite: true));
    resume(id, mobileOk: mobileOk);
  }

  /// Listeden kaldırır ("Atla" dahil); süren aktarım iptal edilir, bitmemiş
  /// indirmenin yarım dosyası silinir. Süren indirmede silme tutamaç bitince
  /// yapılır: istemci iptalden sonra son parçayı yazıp dosyayı kapatır (Windows'ta
  /// açık dosya silinemez, erken silinen dosya yeniden oluşur).
  void remove(int id) {
    final t = _get(id);
    if (t == null) return;
    final h = _handles.remove(id);
    h?.cancel();
    state = [
      for (final x in state)
        if (x.id != id) x,
    ];
    if (t.isDownload && t.status != TransferStatus.done) {
      final f = t.local;
      final writer = _writing[f?.path];
      if (writer != null && writer != id) {
        // başka satır aynı yarım dosyayı yazıyor
      } else if (h == null) {
        _deletePartial(f);
      } else {
        unawaited(
          h.done
              .then<void>((_) {}, onError: (_) {})
              .whenComplete(() => _deletePartial(f)),
        );
      }
    }
    _pump();
  }

  static void _deletePartial(File? f) {
    _deleteEtag(f);
    if (f == null) return;
    try {
      if (f.existsSync()) f.deleteSync();
    } catch (_) {
      // dosya kilitliyse kalır; uygulama önbelleği temizlenince gider
    }
  }

  /// Bitenleri listeden temizler.
  void clearFinished() {
    state = [
      for (final t in state)
        if (t.status != TransferStatus.done) t,
    ];
  }

  // ETag yan dosyası: uygulama kapanıp açılsa da yarım indirme sürer.
  static File _etagFile(File partial) => File('${partial.path}.etag');

  static String? _readEtag(File partial) {
    try {
      final f = _etagFile(partial);
      if (!partial.existsSync() || !f.existsSync()) return null;
      final v = f.readAsStringSync().trim();
      return v.isEmpty ? null : v;
    } catch (_) {
      return null;
    }
  }

  static void _writeEtag(File? partial, String etag) {
    if (partial == null) return;
    try {
      _etagFile(partial).writeAsStringSync(etag);
    } catch (_) {
      // yalnız devam kolaylığı; yazılamazsa indirme baştan sürer
    }
  }

  static void _deleteEtag(File? partial) {
    if (partial == null) return;
    try {
      final f = _etagFile(partial);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }

  void _pump() {
    var running = state.where((t) => t.status == TransferStatus.running).length;
    for (final t in state) {
      if (running >= maxConcurrent) break;
      if (t.status != TransferStatus.queued) continue;
      running++;
      _set(t.id, (t) => t.copyWith(status: TransferStatus.running));
      unawaited(t.folder == null ? _run(t.id) : _runFolder(t.id));
    }
    _watchNetwork();
  }

  /// Sıradaki aktarım beklerken ağ Wi‑Fi'den mobil veriye geçmiş olabilir: onaysızsa bekletir.
  Future<bool> _mayStart(int id) async {
    if (_get(id)!.mobileOk) return true;
    final hold = await ref.read(mobileDataAskProvider)();
    if (!ref.mounted || _get(id)?.status != TransferStatus.running) {
      return false;
    }
    if (!hold) return true;
    _set(
      id,
      (x) => x.copyWith(
        status: TransferStatus.paused,
        error: const MobileDataHold(),
      ),
    );
    _watchNetwork();
    return false;
  }

  /// Klasörü dosya dosya indirir. Durunca [FolderJob.next]'ten, yarım dosyanın kalanından sürer.
  Future<void> _runFolder(int id) async {
    bool gone() => !ref.mounted || _get(id) == null;
    void pause() => _set(
      id,
      (x) => x.copyWith(
        status: TransferStatus.paused,
        error: _held.contains(id) ? const MobileDataHold() : null,
      ),
    );
    void setJob(FolderJob Function(FolderJob) f) =>
        _set(id, (x) => x.copyWith(folder: f(x.folder!)));

    final sink = ref.read(downloadSinkProvider);
    try {
      if (!await _mayStart(id)) return;
      if (_get(id)!.folder!.files == null) {
        final found = await _listFolder(id, gone);
        if (gone()) return;
        if (found == null) return pause();
        _set(
          id,
          (x) => x.copyWith(
            total: found.files.fold<int>(0, (n, f) => n + f.entry.size),
            folder: x.folder!.copyWith(
              files: found.files,
              skipped: found.skipped,
            ),
          ),
        );
      }
      if (_get(id)!.folder!.target == null) {
        final target = await sink.createFolder(safeLocalName(_get(id)!.name));
        if (gone()) return;
        setJob((j) => j.copyWith(target: target));
      }
      while (true) {
        final job = _get(id)!.folder!;
        if (job.next == job.files!.length) break;
        if (_stopping.remove(id)) return pause();
        final f = job.files![job.next];
        var skipped = 0;
        try {
          if (!await _folderFile(id, f, job, sink, gone)) {
            if (!gone()) pause();
            return;
          }
        } on RcRemoteException catch (e) {
          if (gone()) return;
          if (!isSkippable(e)) rethrow;
          // Disk çıkarıldıysa ya da klasör silindiyse kalan dosyalar tek tek atlanmasın.
          if (e.code != RcErrorCode.permissionDenied) await _checkRoot(id);
          if (gone()) return;
          _deletePartial(_get(id)!.local);
          skipped = 1;
        }
        _release(id);
        if (gone()) return;
        final bytes = job.doneBytes + f.entry.size;
        _set(
          id,
          (x) => x.copyWith(
            transferred: bytes,
            // İlerledi: sonraki kopmada yine kendiliğinden sürer.
            autoResumed: false,
            folder: x.folder!.copyWith(
              next: job.next + 1,
              doneBytes: bytes,
              skipped: x.folder!.skipped + skipped,
            ),
          ),
        );
      }
      _set(
        id,
        (x) => x.copyWith(
          status: TransferStatus.done,
          transferred: x.total,
          savedPath: x.folder!.target,
        ),
      );
    } catch (e) {
      if (gone()) return;
      _set(
        id,
        (x) => x.copyWith(
          status:
              e is RcConnectionClosedException || e is RcUnreachableException
              ? TransferStatus.paused
              : TransferStatus.failed,
          error: _held.contains(id) ? const MobileDataHold() : e,
        ),
      );
      _scheduleAutoResume(id);
    } finally {
      _release(id);
      _handles.remove(id);
      _held.remove(id);
      _stopping.remove(id);
      if (ref.mounted) _pump();
    }
  }

  /// Klasörün dosyaları; durdurulursa null. Oturum, sayfa kapansa da liste bitene kadar açık kalır.
  Future<({List<FolderFile> files, int skipped})?> _listFolder(
    int id,
    bool Function() gone,
  ) async {
    final t = _get(id)!;
    return _withSession(
      t.deviceId,
      (s) => listFolder(
        list: (p) => s.fsList(p, showHidden: t.folder!.showHidden),
        join: s.fsJoin,
        root: t.remotePath,
        cancelled: () => gone() || _stopping.contains(id),
      ),
    );
  }

  /// İndirilen klasör karşıda hâlâ okunabiliyor mu; değilse hatasını verir.
  Future<void> _checkRoot(int id) {
    final t = _get(id)!;
    return _withSession(t.deviceId, (s) => s.fsList(t.remotePath));
  }

  Future<T> _withSession<T>(
    String deviceId,
    Future<T> Function(AgentSession) f,
  ) async {
    final session = ref.listen(
      agentSessionProvider(deviceId).future,
      (_, _) {},
    );
    try {
      return await f(await session.read());
    } finally {
      session.close();
    }
  }

  /// [partial]'ı yazma sırasını alır; beklerken durdurulduysa ya da kaldırıldıysa false.
  Future<bool> _claim(int id, File partial) async {
    while (true) {
      if (!ref.mounted || _get(id) == null || _stopping.contains(id)) {
        return false;
      }
      final writer = _writing[partial.path];
      if (writer == null || writer == id) break;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    _writing[partial.path] = id;
    return true;
  }

  void _release(int id) => _writing.removeWhere((_, w) => w == id);

  /// Klasörün tek dosyasını indirip yerine koyar; durdurulduysa false.
  Future<bool> _folderFile(
    int id,
    FolderFile f,
    FolderJob job,
    DownloadSink sink,
    bool Function() gone,
  ) async {
    final t = _get(id)!;
    final partial = await sink.partialFile(
      t.deviceId,
      f.remotePath,
      f.entry.size,
      f.entry.modified,
    );
    if (gone()) return false;
    _set(id, (x) => x.copyWith(local: partial));
    if (!await _claim(id, partial)) return false;
    final h = ref
        .read(transferGatewayProvider)
        .download(_agentOf(t), f.remotePath, partial, etag: _readEtag(partial));
    _handles[id] = h;
    DateTime? last;
    var etagSaved = false;
    final sub = h.progress.listen((p) {
      if (!etagSaved && h.currentEtag != null) {
        etagSaved = true;
        _writeEtag(partial, h.currentEtag!);
      }
      final now = DateTime.now();
      if (last != null && now.difference(last!) < _progressInterval) return;
      last = now;
      _set(id, (x) => x.copyWith(transferred: job.doneBytes + p.transferred));
    });
    try {
      if (!(await h.done).completed) return false;
    } finally {
      unawaited(sub.cancel());
      if (identical(_handles[id], h)) _handles.remove(id);
    }
    if (gone()) return false;
    _deleteEtag(partial);
    await sink.finishInFolder(
      partial,
      job.target!,
      f.subfolders,
      safeLocalName(f.entry.name),
    );
    return true;
  }

  Future<void> _run(int id) async {
    final gw = ref.read(transferGatewayProvider);
    var t = _get(id)!;
    TransferHandle? h;
    try {
      if (!await _mayStart(id)) return;
      t = _get(id)!;
      if (t.isDownload) {
        var partial = t.local;
        if (partial == null) {
          partial = await ref
              .read(downloadSinkProvider)
              .partialFile(
                t.deviceId,
                t.remotePath,
                t.total ?? 0,
                t.modified ?? DateTime.fromMillisecondsSinceEpoch(0),
              );
          if (!ref.mounted || _get(id) == null) return;
          _set(id, (x) => x.copyWith(local: partial));
        }
        if (!await _claim(id, partial)) {
          if (ref.mounted && _get(id) != null) {
            _set(id, (x) => x.copyWith(status: TransferStatus.paused));
          }
          return;
        }
        // Uygulama yeniden açıldıysa ETag yarım dosyanın yanındadır.
        final etag = t.etag ?? _readEtag(partial);
        h = gw.download(_agentOf(t), t.remotePath, partial, etag: etag);
      } else {
        h = gw.upload(
          _agentOf(t),
          t.local!,
          t.remotePath,
          overwrite: t.overwrite,
        );
      }
      _handles[id] = h;
      DateTime? last;
      var etagSaved = false;
      final handle = h;
      final sub = h.progress.listen((p) {
        if (t.isDownload && !etagSaved && handle.currentEtag != null) {
          etagSaved = true;
          _writeEtag(t.local ?? _get(id)?.local, handle.currentEtag!);
        }
        final now = DateTime.now();
        if (last != null && now.difference(last!) < _progressInterval) return;
        last = now;
        _set(id, (x) => x.copyWith(transferred: p.transferred, total: p.total));
      });
      try {
        final r = await h.done;
        if (!ref.mounted || _get(id) == null) return;
        t = _get(id)!;
        if (!r.completed) {
          _set(
            id,
            (x) => x.copyWith(
              status: TransferStatus.paused,
              etag: r.etag ?? h!.currentEtag,
              error: _held.contains(id) ? const MobileDataHold() : null,
            ),
          );
        } else {
          String? saved;
          if (t.isDownload) {
            _deleteEtag(t.local);
            saved = await ref
                .read(downloadSinkProvider)
                .finish(t.local!, safeLocalName(t.name));
            if (!ref.mounted || _get(id) == null) return;
          }
          _set(
            id,
            (x) => x.copyWith(
              status: TransferStatus.done,
              transferred: x.total ?? x.transferred,
              etag: r.etag,
              restarted: r.restarted,
              savedPath: saved,
            ),
          );
        }
      } finally {
        // Beklenmez: ilerleme aboneliğinin iptali sonucu etkilemez.
        unawaited(sub.cancel());
      }
    } catch (e) {
      if (!ref.mounted || _get(id) == null) return;
      final etag = h?.currentEtag;
      _set(
        id,
        (x) => switch (e) {
          RcTransferConflict() => x.copyWith(
            status: TransferStatus.failed,
            conflict: true,
            error: e,
          ),
          RcConnectionClosedException() ||
          RcUnreachableException() => x.copyWith(
            status: TransferStatus.paused,
            etag: etag,
            error: _held.contains(id) ? const MobileDataHold() : e,
          ),
          _ => x.copyWith(status: TransferStatus.failed, etag: etag, error: e),
        },
      );
      _scheduleAutoResume(id);
    } finally {
      _release(id);
      _handles.remove(id);
      _held.remove(id);
      _stopping.remove(id);
      if (ref.mounted) _pump();
    }
  }
}

/// Bağlantı ayaktayken kopma yüzünden duraklayan aktarımın kendiliğinden sürdürülmeden
/// önceki beklemesi (testlerde kısaltılır).
final transferAutoResumeDelayProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 2),
);

/// Aktarım sürerken ağ türüne bakma aralığı (testlerde kısaltılır).
final transferNetworkCheckProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 5),
);

final transfersProvider =
    NotifierProvider<TransfersNotifier, List<TransferItem>>(
      TransfersNotifier.new,
    );
