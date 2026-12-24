import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../state/app_prefs.dart';
import '../state/providers.dart';

/// Kapanan yayının küçültülmüş son karesi.
class LastFrame {
  const LastFrame(this.image, this.at);
  final ui.Image image;
  final DateTime at;
}

/// Bundan geniş kare tutulmaz: kutuda silik görünür, yazı okunmaz.
const kLastFrameWidth = 160;

/// Cihazların son kareleri. Yalnız bellektedir; eşleşme kaldırılınca ya da ayar kapanınca silinir.
class LastFramesNotifier extends Notifier<Map<String, LastFrame>> {
  @override
  Map<String, LastFrame> build() {
    unawaited(deleteFrameFile()); // önceki çalışma yarıda kesildiyse
    ref.listen(appPrefsProvider.select((p) => p.screenLastFrame), (_, on) {
      if (!on) state = const {};
    });
    ref.listen(pairedAgentsProvider, (_, next) {
      final ids = next.value?.map((a) => a.deviceId).toSet();
      if (ids == null || state.keys.every(ids.contains)) return;
      state = {
        for (final e in state.entries)
          if (ids.contains(e.key)) e.key: e.value,
      };
    });
    return const {};
  }

  bool get enabled => ref.mounted && ref.read(appPrefsProvider).screenLastFrame;

  /// [bytes]: sıkıştırılmış kare. Çözülemezse eski kare kalır.
  Future<void> put(String deviceId, Uint8List bytes) async {
    final at = DateTime.now();
    try {
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: kLastFrameWidth,
      );
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      if (!enabled) return;
      final paired = ref.read(pairedAgentsProvider).value ?? const [];
      if (!paired.any((a) => a.deviceId == deviceId)) return;
      state = {...state, deviceId: LastFrame(image, at)};
    } catch (_) {} // bozuk kare: çizim ya da eski kare kalır
  }
}

final lastFramesProvider =
    NotifierProvider<LastFramesNotifier, Map<String, LastFrame>>(
      LastFramesNotifier.new,
    );

/// flutter_webrtc'nin kareyi yazdığı geçici dosya (`captureFrame`).
Future<void> deleteFrameFile() async {
  try {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/captureFrame.png');
    if (await f.exists()) await f.delete();
  } catch (_) {} // dosya yok ya da klasöre erişilemiyor
}
