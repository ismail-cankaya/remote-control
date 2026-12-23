import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import 'panel_providers.dart';
import 'poll.dart';
import 'reconnect.dart';

/// Kart görünürken çalan medyanın yenilenme aralığı.
const kNowPlayingInterval = Duration(seconds: 2);

/// Bilgisayarda çalan medya (ADR-0059); yalnız `media.nowPlaying` varken izlenir.
final nowPlayingProvider = StreamProvider.autoDispose
    .family<NowPlaying, String>((ref, deviceId) {
      final s = ref.watch(agentSessionProvider(deviceId)).value;
      if (s == null || ref.watch(linkStatusProvider(deviceId)).reconnecting) {
        return const Stream.empty();
      }
      return pollWhileVisible(ref, kNowPlayingInterval, s.nowPlaying);
    }, retry: (_, _) => null);

/// Parçanın kapağı. Bluetooth'ta ve kapak değişmişse hata olur; kart simge gösterir.
final mediaArtProvider = FutureProvider.autoDispose
    .family<Uint8List, ({String deviceId, String art})>((ref, k) async {
      final s = await ref.watch(agentSessionProvider(k.deviceId).future);
      return s.mediaArt(k.art);
    }, retry: (_, _) => null);
