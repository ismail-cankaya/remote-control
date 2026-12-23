import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import 'panel_providers.dart';
import 'photo_backup.dart' show backupTargetJson;
import 'providers.dart';

/// Bilgisayarın telefona bildirebildiği olaylar (protokol §13).
enum PcAlertKind { disk, battery, job, rule }

/// Açık uyarılar. [error]: unpaired ya da old (ajan uyarı vermiyor).
typedef PcAlertState = ({Set<PcAlertKind> kinds, String? error});

/// Uyarıları dinleyen taraf (Android `PcAlertsChannel`, ADR-0050).
abstract interface class PcAlerts {
  Future<PcAlertState> get(String deviceId);

  /// Boş küme dinlemeyi kapatır.
  Future<void> set(PairedAgent agent, Set<PcAlertKind> kinds);

  /// Bildirim izni; gerekiyorsa sorar.
  Future<bool> ask();

  /// Eşleşmelerin güncel hali; listede olmayan bilgisayar dinlenmez.
  Future<void> sync(List<PairedAgent> agents);
}

class ChannelPcAlerts implements PcAlerts {
  const ChannelPcAlerts();
  static const _m = MethodChannel('rc/pcAlerts');

  static Map<String, Object?> _json(PairedAgent a) => {
    ...backupTargetJson(a, ''),
    'name': a.displayName,
    'bluetoothAddress': a.bluetoothAddress,
  };

  @override
  Future<PcAlertState> get(String deviceId) async {
    final m = await _m.invokeMapMethod<String, Object?>('get', {
      'deviceId': deviceId,
    });
    final names = m?['kinds'] as List<Object?>? ?? const [];
    return (
      kinds: {
        for (final k in PcAlertKind.values)
          if (names.contains(k.name)) k,
      },
      error: m?['error'] as String?,
    );
  }

  @override
  Future<void> set(PairedAgent agent, Set<PcAlertKind> kinds) =>
      _m.invokeMethod<void>('set', {
        ..._json(agent),
        'kinds': [for (final k in kinds) k.name],
      });

  @override
  Future<bool> ask() async => await _m.invokeMethod<bool>('ask') ?? false;

  @override
  Future<void> sync(List<PairedAgent> agents) => _m.invokeMethod<void>('sync', {
    'agents': [for (final a in agents) _json(a)],
  });
}

/// Telefonda [ChannelPcAlerts]; null: bu cihaz uyarı dinlemez (masaüstü).
final pcAlertsProvider = Provider<PcAlerts?>((_) => null);

final pcAlertStateProvider = FutureProvider.autoDispose
    .family<PcAlertState?, String>(
      (ref, id) async => ref.watch(pcAlertsProvider)?.get(id),
      retry: (_, _) => null,
    );

/// Bitişi izlenen işlemlerin PID'leri.
final watchedProcessesProvider = FutureProvider.autoDispose
    .family<Set<int>, String>((ref, id) async {
      final s = await ref.watch(agentSessionProvider(id).future);
      return s.watchProcess();
    }, retry: (_, _) => null);

/// Uygulama açıkken eşleşmeleri dinleyiciye bildirir. Telefon kabuğu dinler.
final pcAlertsSyncProvider = Provider<void>((ref) {
  final alerts = ref.watch(pcAlertsProvider);
  if (alerts == null) return;
  ref.listen(pairedAgentsProvider, fireImmediately: true, (_, next) {
    if (next case AsyncData(:final value) when !next.isLoading) {
      unawaited(alerts.sync(value).catchError((Object _) {}));
    }
  });
});
