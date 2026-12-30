import 'package:flutter/foundation.dart';

import '../nav/device_sections.dart';

/// Telefonun ana sayfasındaki tuşların sayısı ve sırası (7.3.0). İlk [count] tuş ana sayfadadır;
/// cihazda olmayan işlevin yerine sıradaki gelir.
@immutable
class QuickKeys {
  const QuickKeys({this.count = 4, this.order = defaults});

  static const counts = [2, 4, 6];

  /// Ekranın kendi kutusu, Dosyalar ve Dijital dengenin kendi sekmesi vardır.
  static const defaults = [
    DeviceSection.input,
    DeviceSection.apps,
    DeviceSection.audio,
    DeviceSection.power,
    DeviceSection.keys,
    DeviceSection.networkGuard,
    DeviceSection.shortcuts,
    DeviceSection.messages,
    DeviceSection.presentation,
    DeviceSection.gamepad,
    DeviceSection.photoBackup,
    DeviceSection.folderSync,
    DeviceSection.call,
  ];

  final int count;

  /// [defaults]'taki her işlev bir kez.
  final List<DeviceSection> order;

  bool get isDefault => count == 4 && listEquals(order, defaults);

  QuickKeys withCount(int n) => QuickKeys(count: n, order: order);

  /// Sıradaki [from] tuşunu [to] yerine taşır.
  QuickKeys moved(int from, int to) {
    final next = [...order];
    next.insert(to, next.removeAt(from));
    return QuickKeys(count: count, order: next);
  }

  /// [s] ana sayfadaki son tuşla yer değiştirir.
  QuickKeys shown(DeviceSection s) {
    final next = [...order];
    final i = next.indexOf(s);
    next[i] = next[count - 1];
    next[count - 1] = s;
    return QuickKeys(count: count, order: next);
  }

  Map<String, Object?> toJson() => {
    'count': count,
    'order': [for (final s in order) s.name],
  };

  /// Tanınmayan ve yinelenen adlar atlanır, eksikler sona eklenir (yeni sürümde gelen işlev).
  factory QuickKeys.fromJson(Object? json) {
    if (json is! Map) return const QuickKeys();
    return QuickKeys(
      count: switch (json['count']) {
        final int n when counts.contains(n) => n,
        _ => 4,
      },
      order: List.unmodifiable(<DeviceSection>{
        if (json['order'] case final List<Object?> l)
          for (final name in l)
            for (final s in defaults)
              if (s.name == name) s,
        ...defaults,
      }),
    );
  }
}
