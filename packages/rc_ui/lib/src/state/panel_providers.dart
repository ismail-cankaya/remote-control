import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import 'agent_session.dart';
import 'app_prefs.dart';
import 'open_any_address.dart';
import 'providers.dart';
import 'reconnect.dart';
import 'transfers.dart';

/// Sistem bilgisi yoklama aralığı (panel görünürken).
const kSystemInfoInterval = Duration(seconds: 3);

/// Panel açıkken ajana tek kalıcı bağlantı. Kurulu bağlantı koparsa ya da yeniden kurulurken
/// geçici bir hata alınırsa ([isTransient]) artan aralıklarla kendiliğinden yeniden bağlanır
/// (ADR-0034); bu sırada durum son oturumda kalır (panel son bilinen içeriği gösterir) ve
/// [linkStatusProvider] deneme sayısını verir. Kalıcı hatada (parmak izi, iptal, yetki) hata
/// durumuna geçer ve denemez. İlk açılışın hatası da hata ekranındadır ([reconnect] ile denenir).
class AgentSessionNotifier extends AsyncNotifier<AgentSession> {
  AgentSessionNotifier(this.deviceId);
  final String deviceId;

  AgentSession? _current;
  Timer? _retry;
  var _attempt = 0;
  var _opening = false;
  late LinkStatusNotifier _link;
  late OpenSessionsNotifier _openSessions;

  @override
  Future<AgentSession> build() async {
    // Şerit durumu oturum yaşadıkça yaşar (yalnız bu sağlayıcı yazar).
    _link = ref.watch(linkStatusProvider(deviceId).notifier);
    _openSessions = ref.read(openSessionsProvider.notifier);
    ref.onDispose(() {
      _retry?.cancel();
      _retry = null;
      if (_current case final s?) {
        // onDispose içinde başka sağlayıcı değiştirilemez.
        final open = _openSessions;
        scheduleMicrotask(() => open.down(deviceId, s));
      }
      _current?.close();
      _current = null;
    });
    _attempt = 0;
    final s = await _open();
    if (!ref.mounted) {
      await s.close();
      throw const RcConnectionClosedException();
    }
    _adopt(s);
    return s;
  }

  /// Bütün bilinen adresler aynı anda denenir; açılan birincil değilse birincil yapılır
  /// (aktarımlar ve sonraki açılış önce onu kullanır).
  Future<AgentSession> _open() async {
    final agents = await ref.read(pairedAgentsProvider.future);
    final a = agents.firstWhere((x) => x.deviceId == deviceId);
    final (session, address) = await openAnyAddress(
      ref.read(agentGatewayProvider),
      a,
    );
    if (address != a.addresses.first) {
      unawaited(
        ref
            .read(pairedAgentsProvider.notifier)
            .promote(deviceId, address)
            .catchError((Object _) {}),
      );
    }
    final info = session.info;
    if (a.platform != info.platform || a.osVersion != info.osVersion) {
      unawaited(
        ref
            .read(pairedAgentsProvider.notifier)
            .setInfo(
              deviceId,
              platform: info.platform,
              osVersion: info.osVersion,
            )
            .catchError((Object _) {}), // sonraki bağlantıda yeniden denenir
      );
    }
    return session;
  }

  void _adopt(AgentSession s) {
    _current = s;
    _openSessions.up(deviceId, s);
    s.done.then((_) {
      _openSessions.down(deviceId, s);
      if (ref.mounted && identical(_current, s)) _schedule();
    });
  }

  void _schedule() {
    // "Otomatik yeniden bağlan" kapalı: hata ekranında kullanıcı kendisi bağlanır.
    if (!ref.read(appPrefsProvider).autoReconnect) {
      _link.set(LinkStatus.up);
      _current?.close();
      _current = null;
      state = AsyncError(
        const RcConnectionClosedException(),
        StackTrace.current,
      );
      return;
    }
    _attempt++;
    _link.set(LinkStatus(_attempt));
    _retry?.cancel();
    _retry = Timer(ref.read(reconnectDelayProvider)(_attempt), _tryNow);
  }

  /// Bekleyen yeniden bağlanma denemesini hemen yapar ("Şimdi dene", ön plana dönüş).
  void retryNow() {
    final t = _retry;
    if (t == null) return;
    t.cancel();
    _tryNow();
  }

  Future<void> _tryNow() async {
    _retry = null;
    if (_opening) return;
    _opening = true;
    try {
      final s = await _open();
      if (!ref.mounted) {
        await s.close();
        return;
      }
      final old = _current;
      _adopt(s);
      old?.close();
      _attempt = 0;
      // Önce yeni oturum: şeridin kalkmasını dinleyenler (ekran yayını) onu okur.
      state = AsyncData(s);
      _link.set(LinkStatus.up);
      ref.read(transfersProvider.notifier).resumeInterrupted(deviceId);
    } catch (e, st) {
      if (!ref.mounted) return;
      if (isTransient(e)) {
        _schedule();
      } else {
        _link.set(LinkStatus.up);
        _current?.close();
        _current = null;
        state = AsyncError(e, st);
      }
    } finally {
      _opening = false;
    }
  }

  /// Hata ekranındaki "Yeniden bağlan": bağlantıyı baştan kurar.
  void reconnect() => ref.invalidateSelf();
}

final agentSessionProvider = AsyncNotifierProvider.autoDispose
    .family<AgentSessionNotifier, AgentSession, String>(
      AgentSessionNotifier.new,
      retry: (_, _) => null,
    );

/// Güncel yetenekler: ilk sorgu + `device.capabilitiesChanged` olayları.
final capabilitiesProvider = StreamProvider.autoDispose
    .family<Capabilities, String>((ref, deviceId) {
      final s = ref.watch(agentSessionProvider(deviceId)).value;
      if (s == null) return const Stream.empty();
      final c = StreamController<Capabilities>();
      var gotEvent = false;
      final sub = s.capabilityChanges.listen((caps) {
        gotEvent = true;
        if (!c.isClosed) c.add(caps);
      }, onError: (Object e) {});
      s.capabilities().then(
        (caps) {
          // Sorgu yanıtından önce olay geldiyse olay daha güncel.
          if (!gotEvent && !c.isClosed) c.add(caps);
        },
        onError: (Object e, StackTrace st) {
          if (!c.isClosed) c.addError(e, st);
        },
      );
      ref.onDispose(() {
        sub.cancel();
        c.close();
      });
      return c.stream;
    }, retry: (_, _) => null);

/// Sistem bilgisi; yalnız dinleyen varken [kSystemInfoInterval] aralıkla yoklanır.
final systemInfoProvider = StreamProvider.autoDispose.family<SystemInfo, String>(
  (ref, deviceId) {
    final s = ref.watch(agentSessionProvider(deviceId)).value;
    // Yeniden bağlanırken kopan oturum yoklanmaz; son bilgi ekranda kalır.
    if (s == null || ref.watch(linkStatusProvider(deviceId)).reconnecting) {
      return const Stream.empty();
    }
    final c = StreamController<SystemInfo>();
    var busy = false;
    Future<void> tick() async {
      if (busy) return;
      busy = true;
      try {
        final info = await s.systemInfo();
        if (!c.isClosed) c.add(info);
      } catch (e, st) {
        if (!c.isClosed) c.addError(e, st);
      } finally {
        busy = false;
      }
    }

    Timer? timer;
    void start() {
      if (timer != null) return;
      tick();
      timer = Timer.periodic(kSystemInfoInterval, (_) => tick());
    }

    // Sayfa görünmüyorsa (başka sekme) dinleyenler duraklar; yoklama da durur.
    void stop() {
      timer?.cancel();
      timer = null;
    }

    start();
    ref.onCancel(stop);
    ref.onResume(start);
    ref.onDispose(() {
      stop();
      c.close();
    });
    return c.stream;
  },
  retry: (_, _) => null,
);

/// Bekleyen kapatma; eylemlerden sonra `ref.invalidate` ile yenilenir.
final powerStateProvider = FutureProvider.autoDispose
    .family<PowerPending?, String>((ref, deviceId) async {
      final s = await ref.watch(agentSessionProvider(deviceId).future);
      return s.powerState();
    }, retry: (_, _) => null);

/// Ses durumu (yalnız `audio.volume` kullanılabilirken izlenir).
final audioProvider = FutureProvider.autoDispose.family<AudioState, String>((
  ref,
  deviceId,
) async {
  final s = await ref.watch(agentSessionProvider(deviceId).future);
  return s.audio();
}, retry: (_, _) => null);

/// Android ses akışları (yalnız `audio.streams` kullanılabilirken izlenir).
final audioStreamsProvider = FutureProvider.autoDispose
    .family<List<StreamVolume>, String>((ref, deviceId) async {
      final s = await ref.watch(agentSessionProvider(deviceId).future);
      return s.audioStreams();
    }, retry: (_, _) => null);

/// Android zil kipi (yalnız `audio.ringer` kullanılabilirken izlenir).
final ringerModeProvider = FutureProvider.autoDispose
    .family<RingerMode, String>((ref, deviceId) async {
      final s = await ref.watch(agentSessionProvider(deviceId).future);
      return s.ringerMode();
    }, retry: (_, _) => null);

/// İşlem listesi: açılışta, yenile düğmesiyle ve sonlandırmadan sonra (`ref.invalidate`).
final processesProvider = FutureProvider.autoDispose
    .family<List<ProcessInfo>, String>((ref, deviceId) async {
      final s = await ref.watch(agentSessionProvider(deviceId).future);
      return s.processes();
    }, retry: (_, _) => null);
