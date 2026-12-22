import 'dart:convert';
import 'dart:typed_data';

import 'errors.dart';
import 'pc_models.dart';

/// Uygulamanın geldiği yer (protocol/README.md §5.11). Tanınmayan değer [other] sayılır.
enum AppSource {
  /// Başlat menüsü ve Microsoft Store.
  start,
  steam,
  epic,
  other;

  static AppSource parse(Object? v) =>
      values.where((s) => s != other && s.name == v).firstOrNull ?? other;
}

/// PC'de yüklü bir uygulama ya da oyun.
class AppInfo {
  const AppInfo({required this.id, required this.name, required this.source});

  /// Eksik kimlik ya da ad: null (o kayıt atlanır).
  static AppInfo? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    if (id is! String || id.isEmpty || name is! String || name.isEmpty) {
      return null;
    }
    return AppInfo(id: id, name: name, source: AppSource.parse(json['source']));
  }

  /// Ajanın verdiği opak kimlik.
  final String id;
  final String name;
  final AppSource source;
}

/// `app.list` yanıtı.
class AppList {
  const AppList(this.apps, {required this.ready});

  static const maxApps = 2000;

  factory AppList.fromJson(Object? json) {
    final m = asObject(json, 'app.list');
    final ready = m['ready'];
    final list = m['apps'];
    if (ready is! bool || list is! List) {
      throw const RcProtocolMismatchException('app.list: ready ya da apps');
    }
    final seen = <String>{};
    return AppList([
      for (final e in list.take(maxApps))
        if (AppInfo.tryFromJson(e) case final a? when seen.add(a.id)) a,
    ], ready: ready);
  }

  final List<AppInfo> apps;

  /// false: PC hâlâ tarıyor; [apps] boş ya da önceki listedir.
  final bool ready;
}

/// `app.icons` yanıtı: kimlik → PNG; null değer o uygulamanın simgesi yok demektir. Bozuk
/// simge de null sayılır. Yanıtta olmayan kimlik daha sonra yeniden istenebilir.
Map<String, Uint8List?> parseAppIcons(Object? json) {
  return parsePngMap(asObject(json, 'app.icons')['icons']);
}

/// Kimlik → base64 PNG nesnesi; PNG olmayan değer null olur.
Map<String, Uint8List?> parsePngMap(Object? json) {
  final icons = asObject(json, 'icons');
  return {for (final e in icons.entries) e.key: _png(e.value)};
}

Uint8List? _png(Object? v) {
  if (v is! String) return null;
  try {
    final b = base64Decode(v);
    const sig = [0x89, 0x50, 0x4e, 0x47];
    if (b.length < 8) return null;
    for (var i = 0; i < sig.length; i++) {
      if (b[i] != sig[i]) return null;
    }
    return b;
  } on FormatException {
    return null;
  }
}

/// PC'de açık bir pencere (§5.12).
class WindowInfo {
  const WindowInfo({
    required this.id,
    required this.title,
    required this.app,
    this.appId,
    this.active = false,
    this.minimized = false,
  });

  static const maxWindows = 200;

  static WindowInfo? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final title = json['title'];
    if (id is! String || id.isEmpty || title is! String) return null;
    final app = json['app'];
    final appId = json['appId'];
    return WindowInfo(
      id: id,
      title: title,
      app: app is String ? app : '',
      appId: appId is String ? appId : null,
      active: json['active'] == true,
      minimized: json['minimized'] == true,
    );
  }

  static List<WindowInfo> listFromJson(Object? json) {
    final list = asObject(json, 'window.list')['windows'];
    if (list is! List) {
      throw const RcProtocolMismatchException('windows liste değil');
    }
    return [for (final e in list.take(maxWindows)) ?WindowInfo.tryFromJson(e)];
  }

  final String id;
  final String title;

  /// Programın adı; bilinmiyorsa boş.
  final String app;

  /// Varsa [AppInfo.id] (simge için).
  final String? appId;
  final bool active;
  final bool minimized;
}
