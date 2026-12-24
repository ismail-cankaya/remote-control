import 'dart:async';

import 'package:flutter/widgets.dart'
    show AppLifecycleState, Locale, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../nav/nav_state.dart';
import 'agent_session.dart';
import 'app_prefs.dart';
import 'desktop_tray.dart';
import 'notification_mirror.dart';
import 'panel_providers.dart';
import 'providers.dart';
import 'reconnect.dart';

/// Geçici bir hatadan sonra aramaları yeniden isteme aralığı.
const kCallRetry = Duration(seconds: 5);

/// Bir telefonda o an çalan aramalar (ADR-0060). İzlendiği sürece oturumu açık tutar. Telefonun
/// aramaları paylaştığını öğrenince [AppPrefs.callDevices]'a yazar; paylaşım kapanınca siler.
/// Bağlantı kopunca liste boşalır: bitişi görülemeyen arama ekranda kalmaz. Arayan saklanmaz ve
/// günlüğe yazılmaz.
class IncomingCallsNotifier extends Notifier<List<PhoneCall>> {
  IncomingCallsNotifier(this.deviceId);
  final String deviceId;

  AgentSession? _session;
  StreamSubscription<Capabilities>? _caps;
  StreamSubscription<CallEvent>? _events;
  Timer? _reopen;
  Timer? _retry;
  var _reopenAttempt = 0;

  /// Yeni oturum ya da abonelik öncekinin geç yanıtlarını geçersiz kılar.
  var _round = 0;

  /// Uyarısı çıkmış aramalar: yeniden bağlanınca ikinci kez çıkmaz.
  final _alerted = <String>{};

  /// Windows uyarısında yazan arama.
  String? _shown;
  DesktopTray? _tray;

  String get _tag => 'call:$deviceId';

  @override
  List<PhoneCall> build() {
    _tray = ref.watch(desktopTrayProvider);
    ref.onDispose(() {
      final s = _session;
      final subscribed = _events != null;
      _detach();
      _reopen?.cancel();
      if (_shown != null) _clearAlert();
      // Cihaz sayfası ya da pano bağlantıyı açık tutuyor olabilir.
      if (s != null && subscribed) {
        unawaited(s.subscribeCalls(false).then((_) {}, onError: (Object _) {}));
      }
    });
    ref.listen(agentSessionProvider(deviceId), (_, next) => _onSession(next));
    // Yeniden eşleştirildi: eski kimliğin kalıcı hatası geçersizdir.
    ref.listen(
      pairedAgentProvider(deviceId).select((a) => (a?.token, a?.fingerprint)),
      (_, now) {
        final s = ref.read(agentSessionProvider(deviceId));
        if (now.$1 != null && s.hasError && !s.isLoading) _reconnect();
      },
    );
    final now = ref.read(agentSessionProvider(deviceId));
    scheduleMicrotask(() {
      if (ref.mounted) _onSession(now);
    });
    return const [];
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
    _set(const []);
    // Yalnız aramaları paylaştığı bilinen telefon için kendisi dener; ötekilerde bağlantı onu
    // açanındır (cihaz sayfası, pano, bildirimler).
    if (!isTransient(v.error) ||
        (_reopen?.isActive ?? false) ||
        !ref.read(appPrefsProvider).callDevices.contains(deviceId)) {
      return;
    }
    _reopen = Timer(ref.read(reconnectDelayProvider)(++_reopenAttempt), () {
      // Pano ya da bildirimler denemeyi başlattıysa onunki bozulmasın.
      if (!ref.read(agentSessionProvider(deviceId)).isLoading) _reconnect();
    });
  }

  void _reconnect() {
    ref.read(agentSessionProvider(deviceId).notifier).reconnect();
    // Pencere gizliyken de hemen kurulsun.
    ref.read(agentSessionProvider(deviceId));
  }

  void _detach() {
    _round++;
    _session = null;
    _retry?.cancel();
    _caps?.cancel();
    _events?.cancel();
    _events = null;
  }

  void _attach(AgentSession s) {
    _detach();
    _session = s;
    final round = _round;
    s.done.then((_) {
      if (ref.mounted && identical(_session, s)) _set(const []);
    });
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
    final shares = c.of(Cap.callIncoming) == CapabilityState.available;
    if (ref.read(appPrefsProvider).callDevices.contains(deviceId) != shares) {
      ref
          .read(appPrefsProvider.notifier)
          .changeQuietly(
            (p) => p.copyWith(
              callDevices: shares
                  ? {...p.callDevices, deviceId}
                  : ({...p.callDevices}..remove(deviceId)),
            ),
          );
    }
    if (shares) {
      // Zaten aboneyken de: paylaşım arada kapanıp açıldıysa telefon aboneliği bitirmiştir.
      unawaited(_start());
    } else {
      _round++;
      _retry?.cancel();
      _events?.cancel();
      _events = null;
      _set(const []);
    }
  }

  Future<void> _start() async {
    final s = _session;
    if (s == null) return;
    final round = ++_round;
    _retry?.cancel();
    _events?.cancel();
    // Yanıt beklenirken olayla değişenler yanıttakinden günceldir.
    final touched = <String>{};
    _events = s.callEvents.listen((e) {
      switch (e) {
        case CallIncoming(:final call):
          touched.add(call.id);
          _set([
            for (final c in state)
              if (c.id == call.id) call else c,
            if (state.every((c) => c.id != call.id)) call,
          ]);
        case CallEnded(:final id):
          touched.add(id);
          _set([
            for (final c in state)
              if (c.id != id) c,
          ]);
      }
    }, onError: (Object _) {});
    try {
      final now = await s.subscribeCalls(true);
      if (round != _round || !ref.mounted) return;
      _set([
        for (final c in now)
          if (!touched.contains(c.id)) c,
        for (final c in state)
          if (touched.contains(c.id)) c,
      ]);
    } catch (e) {
      if (round != _round || !ref.mounted) return;
      _set(const []);
      // İzin bu arada kapandıysa yetenek değişikliği gelir; kopan bağlantıda yeni oturum.
      if (e is! RcRemoteException) _retryLater(round, _start);
    }
  }

  void _retryLater(int round, void Function() f) {
    if (round != _round || !ref.mounted) return;
    _retry?.cancel();
    _retry = Timer(kCallRetry, () {
      if (round == _round && ref.mounted) f();
    });
  }

  void _set(List<PhoneCall> now) {
    if (now.isEmpty && state.isEmpty) return;
    state = now.take(PhoneCall.maxCalls).toList();
    if (_shown != null && state.every((c) => c.id != _shown)) _clearAlert();
    for (final c in state) {
      if (_alerted.add(c.id) && !c.silenced) _alert(c);
    }
  }

  void _alert(PhoneCall c) {
    // Pencere öndeyken şerit yeter.
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      return;
    }
    _shown = c.id;
    final l10n = lookupRcLocalizations(const Locale('tr'));
    final hide = ref.read(appPrefsProvider).hideNotificationContent;
    final device = ref.read(pairedAgentProvider(deviceId))?.displayName ?? '';
    final done = _tray?.notify(
      title: hide || c.caller.isEmpty
          ? l10n.callTitle
          : l10n.callTitleFrom(c.caller),
      body: l10n.callDetail(c.app, device),
      tag: _tag,
    );
    if (done != null) unawaited(done.catchError((Object _) {}));
  }

  void _clearAlert() {
    _shown = null;
    final done = _tray?.clear(_tag);
    if (done != null) unawaited(done.catchError((Object _) {}));
  }

  /// Telefonun zilini susturur.
  Future<void> silence(String id) => _open().silenceCall(id);

  /// Aramayı telefonda yanıtlar.
  Future<void> answer(String id) => _open().answerCall(id);

  Future<void> decline(String id) => _open().declineCall(id);

  AgentSession _open() =>
      _session ?? (throw const RcConnectionClosedException());
}

final incomingCallsProvider = NotifierProvider.autoDispose
    .family<IncomingCallsNotifier, List<PhoneCall>, String>(
      IncomingCallsNotifier.new,
    );

/// Aramaları izlenen telefonlar; masaüstü değilse boş. Aramaları paylaştığı bilinmeyen telefona
/// yalnız bunun için bağlanılmaz: zaten açık olan bağlantıda (cihaz sayfası, pano, bildirimler)
/// bakılır.
final callDevicesProvider = Provider<List<String>>((ref) {
  if (ref.watch(desktopTrayProvider) == null) return const [];
  final off = ref.watch(appPrefsProvider.select((p) => p.callsOff));
  final connected = {
    ...ref.watch(backgroundDevicesProvider),
    ref.watch(navProvider.select((n) => n.deviceId)),
  };
  return [
    for (final a in ref.watch(pairedAgentsProvider).value ?? const [])
      if (a.platform == 'android' &&
          !off.contains(a.deviceId) &&
          connected.contains(a.deviceId))
        a.deviceId,
  ];
});

/// Bütün telefonlarda çalan aramalar. Kabuk açık olduğu sürece (pencere gizliyken de) dinlenir.
final ringingCallsProvider = Provider<List<(String deviceId, PhoneCall call)>>(
  (ref) => [
    for (final id in ref.watch(callDevicesProvider))
      for (final c in ref.watch(incomingCallsProvider(id))) (id, c),
  ],
);
