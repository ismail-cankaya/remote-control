import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import 'agent_session.dart';
import 'app_prefs.dart';
import 'bluetooth_link.dart';
import 'device_lock.dart';
import 'open_any_address.dart';
import 'poll.dart';
import 'providers.dart';
import 'reconnect.dart';
import 'transfers.dart';

/// Sistem bilgisi yoklama aralığı (panel görünürken).
const kSystemInfoInterval = Duration(seconds: 3);
const kSystemInfoBluetoothInterval = Duration(seconds: 10);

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
  late LinkPathNotifier _path;
  late LinkChoiceNotifier _choice;
  var _chooseGen = 0;

  /// Son açılan Bluetooth bağlantısının adresi (telefon kendi adresini bildiremez).
  String? _bluetoothAddress;
  Timer? _probe;

  /// Yerine yenisi açılmış, bekleyen isteklerini bitiren oturumlar.
  final _leaving = <AgentSession, Timer>{};
  late OpenSessionsNotifier _openSessions;

  @override
  Future<AgentSession> build() async {
    // Şerit durumu oturum yaşadıkça yaşar (yalnız bu sağlayıcı yazar).
    _link = ref.watch(linkStatusProvider(deviceId).notifier);
    _path = ref.watch(linkPathProvider(deviceId).notifier);
    _choice = ref.watch(linkChoiceProvider(deviceId).notifier);
    _openSessions = ref.read(openSessionsProvider.notifier);
    ref.onDispose(() {
      _probe?.cancel();
      _probe = null;
      _leaving.forEach((s, t) {
        t.cancel();
        s.close();
      });
      _leaving.clear();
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
  ///
  /// Hiçbirine ulaşılamazsa bilgisayara Bluetooth'tan bağlanılır (ADR-0042). Başka hatada
  /// (parmak izi, iptal) yol değiştirilmez.
  ///
  /// Elle seçilen yola ulaşılamazsa seçim Otomatik'e döner: seçim yüzünden bağlantısız kalınmaz.
  Future<AgentSession> _open({bool networkOnly = false}) async {
    if (!networkOnly) {
      try {
        switch (ref.read(linkChoiceProvider(deviceId)).choice) {
          case LinkChoice.auto:
            break;
          case LinkChoice.network:
            return await _open(networkOnly: true);
          case LinkChoice.bluetooth:
            return await _openBluetoothOnly();
        }
      } catch (e) {
        if (!isTransient(e) || !ref.mounted) rethrow;
        _choice.set(LinkChoice.auto, fellBack: true);
      }
    }
    final agents = await ref.read(pairedAgentsProvider.future);
    final a = agents.firstWhere((x) => x.deviceId == deviceId);
    final AgentSession session;
    AgentAddress? address;
    try {
      (session, address) = await openAnyAddress(
        ref.read(agentGatewayProvider),
        a,
      );
    } catch (e) {
      if (!isTransient(e)) rethrow;
      final bt = networkOnly ? null : await _openBluetooth(a);
      if (bt == null) rethrow;
      _learn(a, bt.info, viaBluetooth: true);
      return _opened(bt, LinkPath.bluetooth);
    }
    if (address != a.addresses.first) {
      unawaited(
        ref
            .read(pairedAgentsProvider.notifier)
            .promote(deviceId, address)
            .catchError((Object _) {}),
      );
    }
    _learn(a, session.info, viaBluetooth: false);
    return _opened(session, LinkPath.network);
  }

  T _opened<T extends AgentSession?>(T s, LinkPath path) {
    if (!ref.mounted) return s;
    _path.set(path);
    _probe?.cancel();
    _probe =
        path == LinkPath.bluetooth &&
            ref.read(linkChoiceProvider(deviceId)).choice == LinkChoice.auto
        ? Timer.periodic(
            ref.read(networkProbeIntervalProvider),
            (_) => _tryNetwork(),
          )
        : null;
    return s;
  }

  Future<AgentSession> _openBluetoothOnly() async {
    final agents = await ref.read(pairedAgentsProvider.future);
    final a = agents.firstWhere((x) => x.deviceId == deviceId);
    final s = await _connectBluetooth(a);
    if (s == null) throw const RcUnreachableException('Bluetooth', 0, '');
    _learn(a, s.info, viaBluetooth: true);
    return _opened(s, LinkPath.bluetooth);
  }

  /// Bu cihazda ya da bilgisayarda Bluetooth yolu yoksa null.
  Future<AgentSession?> _connectBluetooth(PairedAgent a) async {
    final tunnel = ref.read(bluetoothTunnelProvider);
    if (tunnel == null) return null;
    final gateway = ref.read(agentGatewayProvider);
    final addresses = await bluetoothAddressesOf(ref, tunnel, a);
    if (addresses.isEmpty) return null;
    Object? failure;
    for (final address in addresses) {
      try {
        final s = await gateway.openBluetooth(a, await tunnel.open(address));
        _bluetoothAddress = address;
        return s;
      } catch (e) {
        // Tahmin edilen adreste başka bir telefon çıktı: kimlik hatası sayılmaz.
        final guess = addresses.length > 1 || a.bluetoothAddress == null;
        final other =
            guess && a.platform == 'android' && e is RcPinMismatchException;
        if (!isTransient(e) && !other) rethrow;
        if (!other) failure = e;
      }
    }
    throw failure ?? const RcUnreachableException('Bluetooth', 0, '');
  }

  Future<AgentSession?> _openBluetooth(PairedAgent a) async {
    try {
      return await _connectBluetooth(a);
    } catch (e) {
      if (!isTransient(e)) rethrow;
      return null; // ağın hatası gösterilir
    }
  }

  /// Bluetooth'tayken ağ geldiyse ona geçer. Yeni oturum açılmadan eskisi bırakılmaz; bekleyen
  /// istekler eskisinde biter, hiçbiri yinelenmez.
  Future<void> _tryNetwork() async {
    if (_opening || _current == null || _retry != null) return;
    final app = SchedulerBinding.instance.lifecycleState;
    if (app == AppLifecycleState.hidden || app == AppLifecycleState.paused) {
      return;
    }
    _opening = true;
    try {
      final agents = await ref.read(pairedAgentsProvider.future);
      final a = agents.firstWhere((x) => x.deviceId == deviceId);
      if (!await ref.read(agentGatewayProvider).reachable(a) || !ref.mounted) {
        return;
      }
      final s = await _open(networkOnly: true);
      if (!ref.mounted) {
        await s.close();
        return;
      }
      _swap(s);
      ref.read(transfersProvider.notifier).resumeInterrupted(deviceId);
    } on RcPinMismatchException {
      _probe?.cancel(); // o yol kendiliğinden yeniden denenmez
    } catch (_) {
      // Bluetooth bağlantısı sürer; sonraki yoklamada yeniden denenir.
    } finally {
      _opening = false;
    }
  }

  /// Çalışan oturumun yerine yenisini koyar; eskisi bekleyen isteklerini bitirip kapanır.
  void _swap(AgentSession s) {
    final old = _current;
    _retry?.cancel();
    _retry = null;
    _attempt = 0;
    _adopt(s);
    state = AsyncData(s);
    _link.set(LinkStatus.up);
    if (old != null) {
      _leaving[old] = Timer(RcConnection.bluetoothTimeout, () {
        _leaving.remove(old);
        old.close();
      });
    }
  }

  /// Bağlantı yolunu elle seçer. Yeni yol açılamazsa hata fırlatılır, eski bağlantı ve seçim
  /// kalır. Arka arkaya seçimde yalnız sonuncusu geçerlidir.
  Future<void> choose(LinkChoice c) async {
    final gen = ++_chooseGen;
    bool stale() => !ref.mounted || gen != _chooseGen;
    while (_opening) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (stale()) return;
    }
    final path = ref.read(linkPathProvider(deviceId));
    final want = switch (c) {
      LinkChoice.auto => path,
      LinkChoice.network => LinkPath.network,
      LinkChoice.bluetooth => LinkPath.bluetooth,
    };
    if (want == path || _current == null) {
      _choice.set(c);
      _opened(null, path);
      if (c == LinkChoice.auto && path == LinkPath.bluetooth) {
        await _tryNetwork();
      }
      return;
    }
    _opening = true;
    final before = ref.read(linkChoiceProvider(deviceId)).choice;
    _choice.set(c);
    try {
      final s = want == LinkPath.network
          ? await _open(networkOnly: true)
          : await _openBluetoothOnly();
      if (stale()) {
        if (ref.mounted) _opened(null, path);
        await s.close();
        return;
      }
      _swap(s);
      if (want == LinkPath.network) {
        ref.read(transfersProvider.notifier).resumeInterrupted(deviceId);
      }
    } catch (_) {
      if (ref.mounted) {
        _choice.set(before);
        _opened(null, path);
      }
      if (!stale()) rethrow;
    } finally {
      _opening = false;
    }
  }

  /// Bağlantıda öğrenilenleri kaydeder: tür, sürüm ve öteki yolun adresi.
  void _learn(PairedAgent a, DeviceInfo info, {required bool viaBluetooth}) {
    final lan = viaBluetooth ? info.lanAddress : null;
    final bluetooth =
        info.bluetoothAddress ?? (viaBluetooth ? _bluetoothAddress : null);
    if (a.platform != info.platform ||
        a.osVersion != info.osVersion ||
        (bluetooth != null && a.bluetoothAddress != bluetooth) ||
        (lan != null && !a.addresses.contains(lan))) {
      unawaited(
        ref
            .read(pairedAgentsProvider.notifier)
            .setInfo(
              deviceId,
              platform: info.platform,
              osVersion: info.osVersion,
              bluetoothAddress: bluetooth,
              lanAddress: lan,
            )
            .catchError((Object _) {}), // sonraki bağlantıda yeniden denenir
      );
    }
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
      if (ref.read(linkPathProvider(deviceId)) == LinkPath.network) {
        ref.read(transfersProvider.notifier).resumeInterrupted(deviceId);
      }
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

/// Güncel yetenekler: ilk sorgu + `device.capabilitiesChanged` olayları. Bu cihazda kilitli
/// işlevlerinki [CapabilityState.locked] olur.
final capabilitiesProvider = StreamProvider.autoDispose
    .family<Capabilities, String>((ref, deviceId) {
      final s = ref.watch(agentSessionProvider(deviceId)).value;
      if (s == null) return const Stream.empty();
      final c = StreamController<Capabilities>();
      var gotEvent = false;
      Capabilities? last;
      var locked = const <LockFunction>{};
      void send(Capabilities caps) {
        last = caps;
        if (c.isClosed) return;
        c.add(caps.withLocked({for (final f in locked) ...f.caps}));
      }

      ref.listen(lockedFunctionsProvider, (_, now) {
        locked = now;
        if (last case final l?) send(l);
      }, fireImmediately: true);
      final sub = s.capabilityChanges.listen((caps) {
        gotEvent = true;
        send(caps);
      }, onError: (Object e) {});
      s.capabilities().then(
        (caps) {
          // Sorgu yanıtından önce olay geldiyse olay daha güncel.
          if (!gotEvent) send(caps);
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
final systemInfoProvider = StreamProvider.autoDispose
    .family<SystemInfo, String>((ref, deviceId) {
      final s = ref.watch(agentSessionProvider(deviceId)).value;
      // Yeniden bağlanırken kopan oturum yoklanmaz; son bilgi ekranda kalır.
      if (s == null || ref.watch(linkStatusProvider(deviceId)).reconnecting) {
        return const Stream.empty();
      }
      final slow = ref.watch(linkPathProvider(deviceId)) == LinkPath.bluetooth;
      return pollWhileVisible(
        ref,
        slow ? kSystemInfoBluetoothInterval : kSystemInfoInterval,
        s.systemInfo,
      );
    }, retry: (_, _) => null);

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
