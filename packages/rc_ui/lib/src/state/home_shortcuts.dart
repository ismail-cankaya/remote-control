import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../nav/device_sections.dart';
import '../nav/nav_state.dart';
import 'photo_backup.dart' show backupTargetJson;
import 'providers.dart';

/// Ana ekran kısayolunun uygulamada açtığı yer. [deviceId]: seçili bilgisayar.
typedef HomeShortcutOpen = ({bool input, String? deviceId});

/// Telefonun ana ekran aracı ve hızlı ayar düğmeleri (Android `HomeShortcutsChannel`, ADR-0058).
/// İstekleri Android gönderir; burada yalnız hangi bilgisayar olduğu seçilir.
abstract interface class HomeShortcuts {
  /// Kısayolların yönettiği bilgisayar; seçilmemişse null.
  Future<String?> target();

  /// Null seçimi ve saklanan kimliği siler.
  Future<void> choose(PairedAgent? agent, ClientIdentity me);

  /// Eşleşmelerin güncel hali; listede olmayan bilgisayarın seçimi silinir.
  Future<void> sync(List<PairedAgent> agents);

  /// Uygulama kısayoldan açıldıkça çağrılır; dinlemeden önceki açılış da bildirilir.
  void listen(void Function(HomeShortcutOpen) onOpen);
}

class ChannelHomeShortcuts implements HomeShortcuts {
  const ChannelHomeShortcuts();
  static const _m = MethodChannel('rc/homeShortcuts');

  static Map<String, Object?> _json(PairedAgent a) => {
    ...backupTargetJson(a, ''),
    'name': a.displayName,
    'bluetoothAddress': a.bluetoothAddress,
  };

  @override
  Future<String?> target() => _m.invokeMethod<String>('target');

  @override
  Future<void> choose(PairedAgent? agent, ClientIdentity me) =>
      _m.invokeMethod<void>(
        'choose',
        agent == null
            ? null
            : {..._json(agent), 'clientId': me.clientId, 'clientName': me.name},
      );

  @override
  Future<void> sync(List<PairedAgent> agents) => _m.invokeMethod<void>('sync', {
    'agents': [for (final a in agents) _json(a)],
  });

  @override
  void listen(void Function(HomeShortcutOpen) onOpen) {
    Future<void> take() async {
      final m = await _m.invokeMapMethod<String, Object?>('take');
      if (m == null) return;
      onOpen((input: m['page'] == 'input', deviceId: m['deviceId'] as String?));
    }

    _m.setMethodCallHandler((c) async {
      if (c.method == 'opened') await take();
    });
    unawaited(take().catchError((Object _) {}));
  }
}

/// Telefonda [ChannelHomeShortcuts]; null: bu cihazda ana ekran kısayolu yok (masaüstü).
final homeShortcutsProvider = Provider<HomeShortcuts?>((_) => null);

final homeShortcutTargetProvider = FutureProvider.autoDispose<String?>((
  ref,
) async {
  // Eşleşme değişince seçim de değişmiş olabilir.
  ref.watch(pairedAgentsProvider);
  return ref.watch(homeShortcutsProvider)?.target();
}, retry: (_, _) => null);

/// Uygulama açıkken eşleşmeleri kısayollara bildirir. Telefon kabuğu dinler.
final homeShortcutsSyncProvider = Provider<void>((ref) {
  final shortcuts = ref.watch(homeShortcutsProvider);
  if (shortcuts == null) return;
  ref.listen(pairedAgentsProvider, fireImmediately: true, (_, next) {
    if (next case AsyncData(:final value) when !next.isLoading) {
      unawaited(shortcuts.sync(ownAgents(value)).catchError((Object _) {}));
    }
  });
});

/// Kısayolun istediği sayfaya gider: seçili bilgisayarın fare ekranı ya da bilgisayar seçimi.
Future<void> openFromHomeShortcut(
  ProviderContainer container,
  HomeShortcutOpen open,
) async {
  final agents = ownAgents(await container.read(pairedAgentsProvider.future));
  final nav = container.read(navProvider.notifier);
  final id = open.deviceId;
  if (open.input && agents.any((a) => a.deviceId == id)) {
    nav.openDevice(id!, section: DeviceSection.input);
    return;
  }
  final pcs = agents.where((a) => a.platform != 'android').toList();
  if (pcs.isEmpty) {
    nav.closeDevice(); // eşleştirme Cihazlar'dadır
    return;
  }
  nav.openSettings(
    SettingsSection.devices,
    deviceId: id ?? (pcs.length == 1 ? pcs.single.deviceId : null),
  );
}
