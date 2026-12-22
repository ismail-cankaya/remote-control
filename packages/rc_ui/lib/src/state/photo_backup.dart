import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import 'app_prefs.dart';
import 'files_providers.dart';

/// Telefondaki bir fotoğraf.
@immutable
class PhotoItem {
  const PhotoItem({
    required this.id,
    required this.name,
    required this.taken,
    required this.done,
  });
  final int id;
  final String name;
  final DateTime taken;

  /// Bu bilgisayara yedeklenmiş.
  final bool done;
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

  /// connection, unpaired, forbidden, folder, cancelled.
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

/// Telefonun fotoğraflarını okuyup yedekleyen taraf (Android `PhotoBackupChannel`, ADR-0049).
abstract interface class PhotoBackup {
  /// Fotoğrafları okuma izni.
  Future<bool> allowed();
  Future<bool> ask();

  /// Listeyi yeniden okur; (toplam, bu bilgisayara yedeklenmemiş).
  Future<(int, int)> scan(String deviceId);

  /// Son okunan listeden bir sayfa, yeniden eskiye.
  Future<List<PhotoItem>> page(String deviceId, int offset, int limit);
  Future<Uint8List?> thumbnail(int id);

  /// [ids] null: yedeklenmemişlerin hepsi. Süren yedekleme varsa false.
  Future<bool> start(PairedAgent agent, String folder, List<int>? ids);
  Future<void> cancel();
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
  Future<bool> ask() async => await _m.invokeMethod<bool>('ask') ?? false;

  @override
  Future<(int, int)> scan(String deviceId) async {
    final r = await _m.invokeMapMethod<String, Object?>('scan', {
      'deviceId': deviceId,
    });
    return (r!['total']! as int, r['missing']! as int);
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
        ),
    ];
  }

  @override
  Future<Uint8List?> thumbnail(int id) =>
      _m.invokeMethod<Uint8List>('thumbnail', {'id': id});

  @override
  Future<bool> start(PairedAgent agent, String folder, List<int>? ids) async =>
      await _m.invokeMethod<bool>('start', {
        ...backupTargetJson(agent, folder),
        'ids': ids,
      }) ??
      false;

  @override
  Future<void> cancel() => _m.invokeMethod<void>('cancel');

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

/// Fotoğraf okuma izni ve sayılar; izin yoksa null.
final photoScanProvider = FutureProvider.autoDispose
    .family<(int, int)?, String>((ref, deviceId) async {
      final b = ref.watch(photoBackupProvider);
      if (b == null || !await b.allowed()) return null;
      return b.scan(deviceId);
    }, retry: (_, _) => null);

/// Küçük resimler; ekrandan çıkan bırakılır.
final photoThumbnailProvider = FutureProvider.autoDispose
    .family<Uint8List?, int>(
      (ref, id) => ref.watch(photoBackupProvider)!.thumbnail(id),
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
