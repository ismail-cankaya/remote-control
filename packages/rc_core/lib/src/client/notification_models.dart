import 'dart:typed_data';

import 'app_models.dart' show parsePngMap;
import 'errors.dart';
import 'pc_models.dart' show asObject, parseTime;

/// Bildirimin telefondaki düğmesi; [reply]: metin ister (ADR-0051).
class NotificationAction {
  const NotificationAction(this.index, this.label, {this.reply = false});
  final int index;
  final String label;
  final bool reply;

  static NotificationAction? tryFromJson(Object? json) => switch (json) {
    {'index': final int i, 'label': final String l, 'reply': final bool r}
        when l.isNotEmpty =>
      NotificationAction(i, l, reply: r),
    _ => null,
  };
}

/// Telefonda açık olan bir bildirim (protocol/README.md §5.14). `toString` içerik yazmaz.
class PhoneNotification {
  const PhoneNotification({
    required this.key,
    required this.package,
    required this.app,
    required this.title,
    required this.text,
    required this.time,
    this.silent = false,
    this.clearable = true,
    this.actions = const [],
  });

  factory PhoneNotification.fromJson(Object? json) {
    final m = asObject(json, 'bildirim');
    String str(String k) {
      final v = m[k];
      if (v is String) return v;
      throw RcProtocolMismatchException('bildirim: $k metin değil');
    }

    bool flag(String k) {
      final v = m[k];
      if (v is bool) return v;
      throw RcProtocolMismatchException('bildirim: $k bool değil');
    }

    final key = str('key');
    final package = str('package');
    if (key.isEmpty || package.isEmpty) {
      throw const RcProtocolMismatchException('bildirim: boş kimlik');
    }
    return PhoneNotification(
      key: key,
      package: package,
      app: str('app'),
      title: str('title'),
      text: str('text'),
      time: parseTime(m['time'], 'time'),
      silent: flag('silent'),
      clearable: flag('clearable'),
      actions: [
        if (m['actions'] case final List<Object?> list)
          for (final a in list.take(maxActions))
            ?NotificationAction.tryFromJson(a),
      ],
    );
  }

  /// `notification.list` sonucu, yeniden eskiye; bozuk kayıt atlanır.
  static List<PhoneNotification> listFromJson(Object? json) {
    final list = asObject(json, 'notification.list')['items'];
    if (list is! List) {
      throw const RcProtocolMismatchException('items liste değil');
    }
    return [for (final e in list.take(maxItems)) ?tryFromJson(e)];
  }

  static PhoneNotification? tryFromJson(Object? json) {
    try {
      return PhoneNotification.fromJson(json);
    } on RcProtocolMismatchException {
      return null;
    }
  }

  static const maxItems = 100;
  static const maxActions = 5;

  /// Android'in bildirim kimliği; aynı kimlikle gelen yenisi günceller.
  final String key;
  final String package;
  final String app;
  final String title;
  final String text;
  final DateTime time;

  /// Telefonda sessiz: PC'de uyarı çıkarmaz.
  final bool silent;

  /// Kapatılabilir mi.
  final bool clearable;

  /// Telefonda izin verilmişse kumandadan basılabilen düğmeler.
  final List<NotificationAction> actions;

  @override
  String toString() => 'PhoneNotification($package)';
}

/// `notification.posted` ve `notification.removed` olayları.
sealed class NotificationEvent {
  const NotificationEvent();
}

/// Yeni ya da güncellenen bildirim.
class NotificationPosted extends NotificationEvent {
  const NotificationPosted(this.item);
  final PhoneNotification item;
}

class NotificationRemoved extends NotificationEvent {
  const NotificationRemoved(this.key);
  final String key;
}

/// Bildirim olayı değilse ya da veri bozuksa null.
NotificationEvent? parseNotificationEvent(
  String event,
  Map<String, Object?>? data,
) {
  switch (event) {
    case 'notification.posted':
      final n = PhoneNotification.tryFromJson(data);
      return n == null ? null : NotificationPosted(n);
    case 'notification.removed':
      final key = data?['key'];
      return key is String ? NotificationRemoved(key) : null;
  }
  return null;
}

/// `notification.icons` sonucu: paket → PNG; simge yoksa ya da geçersizse null.
Map<String, Uint8List?> parseNotificationIcons(Object? json) =>
    parsePngMap(asObject(json, 'notification.icons')['icons']);
