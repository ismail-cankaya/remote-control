import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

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

  bool get active =>
      status != PcAudioStatus.stopped && status != PcAudioStatus.failed;
}

/// Bilgisayarın sesini bu cihazda çalan taraf (Android `PcAudioChannel`, ADR-0047).
abstract interface class PcAudioPlayer {
  Future<void> start(PairedAgent agent);
  Future<void> stop();

  /// (durum, hata kodu).
  Stream<(PcAudioStatus, String?)> get events;
}

class ChannelPcAudioPlayer implements PcAudioPlayer {
  const ChannelPcAudioPlayer();
  static const _methods = MethodChannel('rc/pcAudio');
  static const _events = EventChannel('rc/pcAudio/status');

  @override
  Future<void> start(PairedAgent agent) =>
      _methods.invokeMethod<void>('start', {
        'host': agent.host,
        'port': agent.port,
        'fingerprint': agent.fingerprint,
        'token': agent.token,
      });

  @override
  Future<void> stop() => _methods.invokeMethod<void>('stop');

  @override
  Stream<(PcAudioStatus, String?)> get events =>
      _events.receiveBroadcastStream().map(
        (e) => switch (e) {
          {'status': final String s} => (
            PcAudioStatus.values.asNameMap()[s] ?? PcAudioStatus.stopped,
            switch (e['code']) {
              final String c => c,
              _ => null,
            },
          ),
          _ => (PcAudioStatus.stopped, null),
        },
      );
}

/// Telefonda [ChannelPcAudioPlayer]; null: bu cihaz bilgisayar sesi çalmaz (masaüstü).
final pcAudioPlayerProvider = Provider<PcAudioPlayer?>((_) => null);

class PcAudioNotifier extends Notifier<PcAudioState> {
  @override
  PcAudioState build() {
    final player = ref.watch(pcAudioPlayerProvider);
    if (player != null) {
      final sub = player.events.listen((e) {
        final (status, error) = e;
        state = PcAudioState(
          deviceId: state.deviceId,
          status: status,
          error: error,
        );
      });
      ref.onDispose(sub.cancel);
    }
    return const PcAudioState();
  }

  Future<void> start(String deviceId) async {
    final player = ref.read(pcAudioPlayerProvider)!;
    state = PcAudioState(deviceId: deviceId, status: PcAudioStatus.connecting);
    try {
      final agents = await ref.read(pairedAgentsProvider.future);
      await player.start(agents.firstWhere((a) => a.deviceId == deviceId));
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
