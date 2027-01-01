import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Telefondaki ajanın durumu (`agent.status`).
class AgentStatus {
  const AgentStatus({
    required this.running,
    required this.port,
    required this.connections,
  });
  final bool running;
  final int port;

  /// Eşleşmiş bağlı kumanda sayısı.
  final int connections;
}

/// Ajan izinlerinin kanal adları (protocol/README.md §5.2 `permissions`), ekrandaki sırayla.
const agentPermissionNames = [
  'accessibility',
  'allFiles',
  'notificationPolicy',
  'batteryOptimization',
  'notifications',
];

/// Telefonun ekran paylaşımı ayarları (ADR-0030 §1, ADR-0031); ikisi de varsayılan kapalı.
class ScreenShareSettings {
  const ScreenShareSettings({
    required this.keepSharing,
    required this.autoConsent,
  });

  /// "Ekran paylaşımını açık tut".
  final bool keepSharing;

  /// "Ekran kaydı onayını otomatik ver".
  final bool autoConsent;

  factory ScreenShareSettings.fromJson(Map<String, Object?> j) =>
      ScreenShareSettings(
        keepSharing: j['keepSharing'] == true,
        autoConsent: j['autoConsent'] == true,
      );
}

/// Bildirim paylaşımının durumu (ADR-0039); anahtar varsayılan kapalı.
class NotificationShareSettings {
  const NotificationShareSettings({
    required this.enabled,
    required this.access,
    this.actions = false,
    this.calls = false,
    this.callActions = false,
  });
  final bool enabled;

  /// "Gelen aramaları paylaş" (ADR-0060); [enabled]'dan bağımsızdır.
  final bool calls;

  /// "Bilgisayardan yanıtlama" (ADR-0091).
  final bool callActions;

  /// Bilgisayardan yanıta izin (ADR-0051).
  final bool actions;

  /// Android'in "bildirim erişimi" verilmiş mi.
  final bool access;

  factory NotificationShareSettings.fromJson(Map<String, Object?> j) =>
      NotificationShareSettings(
        enabled: j['enabled'] == true,
        access: j['access'] == true,
        actions: j['actions'] == true,
        calls: j['calls'] == true,
        callActions: j['callActions'] == true,
      );
}

/// Bildirimi paylaşılabilen bir uygulama; [muted]: kullanıcı kapatmış.
class NotificationApp {
  const NotificationApp(this.package, this.label, {this.muted = false});
  final String package;
  final String label;
  final bool muted;
}

/// Telefondaki ajanın denetimi (açma/kapama, izinler, ekran paylaşımı ayarları); testlerde
/// sahtesiyle değiştirilir.
abstract class AgentControl {
  Future<AgentStatus> status();
  Future<void> setEnabled(bool enabled);

  /// İzin adı → verildi mi ([agentPermissionNames]).
  Future<Map<String, bool>> permissions();

  /// İlgili Ayarlar ekranını açar veya izni ister.
  Future<void> openPermission(String name);

  Future<ScreenShareSettings> screenSettings();

  /// Verilen alanları değiştirir; güncel ayarları döner.
  Future<ScreenShareSettings> setScreenSettings({
    bool? keepSharing,
    bool? autoConsent,
  });

  /// "Pano paylaşımı" anahtarı (ADR-0038): kumanda bu telefonun panosuna yazabilir.
  Future<bool> clipboardAllowed();
  Future<bool> setClipboardAllowed(bool allowed);

  /// "Telefonumu bul" anahtarı (ADR-0054): kumanda bu telefonu çaldırabilir.
  Future<bool> findAllowed();
  Future<bool> setFindAllowed(bool allowed);

  /// Bildirim paylaşımı; Android erişimi `openPermission('notificationAccess')` ile istenir.
  Future<NotificationShareSettings> notificationSettings();
  Future<NotificationShareSettings> setNotificationSharing(bool enabled);
  Future<void> setNotificationActions(bool enabled);
  Future<void> setCallSharing(bool enabled);
  Future<void> setCallActions(bool enabled);
  Future<List<NotificationApp>> notificationApps();
  Future<void> setNotificationMuted(String package, bool muted);
  Stream<void> get statusChanged;
  Stream<void> get permissionsChanged;
}

/// Kotlin `AgentChannel` ile konuşur: MethodChannel `io.rcontrol.mobile/agent` +
/// EventChannel `io.rcontrol.mobile/agent/events`. Yönetim çağrıları (`admin.*`) ve olaylar
/// JSON dizgisi olarak taşınır (§5.3 ile aynı ad ve biçim); ajan hatası [RcRemoteException].
class AgentChannel implements AgentControl {
  AgentChannel({MethodChannel? methods, Stream<Object?>? events})
    : _m = methods ?? const MethodChannel('io.rcontrol.mobile/agent'),
      _raw =
          events ??
          const EventChannel('io.rcontrol.mobile/agent/events')
              .receiveBroadcastStream();

  final MethodChannel _m;
  final Stream<Object?> _raw;

  /// Tüm olaylar (`admin.*`, `agent.statusChanged`, `agent.permissionsChanged`).
  late final Stream<RcEvent> events = _raw
      .map((e) => jsonDecode(e as String))
      .where((e) => e is Map && e['event'] is String)
      .map(
        (e) => RcEvent(
          (e as Map)['event'] as String,
          (e['data'] as Map?)?.cast<String, Object?>() ?? const {},
        ),
      )
      .asBroadcastStream();

  Future<T?> _invoke<T>(String method, [Object? args]) async {
    try {
      return await _m.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      // Kotlin hata ayrıntısını (`reason`, kalan deneme) JSON dizgisi olarak verir.
      final d = e.details;
      throw RcRemoteException(
        e.code,
        e.message ?? e.code,
        d is String ? jsonDecode(d) : d,
      );
    }
  }

  /// `admin.*` çağrısı; sonuç JSON.
  Future<Object?> admin(String method, [Map<String, Object?>? params]) async {
    final r = await _invoke<String>(
      'admin',
      jsonEncode({'method': method, 'params': params ?? const {}}),
    );
    return r == null ? null : jsonDecode(r);
  }

  Future<Map<String, Object?>> _json(String method, [Object? args]) async =>
      (jsonDecode(await _invoke<String>(method, args) ?? '{}') as Map)
          .cast<String, Object?>();

  /// Etkin ağ ölçülü mü (mobil veri)?
  Future<bool> metered() async =>
      await _invoke<bool>('network.metered') ?? true;

  @override
  Future<AgentStatus> status() async {
    final s = await _json('agent.status');
    return AgentStatus(
      running: s['running'] == true,
      port: (s['port'] as num?)?.toInt() ?? 0,
      connections: (s['connections'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<void> setEnabled(bool enabled) =>
      _invoke<void>('agent.setEnabled', {'enabled': enabled});

  @override
  Future<Map<String, bool>> permissions() async {
    final p = await _json('agent.permissions');
    return {for (final n in agentPermissionNames) n: p[n] == 'granted'};
  }

  @override
  Future<void> openPermission(String name) =>
      _invoke<void>('agent.openPermission', {'name': name});

  @override
  Future<ScreenShareSettings> screenSettings() async =>
      ScreenShareSettings.fromJson(await _json('agent.screenSettings'));

  @override
  Future<ScreenShareSettings> setScreenSettings({
    bool? keepSharing,
    bool? autoConsent,
  }) async {
    final r = await _invoke<String>('agent.setScreenSettings', {
      'keepSharing': ?keepSharing,
      'autoConsent': ?autoConsent,
    });
    return ScreenShareSettings.fromJson(
      (jsonDecode(r ?? '{}') as Map).cast<String, Object?>(),
    );
  }

  @override
  Future<bool> clipboardAllowed() async =>
      await _invoke<bool>('agent.clipboardAllowed') ?? true;

  @override
  Future<bool> setClipboardAllowed(bool allowed) async =>
      await _invoke<bool>('agent.setClipboardAllowed', {'allowed': allowed}) ??
      allowed;

  @override
  Future<bool> findAllowed() async =>
      await _invoke<bool>('agent.findAllowed') ?? false;

  @override
  Future<bool> setFindAllowed(bool allowed) async =>
      await _invoke<bool>('agent.setFindAllowed', {'allowed': allowed}) ??
      allowed;

  @override
  Future<NotificationShareSettings> notificationSettings() async =>
      NotificationShareSettings.fromJson(
        await _json('agent.notificationSettings'),
      );

  @override
  Future<NotificationShareSettings> setNotificationSharing(
    bool enabled,
  ) async => NotificationShareSettings.fromJson(
    await _json('agent.setNotificationSharing', {'enabled': enabled}),
  );

  @override
  Future<void> setNotificationActions(bool enabled) =>
      _json('agent.setNotificationActions', {'enabled': enabled});

  @override
  Future<void> setCallSharing(bool enabled) =>
      _json('agent.setCallSharing', {'enabled': enabled});

  @override
  Future<void> setCallActions(bool enabled) =>
      _json('agent.setCallActions', {'enabled': enabled});

  @override
  Future<List<NotificationApp>> notificationApps() async {
    final r = await _invoke<String>('agent.notificationApps');
    return [
      for (final a in (jsonDecode(r ?? '[]') as List).cast<Map>())
        NotificationApp(
          a['package'] as String,
          a['label'] as String,
          muted: a['muted'] == true,
        ),
    ];
  }

  @override
  Future<void> setNotificationMuted(String package, bool muted) =>
      _invoke<void>('agent.setNotificationMuted', {
        'package': package,
        'muted': muted,
      });

  @override
  Stream<void> get statusChanged =>
      events.where((e) => e.event == 'agent.statusChanged');

  @override
  Stream<void> get permissionsChanged =>
      events.where((e) => e.event == 'agent.permissionsChanged');
}

/// "Bu cihaz" ekranının telefondaki yönetim kanalı ([AdminGateway]).
class ChannelAdminGateway
    implements
        AdminGateway,
        NetguardGateway,
        NetguardSetupGateway,
        LockGateway {
  ChannelAdminGateway(this._ch);
  final AgentChannel _ch;

  @override
  late final NetguardApi netguard = NetguardClient(
    (method, params, _) => _ch.admin(method, params),
    _ch.events,
  );

  /// Ajan kapalıyken de çalışır (ADR-0108).
  @override
  late final LocalLockApi lock = LockClient(
    (method, params, _) => _ch.admin(method, params),
    _ch.events,
  );
  @override
  Future<void> openNetguardSetup() => _ch.openPermission('netguard');

  @override
  Future<PairingOffer> startPairing({Duration? guest}) async =>
      PairingOffer.fromResult(
        await _ch.admin('admin.pairing.start', pairingParams(guest)),
        guest: guest,
      );
  @override
  Future<void> cancelPairing() => _ch.admin('admin.pairing.cancel');
  @override
  Future<void> decide(bool approve) =>
      _ch.admin('admin.pairing.decide', {'approve': approve});
  @override
  Future<List<PairedClient>> listDevices() async =>
      PairedClient.listFromResult(await _ch.admin('admin.devices.list'));
  @override
  Future<void> revoke(String clientId) =>
      _ch.admin('admin.devices.revoke', {'clientId': clientId});
  @override
  Stream<RcEvent> get events =>
      _ch.events.where((e) => e.event.startsWith('admin.'));

  /// Telefon ajanında yönetici onayı yok (Windows'a özgü); satır gizlenir.
  @override
  Future<AgentSettings?> settings() async => null;
  @override
  Future<AgentSettings> setElevationMethod(ElevationMethod m) =>
      throw UnsupportedError('telefon ajanında yönetici onayı yok');
  @override
  Future<AgentSettings> setAllowHiddenIndicator(bool allow) =>
      throw UnsupportedError('telefon ajanında ekran göstergesi ayarı yok');
  @override
  Future<AgentSettings> setAllowSas(bool allow) =>
      throw UnsupportedError('telefon ajanında Ctrl+Alt+Del yok');

  /// Telefonda anahtar [AgentControl.setClipboardAllowed] ile değişir.
  @override
  Future<AgentSettings> setAllowClipboard(bool allow) =>
      throw UnsupportedError('telefonda AgentControl kullanılır');

  @override
  Future<AgentSettings> setAllowAudio(bool allow) =>
      throw UnsupportedError('telefonun sesi dinlenemez');
  @override
  Future<AgentSettings> setAllowDirectCall(bool allow) =>
      throw UnsupportedError('telefonun sesi dinlenemez');

  @override
  Future<AgentSettings> setAllowBluetooth(bool allow) =>
      throw UnsupportedError('telefonda bu ayar yok');
}

/// Uygulama ömrü boyunca tek kanal.
final agentChannelProvider = Provider<AgentChannel>((ref) => AgentChannel());

/// Ajan denetimi (testlerde sahte).
final agentControlProvider = Provider<AgentControl>(
  (ref) => ref.watch(agentChannelProvider),
);

/// `rc_ui` `adminGatewayProvider` override'ı: platform kanalı.
final mobileAdminGateway = adminGatewayProvider.overrideWith(
  (ref) async => ChannelAdminGateway(ref.watch(agentChannelProvider)),
);

/// Güvenlik ağı motorunu telefona kurar (ADR-0088, `GuardInstaller.kt`).
class ChannelGuardInstaller implements GuardInstaller, GuardRemover {
  ChannelGuardInstaller(this._ch);
  final MethodChannel _ch;

  @override
  Future<GuardSetup?> state() async {
    try {
      final raw = await _ch.invokeMethod<String>('guard.setup');
      return switch (jsonDecode(raw ?? 'null')) {
        {'wanted': final String wanted} && final Map<String, Object?> m =>
          GuardSetup(
            wanted: wanted,
            installed: m['installed'] as String?,
            running: m['running'] == true,
            percent: m['percent'] as int?,
          ),
        _ => null,
      };
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<GuardSetupResult> install() async {
    try {
      final r = await _ch.invokeMethod<String>('guard.install');
      return GuardSetupResult.values.asNameMap()[r] ?? GuardSetupResult.failed;
    } on PlatformException {
      return GuardSetupResult.failed;
    }
  }

  @override
  Future<bool> uninstall() async {
    try {
      return await _ch.invokeMethod<bool>('guard.uninstall') ?? false;
    } on PlatformException {
      return false;
    }
  }
}

/// Uygulamanın kendi güncellemesi (ADR-0094, `AppUpdater.kt`).
class ChannelUpdater implements AppUpdater {
  const ChannelUpdater(this._ch);
  final MethodChannel _ch;

  Future<UpdateInfo?> _read(String method) async {
    try {
      final raw = await _ch.invokeMethod<String>(method);
      return switch (jsonDecode(raw ?? 'null')) {
        {'current': final String current} && final Map<String, Object?> m =>
          UpdateInfo(
            current: current,
            latest: m['latest'] as String?,
            notes: {
              if (m['notes'] case final Map<String, Object?> n)
                for (final e in n.entries)
                  if (e.value case final String v) e.key: v,
            },
            reason: switch (m['reason']) {
              final String r =>
                UpdateResult.values.asNameMap()[r] ?? UpdateResult.failed,
              _ => null,
            },
            running: m['running'] == true,
            percent: m['percent'] as int?,
          ),
        _ => null,
      };
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<UpdateInfo?> check() => _read('update.check');
  @override
  Future<UpdateInfo?> state() => _read('update.state');

  @override
  Future<UpdateResult> install() async {
    try {
      final r = await _ch.invokeMethod<String>('update.install');
      // Kurulunca Android uygulamayı kapatır; yanıt çoğu zaman gelmez.
      if (r == 'done') return UpdateResult.started;
      return UpdateResult.values.asNameMap()[r] ?? UpdateResult.failed;
    } on PlatformException {
      return UpdateResult.failed;
    }
  }
}

final mobileUpdater = appUpdaterProvider.overrideWithValue(
  const ChannelUpdater(MethodChannel('io.rcontrol.mobile/agent')),
);

final mobileGuardInstaller = guardInstallerProvider.overrideWith(
  (_) => ChannelGuardInstaller(const MethodChannel('io.rcontrol.mobile/agent')),
);
