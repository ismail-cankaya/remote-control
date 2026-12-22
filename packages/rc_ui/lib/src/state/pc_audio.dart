import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import 'app_prefs.dart';
import 'providers.dart';

enum PcAudioStatus { stopped, connecting, playing, reconnecting, failed }

/// Dinlemenin durumu; aynı anda tek bilgisayar dinlenir.
@immutable
class PcAudioState {
  const PcAudioState({
    this.deviceId,
    this.status = PcAudioStatus.stopped,
    this.error,
  });
  final String? deviceId;
  final PcAudioStatus status;

  /// [PcAudioStatus.failed] nedeni: denied, unsupported, busy, no_session, unpaired, pin,
  /// connection.
  final String? error;

  factory PcAudioState.fromEvent(Object? e) {
    if (e is! Map) return const PcAudioState();
    String? text(String key) => switch (e[key]) {
      final String v => v,
      _ => null,
    };
    return PcAudioState(
      deviceId: text('deviceId'),
      status:
          PcAudioStatus.values.asNameMap()[text('status')] ??
          PcAudioStatus.stopped,
      error: text('code'),
    );
  }

  bool get active =>
      status != PcAudioStatus.stopped && status != PcAudioStatus.failed;
}

/// Bilgisayarın sesini bu cihazda çalan taraf (Android `PcAudioChannel`, ADR-0047).
abstract interface class PcAudioPlayer {
  Future<void> start(
    PairedAgent agent, {
    required int bufferMs,
    required bool low,
  });
  Future<void> stop();

  /// Durum değişince (dinlenince önce şimdiki durum: ses uygulama kapalıyken de sürebilir).
  Stream<PcAudioState> get events;
}

class ChannelPcAudioPlayer implements PcAudioPlayer {
  const ChannelPcAudioPlayer();
  static const _methods = MethodChannel('rc/pcAudio');
  static const _events = EventChannel('rc/pcAudio/status');

  @override
  Future<void> start(
    PairedAgent agent, {
    required int bufferMs,
    required bool low,
  }) => _methods.invokeMethod<void>('start', {
    'bufferMs': bufferMs,
    'low': low,
    'deviceId': agent.deviceId,
    'name': agent.name,
    'host': agent.host,
    'port': agent.port,
    'fingerprint': agent.fingerprint,
    'token': agent.token,
  });

  @override
  Future<void> stop() => _methods.invokeMethod<void>('stop');

  @override
  Stream<PcAudioState> get events =>
      _events.receiveBroadcastStream().map(PcAudioState.fromEvent);
}

/// Telefonda [ChannelPcAudioPlayer]; null: bu cihaz bilgisayar sesi çalmaz (masaüstü).
final pcAudioPlayerProvider = Provider<PcAudioPlayer?>((_) => null);

class PcAudioNotifier extends Notifier<PcAudioState> {
  @override
  PcAudioState build() {
    // Ayar dinlerken değişirse yayın yeni ayarla yeniden açılır; PC yeniden sormaz.
    ref.listen(appPrefsProvider.select((p) => (p.pcAudioDelay, p.pcAudioLow)), (
      _,
      _,
    ) {
      if (state.deviceId case final id? when state.active) unawaited(start(id));
    });
    final player = ref.watch(pcAudioPlayerProvider);
    if (player != null) {
      final sub = player.events.listen((e) => state = e);
      ref.onDispose(sub.cancel);
    }
    return const PcAudioState();
  }

  Future<void> start(String deviceId) async {
    final player = ref.read(pcAudioPlayerProvider)!;
    state = PcAudioState(deviceId: deviceId, status: PcAudioStatus.connecting);
    try {
      final agents = await ref.read(pairedAgentsProvider.future);
      final prefs = ref.read(appPrefsProvider);
      await player.start(
        agents.firstWhere((a) => a.deviceId == deviceId),
        bufferMs: prefs.pcAudioDelay.bufferMs,
        low: prefs.pcAudioLow,
      );
    } on Exception {
      state = PcAudioState(
        deviceId: deviceId,
        status: PcAudioStatus.failed,
        error: 'connection',
      );
    }
  }

  Future<void> stop() async {
    await ref.read(pcAudioPlayerProvider)?.stop();
    state = PcAudioState(deviceId: state.deviceId);
  }
}

final pcAudioProvider = NotifierProvider<PcAudioNotifier, PcAudioState>(
  PcAudioNotifier.new,
);
