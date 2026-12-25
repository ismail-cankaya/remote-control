import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import 'app_prefs.dart';
import 'files_providers.dart';
import 'providers.dart';

/// Telefondaki bir fotoğraf ya da video.
@immutable
class PhotoItem {
  const PhotoItem({
    required this.id,
    required this.name,
    required this.taken,
    required this.done,
    this.video = false,
  });
  final int id;
  final String name;
  final DateTime taken;

  /// Bu bilgisayara yedeklenmiş.
  final bool done;
  final bool video;
}

/// Telefondaki dosyaların sayımı. [pending]: başlatılıp bitmemiş yedeğin kalanı.
typedef PhotoCounts = ({int total, int missing, int pending});

/// Bilgisayara kopyalanmış bir dosya.
@immutable
class BackupRecord {
  const BackupRecord({
    required this.name,
    required this.size,
    required this.path,
    required this.at,
  });
  final String name;
  final int size;

  /// Bilgisayardaki tam yol.
  final String path;
  final DateTime at;
}

/// Süren ya da son biten yedekleme.
@immutable
class BackupStatus {
  const BackupStatus({
    required this.deviceId,
    required this.total,
    this.done = 0,
    this.failed = 0,
    this.name = '',
    this.fraction = 0,
    this.finished = false,
    this.error,
  });
  final String? deviceId;
  final int total, done, failed;
  final String name;

  /// Süren dosyanın gönderilen kısmı.
  final double fraction;
  final bool finished;

  /// connection, unpaired, forbidden, folder, no_space, cancelled.
  final String? error;

  static BackupStatus? fromEvent(Object? e) {
    if (e is! Map) return null;
    int n(String k) => switch (e[k]) {
      final int v => v,
      _ => 0,
    };
    String? s(String k) => switch (e[k]) {
      final String v => v,
      _ => null,
    };
    return BackupStatus(
      deviceId: s('deviceId'),
      total: n('total'),
      done: n('done'),
      failed: n('failed'),
      name: s('name') ?? '',
      fraction: switch (e['fraction']) {
        final num v => v.toDouble(),
        _ => 0,
      },
      finished: e['finished'] == true,
      error: s('error'),
    );
  }
}

/// Ev ağında otomatik yedeğin durumu; kapalıysa kayıt yoktur (null).
@immutable
class AutoBackupState {
  const AutoBackupState({
    required this.allFolders,
    this.videos = false,
    this.lastAt,
    this.lastDone = 0,
    this.lastError,
  });

  /// Kamera dışındaki klasörler de.
  final bool allFolders;
  final bool videos;
  final DateTime? lastAt;
  final int lastDone;

  /// [BackupStatus.error] değerleri, access ya da partly.
  final String? lastError;
}

/// Telefonun fotoğraflarını okuyup yedekleyen taraf (Android `PhotoBackupChannel`, ADR-0049).
abstract interface class PhotoBackup {
  /// Fotoğrafları okuma izni.
  Future<bool> allowed();
  Future<bool> ask({bool videos = false});

  /// Listeyi yeniden okur.
  Future<PhotoCounts> scan(String deviceId, {required bool videos});

  /// Son okunan listeden bir sayfa, yeniden eskiye.
  Future<List<PhotoItem>> page(String deviceId, int offset, int limit);
  Future<Uint8List?> thumbnail(int id, {required bool video});

  /// Son kopyalananlar, yeniden eskiye (en çok 500).
  Future<List<BackupRecord>> history(String deviceId);

  /// [resume]: yarım kalan yedeğin kalanı. Yoksa [ids]; null: yedeklenmemişlerin hepsi. Süren
  /// yedekleme varsa false.
  Future<bool> start(
    PairedAgent agent,
    String folder, {
    List<int>? ids,
    required bool videos,
    bool resume = false,
  });
  Future<void> cancel();

  Future<AutoBackupState?> auto(String deviceId);

  /// Açar ya da ayarını değiştirir. Açılamazsa nedeni: access, wifi, away.
  Future<String?> setAuto(
    PairedAgent agent,
    String folder, {
    required bool allFolders,
    required bool videos,
  });
  Future<void> autoOff(String deviceId);

  /// Eşleşmelerin güncel hali; listede olmayanın otomatik yedeği silinir.
  Future<void> syncAuto(List<PairedAgent> agents);
  Stream<BackupStatus?> get progress;
}

class ChannelPhotoBackup implements PhotoBackup {
  const ChannelPhotoBackup();
  static const _m = MethodChannel('rc/photoBackup');
  static const _e = EventChannel('rc/photoBackup/progress');

  @override
  Future<bool> allowed() async =>
      await _m.invokeMethod<bool>('allowed') ?? false;
  @override
  Future<bool> ask({bool videos = false}) async =>
      await _m.invokeMethod<bool>('ask', {'videos': videos}) ?? false;

  @override
  Future<PhotoCounts> scan(String deviceId, {required bool videos}) async {
    final r = await _m.invokeMapMethod<String, Object?>('scan', {
      'deviceId': deviceId,
      'videos': videos,
    });
    return (
      total: r!['total']! as int,
      missing: r['missing']! as int,
      pending: r['pending']! as int,
    );
  }

  @override
  Future<List<PhotoItem>> page(String deviceId, int offset, int limit) async {
    final r = await _m.invokeListMethod<Map<Object?, Object?>>('page', {
      'deviceId': deviceId,
      'offset': offset,
      'limit': limit,
    });
    return [
      for (final m in r!)
        PhotoItem(
          id: m['id']! as int,
          name: m['name']! as String,
          taken: DateTime.fromMillisecondsSinceEpoch(m['taken']! as int),
          done: m['done'] == true,
          video: m['video'] == true,
        ),
    ];
  }

  @override
  Future<Uint8List?> thumbnail(int id, {required bool video}) =>
      _m.invokeMethod<Uint8List>('thumbnail', {'id': id, 'video': video});

  @override
  Future<List<BackupRecord>> history(String deviceId) async {
    final r = await _m.invokeListMethod<Map<Object?, Object?>>('history', {
      'deviceId': deviceId,
    });
    return [
      for (final m in r!)
        BackupRecord(
          name: m['name']! as String,
          size: m['size']! as int,
          path: m['path']! as String,
          at: DateTime.fromMillisecondsSinceEpoch(m['at']! as int),
        ),
    ];
  }

  @override
  Future<bool> start(
    PairedAgent agent,
    String folder, {
    List<int>? ids,
    required bool videos,
    bool resume = false,
  }) async =>
      await _m.invokeMethod<bool>('start', {
        ...backupTargetJson(agent, folder),
        'ids': ids,
        'videos': videos,
        'resume': resume,
      }) ??
      false;

  @override
  Future<void> cancel() => _m.invokeMethod<void>('cancel');

  @override
  Future<AutoBackupState?> auto(String deviceId) async {
    final m = await _m.invokeMapMethod<String, Object?>('auto', {
      'deviceId': deviceId,
    });
    if (m == null) return null;
    final at = m['lastAt']! as int;
    return AutoBackupState(
      allFolders: m['allFolders'] == true,
      videos: m['videos'] == true,
      lastAt: at == 0 ? null : DateTime.fromMillisecondsSinceEpoch(at),
      lastDone: m['lastDone']! as int,
      lastError: m['lastError'] as String?,
    );
  }

  @override
  Future<String?> setAuto(
    PairedAgent agent,
    String folder, {
    required bool allFolders,
    required bool videos,
  }) => _m.invokeMethod<String>('autoSet', {
    ...backupTargetJson(agent, folder),
    'allFolders': allFolders,
    'videos': videos,
  });

  @override
  Future<void> autoOff(String deviceId) =>
      _m.invokeMethod<void>('autoOff', {'deviceId': deviceId});

  @override
  Future<void> syncAuto(List<PairedAgent> agents) =>
      _m.invokeMethod<void>('autoSync', {
        'agents': [for (final a in agents) backupTargetJson(a, '')],
      });

  @override
  Stream<BackupStatus?> get progress =>
      _e.receiveBroadcastStream().map(BackupStatus.fromEvent);
}

Map<String, Object?> backupTargetJson(PairedAgent a, String folder) => {
  'deviceId': a.deviceId,
  'hosts': [
    for (final x in a.addresses) {'host': x.host, 'port': x.port},
  ],
  'fingerprint': a.fingerprint,
  'token': a.token,
  'folder': folder,
};

/// Telefonda [ChannelPhotoBackup]; null: bu cihazda fotoğraf yedeği yok (masaüstü).
final photoBackupProvider = Provider<PhotoBackup?>((_) => null);

final backupStatusProvider = StreamProvider<BackupStatus?>(
  (ref) =>
      ref.watch(photoBackupProvider)?.progress ?? const Stream<Never>.empty(),
);

final autoBackupProvider = FutureProvider.autoDispose
    .family<AutoBackupState?, String>(
      (ref, id) async => ref.watch(photoBackupProvider)?.auto(id),
      retry: (_, _) => null,
    );

/// Uygulama açıkken eşleşmelerin token ve adreslerini otomatik yedeğe bildirir; eşleşmesi
/// silinen bilgisayarın yedeği kapanır. Telefon kabuğu dinler.
final autoBackupSyncProvider = Provider<void>((ref) {
  final b = ref.watch(photoBackupProvider);
  if (b == null) return;
  ref.listen(pairedAgentsProvider, fireImmediately: true, (_, next) {
    if (next case AsyncData(:final value) when !next.isLoading) {
      unawaited(b.syncAuto(ownAgents(value)).catchError((Object _) {}));
    }
  });
});

/// Fotoğraf okuma izni ve sayılar; izin yoksa null.
final photoScanProvider = FutureProvider.autoDispose
    .family<PhotoCounts?, String>((ref, deviceId) async {
      final b = ref.watch(photoBackupProvider);
      final videos = ref.watch(appPrefsProvider.select((p) => p.backupVideos));
      if (b == null || !await b.allowed()) return null;
      return b.scan(deviceId, videos: videos);
    }, retry: (_, _) => null);

/// Küçük resimler; ekrandan çıkan bırakılır.
final photoThumbnailProvider = FutureProvider.autoDispose
    .family<Uint8List?, (int id, bool video)>(
      (ref, k) => ref.watch(photoBackupProvider)!.thumbnail(k.$1, video: k.$2),
      retry: (_, _) => null,
    );

final backupHistoryProvider = FutureProvider.autoDispose
    .family<List<BackupRecord>, String>(
      (ref, id) => ref.watch(photoBackupProvider)!.history(id),
      retry: (_, _) => null,
    );

/// Bilgisayardaki yedek klasörü: kullanıcının seçtiği, yoksa Resimler (ya da Belgeler)
/// içinde "Telefon yedeği".
final backupFolderProvider = FutureProvider.autoDispose.family<String, String>((
  ref,
  deviceId,
) async {
  final chosen = ref.watch(
    appPrefsProvider.select((p) => p.backupFolders[deviceId]),
  );
  if (chosen != null) return chosen;
  final roots = (await ref.watch(fsRootsProvider(deviceId).future)).roots;
  FsRoot? of(FsRootKind k) => roots.where((r) => r.kind == k).firstOrNull;
  final base =
      of(FsRootKind.pictures) ?? of(FsRootKind.documents) ?? roots.first;
  return joinWindows(base.path, 'Telefon yedeği');
}, retry: (_, _) => null);

String joinWindows(String folder, String name) =>
    folder.endsWith(r'\') ? '$folder$name' : '$folder\\$name';
