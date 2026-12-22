import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Sunum süresi; sayfadan çıkılsa da işler.
@immutable
class PresentationClock {
  const PresentationClock({this.elapsed = Duration.zero, this.running = false});
  final Duration elapsed;
  final bool running;
}

/// Zaman kaynağı (testlerde sahte).
final presentationNowProvider = Provider<DateTime Function()>(
  (_) => DateTime.now,
);

class PresentationClockNotifier extends Notifier<PresentationClock> {
  Timer? _tick;
  DateTime? _since;
  Duration _before = Duration.zero;

  DateTime get _now => ref.read(presentationNowProvider)();

  @override
  PresentationClock build() {
    ref.onDispose(() => _tick?.cancel());
    return const PresentationClock();
  }

  Duration get _elapsed => switch (_since) {
    final s? => _before + _now.difference(s),
    null => _before,
  };

  void start() {
    if (_since != null) return;
    _since = _now;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _publish());
    _publish();
  }

  void pause() {
    _before = _elapsed;
    _since = null;
    _tick?.cancel();
    _publish();
  }

  void reset() {
    _before = Duration.zero;
    if (_since != null) _since = _now;
    _publish();
  }

  void _publish() =>
      state = PresentationClock(elapsed: _elapsed, running: _since != null);
}

final presentationClockProvider =
    NotifierProvider<PresentationClockNotifier, PresentationClock>(
      PresentationClockNotifier.new,
    );
