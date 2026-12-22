import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// [fetch]'i hemen ve sonra [interval] aralıkla çağırır. Dinleyenler duraklayınca (sayfa
/// görünmüyor) yoklama da durur; dönünce hemen yenilenir. Aynı anda tek istek açıktır.
Stream<T> pollWhileVisible<T>(
  Ref ref,
  Duration interval,
  Future<T> Function() fetch,
) {
  final c = StreamController<T>();
  var busy = false;
  Future<void> tick() async {
    if (busy) return;
    busy = true;
    try {
      final v = await fetch();
      if (!c.isClosed) c.add(v);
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
    timer = Timer.periodic(interval, (_) => tick());
  }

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
}
