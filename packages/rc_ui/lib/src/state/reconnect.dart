import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

final _rand = Random();

/// [attempt]. yeniden bağlanma denemesinden önceki bekleme (ADR-0034 §2): 1, 2, 4, 8, 16, 30 sn,
/// sonra 30 sn'de sabit; ±%20 sapma. [jitter] 0..1 (verilmezse rastgele; 0,5 sapmasız).
Duration reconnectDelay(int attempt, {double? jitter}) {
  final base = attempt >= 6 ? 30 : 1 << (attempt - 1).clamp(0, 4);
  final factor = 0.8 + 0.4 * (jitter ?? _rand.nextDouble());
  return Duration(milliseconds: (base * 1000 * factor).round());
}

/// Yalnız geçici hatalar otomatik denenir (ADR-0034 §1). Parmak izi uyuşmazlığı, eşleştirme
/// iptali, ajanın yetki hataları ve protokol uyuşmazlığı denenmez: güvenlik uyarısı gizlenmez.
bool isTransient(Object e) =>
    e is RcConnectionClosedException ||
    e is RcUnreachableException ||
    e is RcTimeoutException;

/// Kopan bağlantının durumu: [attempt] 0 ise bağlı (ya da kalıcı hata ekranında).
class LinkStatus {
  const LinkStatus(this.attempt);
  static const up = LinkStatus(0);
  final int attempt;
  bool get reconnecting => attempt > 0;
}

class LinkStatusNotifier extends Notifier<LinkStatus> {
  LinkStatusNotifier(this.deviceId);
  final String deviceId;

  @override
  LinkStatus build() => LinkStatus.up;

  void set(LinkStatus s) => state = s;
}

/// Cihaz panelinin bağlantı durumu ("Yeniden bağlanıyor… (n. deneme)" şeridi).
final linkStatusProvider = NotifierProvider.autoDispose
    .family<LinkStatusNotifier, LinkStatus, String>(LinkStatusNotifier.new);

/// Deneme bekleme süresi (testlerde değiştirilebilir).
final reconnectDelayProvider = Provider<Duration Function(int attempt)>(
  (ref) => reconnectDelay,
);
