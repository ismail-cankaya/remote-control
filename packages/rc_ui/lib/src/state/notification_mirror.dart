import 'dart:async';
import 'dart:typed_data';

import 'package:digital_balance_ui/digital_balance_ui.dart'
    hide AllComputersPage, BalanceView, ChildPage, balanceProvider;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart'
    show AppLifecycleState, WidgetsBinding, immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../nav/device_sections.dart';
import '../nav/nav_state.dart';
import '../screens/error_text.dart' show describeActionError;
import 'agent_session.dart';
import 'app_prefs.dart';
import 'balance.dart';
import 'bluetooth_link.dart';
import 'clipboard_sync.dart';
import 'desktop_tray.dart';
import 'panel_providers.dart';
import 'providers.dart';
import 'reconnect.dart';

/// Bir uyarıdan sonra gelenler bu süre boyunca biriktirilir ve tek uyarıda gösterilir.
const kAlertGap = Duration(seconds: 3);

/// Geçici bir hatadan sonra listeyi yeniden isteme aralığı.
const kNotificationRetry = Duration(seconds: 5);

/// Telefonun bildirimleri neden (henüz) gösterilemiyor.
enum NotificationsStatus {
  loading,
  ready,

  /// Telefonda paylaşım kapalı ya da Android erişimi verilmemiş.
  noPermission,

  /// Telefondaki uygulama eski.
  unsupported,
}

@immutable
class NotificationsState {
  const NotificationsState({
    this.status = NotificationsStatus.loading,
    this.items = const [],
    this.icons = const {},
  });
  final NotificationsStatus status;

  /// Telefonda açık olanlar, yeniden eskiye.
  final List<PhoneNotification> items;

  /// Paket → simge; null: simgesi yok.
  final Map<String, Uint8List?> icons;
}

/// Bir telefonun açık bildirimleri (ADR-0039). İzlendiği sürece cihaz oturumunu açık tutar ve
/// bildirimlere abonedir; geçici hatada oturumu ADR-0034 aralıklarıyla kendisi yeniden kurar.
/// Yalnız yansıtma o telefon için açıkken izlenir. İçerik saklanmaz ve günlüğe yazılmaz.
class NotificationsNotifier extends Notifier<NotificationsState> {
  NotificationsNotifier(this.deviceId);
  final String deviceId;

  AgentSession? _session;
  StreamSubscription<Capabilities>? _caps;
  StreamSubscription<NotificationEvent>? _events;
  Timer? _reopen;
  Timer? _retry;
  var _reopenAttempt = 0;

  /// Yeni abonelik ya da oturum öncekinin geç yanıtlarını geçersiz kılar.
  var _round = 0;

  /// İlk liste geldi mi: ondan sonra yeni görülenler uyarı çıkarır.
  var _seeded = false;
  final _items = <String, PhoneNotification>{};

  /// Liste beklenirken olayla değişen anahtarlar; listedekinden günceldir.
  Set<String>? _touched;
  final _icons = <String, Uint8List?>{};
  var _loadingIcons = false;

  late NotificationAlerts _alerts;

  @override
  NotificationsState build() {
    _alerts = ref.read(notificationAlertsProvider);
    ref.onDispose(() {
      _alerts.dropDevice(deviceId);
      _round++;
      _reopen?.cancel();
      _retry?.cancel();
      _caps?.cancel();
      _events?.cancel();
      final s = _session;
      // Yanıt beklenirken de: cihaz sayfası bağlantıyı açık tutuyor olabilir.
      if (s != null && _events != null) {
        unawaited(s.subscribeNotifications(false).catchError((Object _) {}));
      }
    });
    ref.listen(agentSessionProvider(deviceId), (_, next) => _onSession(next));
    // Yeniden eşleştirildi: eski kimliğin kalıcı hatası geçersizdir.
    ref.listen(
      pairedAgentProvider(deviceId).select((a) => (a?.token, a?.fingerprint)),
      (_, now) {
        if (now.$1 != null &&
            ref.read(agentSessionProvider(deviceId)).hasError) {
          ref.read(agentSessionProvider(deviceId).notifier).reconnect();
          ref.read(agentSessionProvider(deviceId));
        }
      },
    );
    final now = ref.read(agentSessionProvider(deviceId));
    scheduleMicrotask(() {
      if (ref.mounted) _onSession(now);
    });
    return const NotificationsState();
  }

  void _publish(NotificationsStatus status) {
    state = NotificationsState(
      status: status,
      items: _items.values.toList()..sort((a, b) => b.time.compareTo(a.time)),
      icons: Map.of(_icons),
    );
  }

  void _onSession(AsyncValue<AgentSession> v) {
    if (v case AsyncData(:final value)) {
      _reopen?.cancel();
      _reopen = null;
      _reopenAttempt = 0;
      if (!identical(value, _session)) _attach(value);
      return;
    }
    if (v is! AsyncError<AgentSession>) return;
    _detach();
    if (!isTransient(v.error)) {
      // Kimlik değişti ya da eşleştirme iptal edildi: denenmez, eski içerik de kalmaz.
      _items.clear();
      _alerts.dropDevice(deviceId);
      _seeded = false;
      _publish(NotificationsStatus.loading);
      return;
    }
    // İlk açılışın hatası ve kapalı "Otomatik yeniden bağlan" burada denenir: kullanıcı bu
    // telefonun bildirimlerini istemiş.
    if (_reopen?.isActive ?? false) return;
    _reopen = Timer(ref.read(reconnectDelayProvider)(++_reopenAttempt), () {
      ref.read(agentSessionProvider(deviceId).notifier).reconnect();
      // Pencere gizliyken de hemen kurulsun.
      ref.read(agentSessionProvider(deviceId));
    });
  }

  void _detach() {
    _round++;
    _session = null;
    _touched = null;
    _retry?.cancel();
    _caps?.cancel();
    _events?.cancel();
    _events = null;
  }

  void _attach(AgentSession s) {
    _detach();
    _session = s;
    final round = _round;
    var gotEvent = false;
    _caps = s.capabilityChanges.listen((c) {
      gotEvent = true;
      _onCaps(c);
    }, onError: (Object _) {});
    s.capabilities().then((c) {
      if (round == _round && ref.mounted && !gotEvent) _onCaps(c);
    }, onError: (Object _) => _retryLater(round, () => _attach(s)));
  }

  void _onCaps(Capabilities c) {
    switch (c.of(Cap.notificationRead)) {
      case CapabilityState.available:
        // Zaten aboneyken de: paylaşım arada kapanıp açıldıysa telefon aboneliği bitirmiştir.
        _start();
      case CapabilityState.unsupported:
        _stop(NotificationsStatus.unsupported);
      case _:
        _stop(NotificationsStatus.noPermission);
    }
  }

  void _stop(NotificationsStatus why) {
    _touched = null;
    _retry?.cancel();
    _events?.cancel();
    _events = null;
    _items.clear();
    _alerts.dropDevice(deviceId);
    _seeded = false; // yeniden açılınca eskiler uyarı çıkarmaz
    _publish(why);
  }

  Future<void> _start() async {
    final s = _session;
    if (s == null) return;
    final round = _round;
    final touched = _touched = <String>{};
    _retry?.cancel();
    _events?.cancel();
    _events = s.notificationEvents.listen(_onEvent, onError: (Object _) {});
    bool stale() =>
        round != _round || !ref.mounted || !identical(touched, _touched);
    try {
      await s.subscribeNotifications(true);
      if (stale()) return;
      final list = await s.notifications();
      if (stale()) return;
      _touched = null;
      final before = {for (final n in _items.values) n.key: n.time};
      final keep = {for (final n in list) n.key, ...touched};
      _items.removeWhere((k, _) => !keep.contains(k));
      for (final n in list.reversed) {
        if (touched.contains(n.key)) continue;
        _items[n.key] = n;
        // Bağlantı kopukken gelmiş; sohbetler aynı anahtarla güncellenir.
        final seen = before[n.key];
        if (_seeded && !n.silent && (seen == null || n.time.isAfter(seen))) {
          _alert(n);
        }
      }
      _seeded = true;
      _publish(NotificationsStatus.ready);
      unawaited(_loadIcons());
    } catch (e) {
      if (stale()) return;
      _touched = null;
      if (e is RcRemoteException && e.code == 'permission_denied') {
        _stop(NotificationsStatus.noPermission);
      } else if (e is RcRemoteException && e.code == 'unknown_method') {
        _stop(NotificationsStatus.unsupported);
      } else {
        // Kopan bağlantıda yeni oturum gelir; süresi dolan istek yeniden denenir.
        _retryLater(round, _start);
      }
    }
  }

  void _retryLater(int round, void Function() f) {
    if (round != _round || !ref.mounted) return;
    _retry?.cancel();
    _retry = Timer(kNotificationRetry, () {
      if (round == _round && ref.mounted) f();
    });
  }

  void _onEvent(NotificationEvent e) {
    switch (e) {
      case NotificationPosted(:final item):
        _touched?.add(item.key);
        _items[item.key] = item;
        if (!item.silent) _alert(item);
      case NotificationRemoved(:final key):
        _touched?.add(key);
        _items.remove(key);
        _alerts.drop(deviceId, key);
    }
    if (_seeded) {
      _publish(NotificationsStatus.ready);
      unawaited(_loadIcons());
    }
  }

  void _alert(PhoneNotification n) => _alerts.add(deviceId, n);

  /// Telefonda da kapatır; satır telefondan haber gelince kalkar.
  Future<void> dismiss(String key) async {
    final s = _session;
    if (s == null) throw const RcConnectionClosedException();
    await s.dismissNotification(key);
  }

  /// Bildirimin düğmesine basar ya da yanıt verir.
  Future<void> act(
    PhoneNotification n,
    NotificationAction a, {
    String? text,
  }) async {
    final s = _session;
    if (s == null) throw const RcConnectionClosedException();
    await s.notificationAction(n, a, text: text);
  }

  Future<void> _loadIcons() async {
    // Yavaş hatta simge istenmez (ADR-0042 §7).
    if (_loadingIcons ||
        ref.read(linkPathProvider(deviceId)) == LinkPath.bluetooth) {
      return;
    }
    _loadingIcons = true;
    try {
      while (true) {
        final s = _session;
        final want = {
          for (final n in _items.values)
            if (!_icons.containsKey(n.package)) n.package,
        }.take(PcControl.maxIconIds).toList();
        if (s == null || want.isEmpty) return;
        final got = await s.notificationIcons(want);
        if (!ref.mounted) return;
        for (final p in want) {
          // Bildirim bu arada kapandıysa telefon simge vermez: sonra yeniden istenir.
          if (got[p] != null || _items.values.any((n) => n.package == p)) {
            _icons[p] = got[p];
          }
        }
        if (_seeded) _publish(NotificationsStatus.ready);
      }
    } catch (_) {
      // Simgesiz gösterilir; sonraki bildirimde yeniden denenir.
    } finally {
      _loadingIcons = false;
    }
  }
}

final notificationsProvider = NotifierProvider.autoDispose
    .family<NotificationsNotifier, NotificationsState, String>(
      NotificationsNotifier.new,
    );

/// Yansıtmanın açık olduğu, hâlâ eşleşmiş telefonlar; masaüstü değilse boş.
final mirroredDevicesProvider = Provider<List<String>>((ref) {
  if (ref.watch(desktopTrayProvider) == null) return const [];
  final on = ref.watch(appPrefsProvider.select((p) => p.mirrorDevices));
  final agents = ownAgents(ref.watch(pairedAgentsProvider).value ?? const []);
  return [
    for (final a in agents)
      if (on.contains(a.deviceId)) a.deviceId,
  ];
});

/// Pencere kapalıyken de bağlı kalınan telefonlar: bildirimleri yansıtılanlar, aramalarını
/// paylaşanlar (ADR-0060) ve panosu eşitlenenler (ADR-0043). Boş değilse pencereyi kapatmak uygulamayı saat yanına indirir.
final backgroundDevicesProvider = Provider<Set<String>>((ref) {
  if (ref.watch(desktopTrayProvider) == null) return const {};
  final agents = ownAgents(ref.watch(pairedAgentsProvider).value ?? const []);
  final clipboard = ref.watch(clipboardDevicesProvider);
  final (calls, callsOff) = ref.watch(
    appPrefsProvider.select((p) => (p.callDevices, p.callsOff)),
  );
  return {
    ...ref.watch(mirroredDevicesProvider),
    for (final a in agents)
      if (calls.contains(a.deviceId) && !callsOff.contains(a.deviceId))
        a.deviceId,
    for (final a in agents)
      if (a.platform == 'android' && clipboard.contains(a.deviceId)) a.deviceId,
  };
});

/// Yansıtma: açık telefonların bildirimlerini izler, simgeyi açıp kapatır ve uyarıya dokununca
/// telefonun Bildirimler bölümünü açar. Kabuk açık olduğu sürece (pencere gizliyken de) yaşar.
class NotificationMirror extends Notifier<void> {
  final _watched = <String, ProviderSubscription<NotificationsState>>{};
  bool? _active;
  String? _status;
  var _canAsk = false;
  bool? _child;
  List<TrayPerson> _people = const [];

  @override
  void build() {
    final tray = ref.watch(desktopTrayProvider);
    if (tray == null) return;
    final clicks = tray.clicks.listen((id) {
      final known = ownAgents(ref.read(pairedAgentsProvider).value ?? const []);
      if (known.every((a) => a.deviceId != id)) return;
      ref
          .read(navProvider.notifier)
          .openDevice(id, section: DeviceSection.notifications);
    });
    final asks = tray.askRequests.listen((_) => unawaited(_ask(tray)));
    final children = tray.childRequests.listen(
      (_) => unawaited(_childOn(tray)),
    );
    final gives = tray.giveRequests.listen(
      (kid) => unawaited(_childOn(tray, kid)),
    );
    ref.onDispose(() {
      clicks.cancel();
      asks.cancel();
      children.cancel();
      gives.cancel();
      _people = const [];
      _watched.clear(); // abonelikler ref ile kapanır
      _active = null;
      _status = null;
      _child = null;
    });
    ref.listen(mirroredDevicesProvider, (_, now) => _sync(tray, now));
    ref.listen(backgroundDevicesProvider, (_, _) => _syncNow(tray));
    void status() {
      final now = ref.read(balanceProvider(null));
      final line = balanceTrayLine(
        balanceL10nOf(ref.read(l10nProvider).localeName),
        now.value,
      );
      final rule = balanceTrayRule(now.value);
      final canAsk = rule != null && balanceCanAsk(rule);
      final child = switch (balanceTrayChild(now.value)?.child) {
        null => null,
        final c => c == BalanceChild.on,
      };
      final people = [
        for (final p in balanceTrayPeople(now.value))
          (id: p.sid, name: p.shortName),
      ];
      if (line != _status ||
          canAsk != _canAsk ||
          child != _child ||
          !listEquals(people, _people)) {
        _status = line;
        _canAsk = canAsk;
        _child = child;
        _people = people;
        unawaited(
          tray
              .setStatus(line, canAsk: canAsk, child: child, people: people)
              .catchError((Object _) {}),
        );
      }
      _syncNow(tray);
    }

    ref.listen(balanceProvider(null), (_, _) => status());
    ref.listen(l10nProvider, (_, _) => status());
    // Eşleşme kayıtları okunmadan "kapalı" denmez: gizli açılan pencere görünüp kaybolmasın.
    ref.listen(pairedAgentsProvider, (_, _) => _syncNow(tray));
    scheduleMicrotask(() {
      if (ref.mounted) _syncNow(tray);
    });
  }

  /// Menüdeki "Ek süre iste".
  Future<void> _ask(DesktopTray tray) async {
    final l10n = ref.read(l10nProvider);
    final rule = balanceTrayRule(ref.read(balanceProvider(null)).value);
    if (rule == null) return;
    var title = l10n.balanceAskSent, body = l10n.balanceAskSentHint;
    try {
      await ref
          .read(balanceProvider(null).notifier)
          .change((api) => api.ask(rule.id));
    } catch (e) {
      title = l10n.balanceAskFailed;
      body = describeActionError(l10n, e);
    }
    await tray
        .notify(title: title, body: body, tag: 'balance')
        .catchError((Object _) {});
  }

  /// Menüdeki "Birine ver"; [kid] seçilen kişi. Geri almayı kabuk yapar: parola ister.
  Future<void> _childOn(DesktopTray tray, [String? kid]) async {
    final accounts = ref.read(balanceProvider(null)).value;
    final account = balanceTrayChild(accounts);
    if (account == null || balanceTrayOpens(accounts)) return;
    final l10n = ref.read(l10nProvider);
    var title = l10n.balanceChildStarted, body = l10n.balanceChildStartedHint;
    try {
      await ref
          .read(balanceProvider(null).notifier)
          .change((api) => api.child(account.sid, true, kid: kid));
    } catch (e) {
      title = l10n.balanceChildFailed;
      body = describeActionError(l10n, e);
    }
    await tray
        .notify(title: title, body: body, tag: 'balance')
        .catchError((Object _) {});
  }

  void _syncNow(DesktopTray tray) =>
      _sync(tray, ref.read(mirroredDevicesProvider));

  void _sync(DesktopTray tray, List<String> now) {
    final agents = ref.read(pairedAgentsProvider);
    if (!agents.hasValue && !agents.hasError) return;
    for (final id in _watched.keys.toList()) {
      if (!now.contains(id)) _watched.remove(id)!.close();
    }
    for (final id in now) {
      _watched[id] ??= ref.listen(notificationsProvider(id), (_, _) {});
    }
    final active =
        ref.read(backgroundDevicesProvider).isNotEmpty ||
        _status != null || // kalan süre (ADR-0068)
        _child != null;
    if (_active == active) return;
    // Sınır okunmadan "kapalı" denmez: gizli açılan pencere görünüp kaybolmasın.
    if (!active && ref.read(balanceProvider(null)).isLoading) return;
    _active = active;
    unawaited(tray.setActive(active).catchError((Object _) {}));
  }
}

final notificationMirrorProvider = NotifierProvider<NotificationMirror, void>(
  NotificationMirror.new,
);

/// Uyarıları toplar: ilki hemen çıkar, [kAlertGap] içinde gelenler tek uyarıda birleşir.
class NotificationAlerts {
  NotificationAlerts(this._ref);
  final Ref _ref;
  final _queue = <(String, String), PhoneNotification>{};
  Timer? _timer;

  void add(String deviceId, PhoneNotification n) {
    final nav = _ref.read(navProvider);
    // Kullanıcı zaten o listeye bakıyor.
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
        nav.page == RcPage.devices &&
        nav.deviceId == deviceId &&
        nav.section == DeviceSection.notifications) {
      return;
    }
    _queue.remove((deviceId, n.key));
    _queue[(deviceId, n.key)] = n;
    if (_timer == null) _flush();
  }

  /// Telefonda kapatılan bildirim için bekleyen uyarı çıkmaz.
  void drop(String deviceId, String key) => _queue.remove((deviceId, key));

  /// Yansıtma ya da paylaşım kapandı: bekleyen içerik gösterilmez.
  void dropDevice(String deviceId) =>
      _queue.removeWhere((k, _) => k.$1 == deviceId);

  void dispose() => _timer?.cancel();

  void _flush() {
    _timer = null;
    if (_queue.isEmpty) return;
    final all = _queue.entries.toList();
    _queue.clear();
    _timer = Timer(kAlertGap, _flush);
    final tray = _ref.read(desktopTrayProvider);
    if (tray == null) return;
    final l10n = _ref.read(l10nProvider);
    final hide = _ref.read(appPrefsProvider).hideNotificationContent;
    final deviceId = all.last.key.$1;
    final device = _ref.read(pairedAgentProvider(deviceId))?.displayName ?? '';
    final last = all.last.value;
    final String title, body;
    if (all.length > 1) {
      title = l10n.newNotifications(all.length);
      body = {for (final e in all.reversed) e.value.app}.join(', ');
    } else if (hide) {
      title = last.app;
      body = l10n.newNotificationFrom(device);
    } else {
      title = last.title.isEmpty ? last.app : '${last.app}: ${last.title}';
      body = last.text.isEmpty ? l10n.newNotificationFrom(device) : last.text;
    }
    unawaited(
      tray
          .notify(title: title, body: body, tag: deviceId)
          .catchError((Object _) {}),
    );
  }
}

final notificationAlertsProvider = Provider<NotificationAlerts>((ref) {
  final a = NotificationAlerts(ref);
  ref.onDispose(a.dispose);
  return a;
});
