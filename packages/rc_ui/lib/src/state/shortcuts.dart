import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';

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

/// Bir sayfadaki en çok kısayol.
const kMaxShortcuts = 24;

/// Bir cihazdaki en çok kısayol sayfası.
const kMaxShortcutPages = 8;

/// Tuş bileşimindeki en çok tuş (ajanın sınırı, protokol §5.7).
const kMaxShortcutKeys = 4;

/// Kısayol panelindeki bir düğme (ADR-0046): uygulama, tuş birleşimi ya da hazır eylem. Serbest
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
      {'keys': final List<Object?> keys, 'name': final String name}
          when keys.isNotEmpty &&
              keys.length <= kMaxShortcutKeys &&
              keys.toSet().length == keys.length &&
              keys.every(
                (k) => comboModifiers.containsKey(k) || comboKeys.contains(k),
              ) =>
        KeyShortcut(
          keys.cast<String>(),
          name,
          icon: shortcutIcons.containsKey(json['icon'])
              ? json['icon'] as String
              : null,
        ),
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

class KeyShortcut extends Shortcut {
  const KeyShortcut(this.keys, this.name, {this.icon});

  /// W3C tuş kodları; değiştiriciler önce.
  final List<String> keys;
  final String name;

  /// [shortcutIcons] adı; null: klavye.
  final String? icon;
  @override
  String get cap => Cap.inputKeys;
  @override
  Map<String, Object?> toJson() => {'keys': keys, 'name': name, 'icon': ?icon};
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

/// Tuş birleşimine seçilebilen simgeler.
const shortcutIcons = <String, IconData>{
  'keyboard': Icons.keyboard_outlined,
  'copy': Icons.content_copy,
  'paste': Icons.content_paste,
  'cut': Icons.content_cut,
  'undo': Icons.undo,
  'redo': Icons.redo,
  'save': Icons.save_outlined,
  'search': Icons.search,
  'camera': Icons.screenshot_monitor_outlined,
  'windows': Icons.grid_view_outlined,
  'desktop': Icons.desktop_windows_outlined,
  'fullscreen': Icons.fullscreen,
  'close': Icons.close,
  'mic': Icons.mic_off_outlined,
  'refresh': Icons.refresh,
  'star': Icons.star_outline,
};

/// Değiştirici tuşların kodu → etiketi.
const comboModifiers = {
  'ControlLeft': 'Ctrl',
  'ShiftLeft': 'Shift',
  'AltLeft': 'Alt',
  'MetaLeft': 'Win',
};

/// Seçilebilen asıl tuşlar, listedeki sırasıyla.
final comboKeys = <String>[
  for (var c = 0x41; c <= 0x5a; c++) 'Key${String.fromCharCode(c)}',
  for (var d = 0; d <= 9; d++) 'Digit$d',
  for (var f = 1; f <= 12; f++) 'F$f',
  'Escape', 'Tab', 'Enter', 'Space', 'Backspace', 'Delete', 'Insert', //
  'Home', 'End', 'PageUp', 'PageDown', //
  'ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'PrintScreen',
];

/// Tuş kodunun etiketi (`KeyC` → `C`).
String keyLabel(RcLocalizations l10n, String code) =>
    comboModifiers[code] ??
    switch (code) {
      'Escape' => 'Esc',
      'Space' => l10n.comboSpace,
      'ArrowUp' => '↑',
      'ArrowDown' => '↓',
      'ArrowLeft' => '←',
      'ArrowRight' => '→',
      _ when code.startsWith('Key') => code.substring(3),
      _ when code.startsWith('Digit') => code.substring(5),
      _ => code,
    };

String comboLabel(RcLocalizations l10n, List<String> keys) =>
    keys.map((k) => keyLabel(l10n, k)).join(' + ');
