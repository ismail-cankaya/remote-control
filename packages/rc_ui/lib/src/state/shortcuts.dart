import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

/// Kısayol panelinin hazır eylemleri.
enum ShortcutAction {
  playPause,
  previous,
  next,
  mute,
  volumeDown,
  volumeUp,
  lock,
}

/// Bir cihazdaki en çok kısayol.
const kMaxShortcuts = 24;

/// Kısayol panelindeki bir düğme (ADR-0046): uygulama ya da hazır eylem. Serbest
/// komut ya da metin yoktur.
@immutable
sealed class Shortcut {
  const Shortcut();

  Map<String, Object?> toJson();

  /// Bozuk ya da tanınmayan kayıt null döner.
  static Shortcut? tryParse(Object? json) {
    if (json is! Map) return null;
    return switch (json) {
      {'app': final String id, 'name': final String name} when id.isNotEmpty =>
        AppShortcut(id, name),
      {'action': final String a} => switch (ShortcutAction.values
          .where((v) => v.name == a)
          .firstOrNull) {
        final v? => ActionShortcut(v),
        null => null,
      },
      _ => null,
    };
  }

  /// Çalışması için ajanda gereken yetenek.
  String get cap;

  @override
  bool operator ==(Object other) =>
      other is Shortcut && '${toJson()}' == '${other.toJson()}';
  @override
  int get hashCode => '${toJson()}'.hashCode;
}

class AppShortcut extends Shortcut {
  const AppShortcut(this.id, this.name);
  final String id;
  final String name;
  @override
  String get cap => Cap.appLaunch;
  @override
  Map<String, Object?> toJson() => {'app': id, 'name': name};
}

class ActionShortcut extends Shortcut {
  const ActionShortcut(this.action);
  final ShortcutAction action;
  @override
  String get cap => switch (action) {
    ShortcutAction.playPause ||
    ShortcutAction.previous ||
    ShortcutAction.next => Cap.audioMedia,
    ShortcutAction.mute ||
    ShortcutAction.volumeDown ||
    ShortcutAction.volumeUp => Cap.audioVolume,
    ShortcutAction.lock => Cap.powerLock,
  };
  @override
  Map<String, Object?> toJson() => {'action': action.name};
}

/// Panelin bir sayfası.
@immutable
class ShortcutPage {
  const ShortcutPage(this.items, {this.name = ''});
  final String name;
  final List<Shortcut> items;

  Map<String, Object?> toJson() => {
    if (name.isNotEmpty) 'name': name,
    'items': [for (final s in items) s.toJson()],
  };

  static ShortcutPage? tryParse(Object? json) => switch (json) {
    {'items': final List<Object?> items} => ShortcutPage(
      [for (final i in items.take(kMaxShortcuts)) ?Shortcut.tryParse(i)],
      name: switch (json['name']) {
        final String n => n,
        _ => '',
      },
    ),
    _ => null,
  };
}

/// Kullanıcı düzenlemeden önce görünenler.
const defaultShortcuts = [
  ShortcutPage([
    ActionShortcut(ShortcutAction.previous),
    ActionShortcut(ShortcutAction.playPause),
    ActionShortcut(ShortcutAction.next),
    ActionShortcut(ShortcutAction.volumeDown),
    ActionShortcut(ShortcutAction.volumeUp),
    ActionShortcut(ShortcutAction.mute),
    ActionShortcut(ShortcutAction.lock),
  ]),
];
