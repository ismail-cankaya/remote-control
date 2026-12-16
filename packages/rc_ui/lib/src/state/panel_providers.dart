import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import 'agent_session.dart';
import 'providers.dart';

/// Sistem bilgisi yoklama aralığı (panel görünürken).
const kSystemInfoInterval = Duration(seconds: 3);

/// Panel açıkken ajana tek kalıcı bağlantı. Bağlantı koparsa hata durumuna geçer
/// ([RcConnectionClosedException]); [reconnect] yeniden bağlanır. Hatalar otomatik
/// yeniden denenmez (parmak izi uyuşmazlığında yeniden bağlanmak uyarıyı gizler).
class AgentSessionNotifier extends AsyncNotifier<AgentSession> {
  AgentSessionNotifier(this.deviceId);
  final String deviceId;

  @override
  Future<AgentSession> build() async {
    final agents = await ref.read(pairedAgentsProvider.future);
    final a = agents.firstWhere((x) => x.deviceId == deviceId);
    final s = await ref.read(agentGatewayProvider).open(a);
    if (!ref.mounted) {
      await s.close();
      throw const RcConnectionClosedException();
    }
    ref.onDispose(s.close);
    s.done.then((_) {
      if (ref.mounted && identical(state.value, s)) {
        state = AsyncError(
          const RcConnectionClosedException(),
          StackTrace.current,
        );
      }
    });
    return s;
  }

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
final systemInfoProvider = StreamProvider.autoDispose
    .family<SystemInfo, String>((ref, deviceId) {
      final s = ref.watch(agentSessionProvider(deviceId)).value;
      if (s == null) return const Stream.empty();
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

      tick();
      final timer = Timer.periodic(kSystemInfoInterval, (_) => tick());
      ref.onDispose(() {
        timer.cancel();
        c.close();
      });
      return c.stream;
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
