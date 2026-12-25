import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import 'photo_backup.dart' show backupTargetJson;
import 'providers.dart';

/// Eşitlenen bir klasör çifti ve son sonucu (ADR-0095).
@immutable
class SyncFolder {
  const SyncFolder({
    required this.id,
    required this.local,
    required this.remote,
    this.auto = false,
    this.lastAt,
    this.sent = 0,
    this.received = 0,
    this.trashed = 0,
    this.conflicts = 0,
    this.failed = 0,
    this.skipped = 0,
    this.error,
    this.ask = 0,
  });

  factory SyncFolder.fromJson(Map<Object?, Object?> m) => SyncFolder(
    id: m['id']! as String,
    local: m['local']! as String,
    remote: m['remote']! as String,
    auto: m['auto'] == true,
    lastAt: switch (m['lastAt']) {
      final int v when v > 0 => DateTime.fromMillisecondsSinceEpoch(v),
      _ => null,
    },
    sent: m['sent']! as int,
    received: m['received']! as int,
    trashed: m['trashed']! as int,
    conflicts: m['conflicts']! as int,
    failed: m['failed']! as int,
    skipped: m['skipped']! as int,
    error: m['error'] as String?,
    ask: m['ask']! as int,
  );

  final String id;

  /// Telefondaki ve bilgisayardaki klasör.
  final String local, remote;

  /// Ev ağında kendiliğinden.
  final bool auto;
  final DateTime? lastAt;
  final int sent, received, trashed, conflicts, failed, skipped;

  /// connection, unpaired, forbidden, folder, local, no_space, phone_space, too_many,
  /// mass_delete, access, cancelled.
  final String? error;

  /// `mass_delete`: onay bekleyen silme sayısı.
  final int ask;
}

/// Süren ya da son biten eşitleme; [id] çiftindir.
@immutable
class SyncStatus {
  const SyncStatus({
    required this.id,
    this.total = 0,
    this.done = 0,
    this.name = '',
    this.fraction = 0,
    this.finished = false,
  });
  final String id;
  final int total, done;
  final String name;
  final double fraction;
  final bool finished;

  static SyncStatus? fromEvent(Object? e) => switch (e) {
    {
      'id': final String id,
      'total': final int total,
      'done': final int done,
      'name': final String name,
      'fraction': final num fraction,
      'finished': final bool finished,
    } =>
      SyncStatus(
        id: id,
        total: total,
        done: done,
        name: name,
        fraction: fraction.toDouble(),
        finished: finished,
      ),
    _ => null,
  };
}

/// Telefonun klasör eşitlemesi (Android `FolderSyncChannel`).
abstract interface class FolderSync {
  /// Bütün dosyalara erişim izni; [ask] sistemin izin sayfasını açar.
  Future<bool> allowed();
  Future<void> ask();

  /// Telefondaki klasörü seçtirir; vazgeçilirse null. Diskte yolu olmayan klasörde
  /// [PlatformException] (`unsupported`).
  Future<String?> pick();
  Future<List<SyncFolder>> list(String deviceId);

  /// Eklenemezse nedeni: access, overlap, whole.
  Future<String?> add(PairedAgent agent, String local, String remote);

  /// Dosyalara dokunmaz.
  Future<void> remove(String id);

  /// Açılamazsa nedeni: wifi, away.
  Future<String?> setAuto(String id, {required bool on});

  /// [mass]: toplu silme onaylandı. [restore]: silinenler karşıdan geri kopyalanır.
  Future<void> run(String id, {bool mass = false, bool restore = false});
  Future<void> cancel();

  /// Eşleşmelerin güncel hâli; listede olmayan bilgisayarın çiftleri silinir.
  Future<void> sync(List<PairedAgent> agents);
  Stream<SyncStatus?> get progress;
}

class ChannelFolderSync implements FolderSync {
  const ChannelFolderSync();
  static const _m = MethodChannel('rc/folderSync');
  static const _e = EventChannel('rc/folderSync/progress');

  @override
  Future<bool> allowed() async =>
      await _m.invokeMethod<bool>('allowed') ?? false;
  @override
  Future<void> ask() => _m.invokeMethod<void>('ask');
  @override
  Future<String?> pick() => _m.invokeMethod<String>('pick');

  @override
  Future<List<SyncFolder>> list(String deviceId) async => [
    for (final m in (await _m.invokeListMethod<Map<Object?, Object?>>('list', {
      'deviceId': deviceId,
    }))!)
      SyncFolder.fromJson(m),
  ];

  @override
  Future<String?> add(PairedAgent agent, String local, String remote) =>
      _m.invokeMethod<String>('add', {
        ...backupTargetJson(agent, remote),
        'local': local,
      });

  @override
  Future<void> remove(String id) => _m.invokeMethod<void>('remove', {'id': id});

  @override
  Future<String?> setAuto(String id, {required bool on}) =>
      _m.invokeMethod<String>('auto', {'id': id, 'on': on});

  @override
  Future<void> run(String id, {bool mass = false, bool restore = false}) => _m
      .invokeMethod<void>('run', {'id': id, 'mass': mass, 'restore': restore});

  @override
  Future<void> cancel() => _m.invokeMethod<void>('cancel');

  @override
  Future<void> sync(List<PairedAgent> agents) => _m.invokeMethod<void>('sync', {
    'agents': [for (final a in agents) backupTargetJson(a, '')],
  });

  @override
  Stream<SyncStatus?> get progress =>
      _e.receiveBroadcastStream().map(SyncStatus.fromEvent);
}

/// Telefonda [ChannelFolderSync]; masaüstünde null.
final folderSyncProvider = Provider<FolderSync?>((_) => null);

final syncStatusProvider = StreamProvider<SyncStatus?>(
  (ref) =>
      ref.watch(folderSyncProvider)?.progress ?? const Stream<Never>.empty(),
);

/// Bir bilgisayarla eşitlenen klasörler; bir eşitleme bitince yeniden okunur.
final syncFoldersProvider = FutureProvider.autoDispose
    .family<List<SyncFolder>, String>((ref, deviceId) async {
      ref.listen(syncStatusProvider, (_, next) {
        if (next.value?.finished == true) ref.invalidateSelf();
      });
      return await ref.watch(folderSyncProvider)?.list(deviceId) ?? const [];
    }, retry: (_, _) => null);

/// Eşleşmelerin token ve adreslerini eşitlemeye bildirir; telefon kabuğu dinler.
final folderSyncAgentsProvider = Provider<void>((ref) {
  final s = ref.watch(folderSyncProvider);
  if (s == null) return;
  ref.listen(pairedAgentsProvider, fireImmediately: true, (_, next) {
    if (next case AsyncData(:final value) when !next.isLoading) {
      unawaited(s.sync(ownAgents(value)).catchError((Object _) {}));
    }
  });
});
