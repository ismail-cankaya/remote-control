import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../nav/device_sections.dart';
import '../../nav/nav_state.dart';
import '../../state/app_prefs.dart';
import '../../state/apps_providers.dart';
import '../../state/panel_providers.dart';
import '../../state/shortcuts.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/motion.dart';
import '../../widgets/page_frame.dart';
import '../../widgets/rc_box.dart';
import '../panel/format.dart';
import '../panel/panel_common.dart';
import '../panel/processes_tab.dart' show foldForSearch;
import '../settings/look_settings.dart';
import 'app_actions.dart';
import 'apps_page.dart' show AppIcon;

List<ShortcutPage> shortcutsOf(AppPrefs p, String deviceId) =>
    p.shortcuts[deviceId] ?? defaultShortcuts;

/// Sayfanın adı; adsızsa sırası.
String pageName(RcLocalizations l, ShortcutPage p, int index) =>
    p.name.isEmpty ? l.shortcutPageNumber(index + 1) : p.name;

String shortcutLabel(RcLocalizations l, Shortcut s) => switch (s) {
  AppShortcut(:final name) => name,
  KeyShortcut(:final keys, :final name) =>
    name.isEmpty ? comboLabel(l, keys) : name,
  ActionShortcut(:final action) => switch (action) {
    ShortcutAction.playPause => l.mediaPlayPause,
    ShortcutAction.previous => l.mediaPrevious,
    ShortcutAction.next => l.mediaNext,
    ShortcutAction.mute => l.shortcutMute,
    ShortcutAction.volumeDown => l.shortcutVolumeDown,
    ShortcutAction.volumeUp => l.shortcutVolumeUp,
    ShortcutAction.lock => l.actionLock,
  },
};

/// Kısayolu cihazda çalıştırır; hata bildirimle gösterilir.
Future<void> runShortcut(
  BuildContext context,
  WidgetRef ref,
  String deviceId,
  Shortcut s,
) async {
  final session = ref.read(agentSessionProvider(deviceId)).value;
  if (session == null) return;
  if (s case AppShortcut(:final id, :final name)) {
    await AppActions(
      context,
      ref,
      deviceId,
      offerScreen: false,
    ).launch(AppInfo(id: id, name: name, source: AppSource.other));
    return;
  }
  await runAction(context, () async {
    switch (s) {
      case AppShortcut():
        break;
      case KeyShortcut(:final keys):
        await session.sendKeys(keys);
      case ActionShortcut(:final action):
        switch (action) {
          case ShortcutAction.playPause:
            await session.mediaKey(MediaKey.playPause);
          case ShortcutAction.previous:
            await session.mediaKey(MediaKey.previous);
          case ShortcutAction.next:
            await session.mediaKey(MediaKey.next);
          case ShortcutAction.lock:
            await session.lock();
          case ShortcutAction.mute:
            await session.setMuted(!(await session.audio()).muted);
          case ShortcutAction.volumeDown || ShortcutAction.volumeUp:
            final step = action == ShortcutAction.volumeUp ? 5 : -5;
            final now = (await session.audio()).volume;
            await session.setVolume((now + step).clamp(0, 100));
        }
        if (context.mounted && s.cap == Cap.audioVolume) {
          ref.invalidate(audioProvider(deviceId));
        }
    }
  });
}

/// Kısayol düğmesi; kullanılamıyorsa nedeni ipucundadır.
class ShortcutButton extends ConsumerWidget {
  const ShortcutButton({
    super.key,
    required this.deviceId,
    required this.shortcut,
    required this.caps,
  });
  final String deviceId;
  final Shortcut shortcut;
  final Capabilities caps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final state = caps.of(shortcut.cap);
    final ok = state == CapabilityState.available;
    final c = RcColors.of(context);
    final hint = switch (shortcut) {
      _ when !ok => capabilityReason(l10n, state),
      KeyShortcut(:final keys, :final name) when name.isNotEmpty => comboLabel(
        l10n,
        keys,
      ),
      _ => '',
    };
    return Tooltip(
      message: hint,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: c.raised,
          foregroundColor: c.ink,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onPressed: ok
            ? () => runShortcut(context, ref, deviceId, shortcut)
            : null,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ShortcutIcon(deviceId: deviceId, shortcut: shortcut),
            const SizedBox(height: 8),
            Text(
              shortcutLabel(l10n, shortcut),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class ShortcutIcon extends StatelessWidget {
  const ShortcutIcon({
    super.key,
    required this.deviceId,
    required this.shortcut,
  });
  final String deviceId;
  final Shortcut shortcut;

  @override
  Widget build(BuildContext context) => switch (shortcut) {
    AppShortcut(:final id) => AppIcon(deviceId: deviceId, appId: id, size: 28),
    KeyShortcut(:final icon) => Icon(
      shortcutIcons[icon] ?? Icons.keyboard_outlined,
      size: 28,
    ),
    ActionShortcut(:final action) => Icon(switch (action) {
      ShortcutAction.playPause => Icons.play_arrow,
      ShortcutAction.previous => Icons.skip_previous,
      ShortcutAction.next => Icons.skip_next,
      ShortcutAction.mute => Icons.volume_off_outlined,
      ShortcutAction.volumeDown => Icons.volume_down_outlined,
      ShortcutAction.volumeUp => Icons.volume_up_outlined,
      ShortcutAction.lock => Icons.lock_outline,
    }, size: 28),
  };
}

/// Kısayollar bölümü: düğmeler; **Düzenle** ile ekleme, sıralama,
/// kaldırma ve sayfalar.
class ShortcutsPage extends ConsumerStatefulWidget {
  const ShortcutsPage({super.key, required this.deviceId, required this.caps});
  final String deviceId;
  final Capabilities caps;

  @override
  ConsumerState<ShortcutsPage> createState() => _ShortcutsPageState();
}

class _ShortcutsPageState extends ConsumerState<ShortcutsPage> {
  var _editing = false;

  var _page = 0;

  List<ShortcutPage> get _pages =>
      shortcutsOf(ref.read(appPrefsProvider), widget.deviceId);

  /// null: hazır düzene döner.
  Future<void> _save(List<ShortcutPage>? next) => savePref(context, ref, (p) {
    final all = {...p.shortcuts};
    if (next == null) {
      all.remove(widget.deviceId);
    } else {
      all[widget.deviceId] = next;
    }
    return p.copyWith(shortcuts: all);
  });

  Future<void> _saveItems(List<Shortcut> items) {
    final pages = [..._pages];
    final at = _page.clamp(0, pages.length);
    final name = at < pages.length ? pages[at].name : '';
    pages.replaceRange(at, at < pages.length ? at + 1 : at, [
      ShortcutPage(items, name: name),
    ]);
    return _save(pages);
  }

  Future<void> _add(List<Shortcut> now) async {
    final s = await showRcDialog<Shortcut>(
      context: context,
      builder: (_) => _AddDialog(deviceId: widget.deviceId, caps: widget.caps),
    );
    if (s == null || !mounted || now.contains(s)) return;
    await _saveItems([...now, s]);
  }

  /// [rename] değilse yeni sayfa ekler ve ona geçer.
  Future<void> _editPage({required bool rename}) async {
    final pages = _pages;
    final l10n = RcLocalizations.of(context);
    final name = await showRcDialog<String>(
      context: context,
      builder: (_) => _PageNameDialog(
        title: rename ? l10n.shortcutPageRename : l10n.shortcutPageAdd,
        initial: rename ? pages[_page].name : '',
      ),
    );
    if (name == null || !mounted) return;
    if (rename) {
      await _save([
        for (final (i, p) in pages.indexed)
          i == _page ? ShortcutPage(p.items, name: name) : p,
      ]);
    } else {
      await _save([...pages, ShortcutPage(const [], name: name)]);
      if (mounted) setState(() => _page = pages.length);
    }
  }

  Future<void> _removePage() async {
    final l10n = RcLocalizations.of(context);
    final pages = _pages;
    if (pages[_page].items.isNotEmpty &&
        !await confirmDialog(
          context,
          title: l10n.shortcutPageRemoveTitle(
            pageName(l10n, pages[_page], _page),
          ),
          confirmLabel: l10n.shortcutRemove,
        )) {
      return;
    }
    if (!mounted) return;
    await _save([...pages]..removeAt(_page));
    if (mounted) setState(() => _page = 0);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    final pages = shortcutsOf(ref.watch(appPrefsProvider), widget.deviceId);
    if (_page >= pages.length) _page = 0;
    final list = pages.isEmpty ? const <Shortcut>[] : pages[_page].items;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 3.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(p, 0, p, 10),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (pages.length > 1)
                for (final (i, page) in pages.indexed)
                  ChoiceChip(
                    label: Text(pageName(l10n, page, i)),
                    selected: i == _page,
                    onSelected: (_) => setState(() => _page = i),
                  ),
              if (_editing) ...[
                FilledButton.icon(
                  onPressed: list.length >= kMaxShortcuts
                      ? null
                      : () => _add(list),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.shortcutAdd),
                ),
                TextButton(
                  onPressed: () => _save(null),
                  child: Text(l10n.shortcutReset),
                ),
                if (pages.length < kMaxShortcutPages)
                  TextButton(
                    onPressed: () => _editPage(rename: false),
                    child: Text(l10n.shortcutPageAdd),
                  ),
                if (pages.isNotEmpty)
                  TextButton(
                    onPressed: () => _editPage(rename: true),
                    child: Text(l10n.shortcutPageRename),
                  ),
                if (pages.length > 1)
                  TextButton(
                    onPressed: _removePage,
                    child: Text(l10n.shortcutPageRemove),
                  ),
              ],
              OutlinedButton(
                onPressed: () => setState(() => _editing = !_editing),
                child: Text(_editing ? l10n.shortcutDone : l10n.shortcutEdit),
              ),
            ],
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? Center(child: Text(l10n.shortcutsEmpty))
              : _editing
              ? ReorderableListView.builder(
                  padding: EdgeInsets.fromLTRB(p, 0, p, 24),
                  itemCount: list.length,
                  buildDefaultDragHandles: false,
                  onReorderItem: (from, to) {
                    final next = [...list];
                    next.insert(to, next.removeAt(from));
                    _saveItems(next);
                  },
                  itemBuilder: (_, i) => ListTile(
                    key: ValueKey('${list[i].toJson()}'),
                    leading: ShortcutIcon(
                      deviceId: widget.deviceId,
                      shortcut: list[i],
                    ),
                    title: Text(shortcutLabel(l10n, list[i])),
                    subtitle: switch (list[i]) {
                      KeyShortcut(:final keys, :final name)
                          when name.isNotEmpty =>
                        Text(comboLabel(l10n, keys)),
                      _ => null,
                    },
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: l10n.shortcutRemove,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _saveItems([...list]..removeAt(i)),
                        ),
                        ReorderableDragStartListener(
                          index: i,
                          child: const SizedBox.square(
                            dimension: 48,
                            child: Icon(Icons.drag_handle),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : GridView(
                  padding: EdgeInsets.fromLTRB(p, 0, p, 24),
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 150 * scale,
                    // Simge ve iki satır yazı.
                    mainAxisExtent: 60 + 50 * scale,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                  ),
                  children: [
                    for (final s in list)
                      ShortcutButton(
                        deviceId: widget.deviceId,
                        shortcut: s,
                        caps: widget.caps,
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _PageNameDialog extends StatefulWidget {
  const _PageNameDialog({required this.title, required this.initial});
  final String title;
  final String initial;

  @override
  State<_PageNameDialog> createState() => _PageNameDialogState();
}

class _PageNameDialogState extends State<_PageNameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    void done() => Navigator.pop(context, _name.text.trim());
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _name,
        autofocus: true,
        maxLength: 24,
        decoration: InputDecoration(labelText: l10n.shortcutName),
        onSubmitted: (_) => done(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: done, child: Text(l10n.shortcutDone)),
      ],
    );
  }
}

enum _Kind { action, keys, app }

class _AddDialog extends ConsumerStatefulWidget {
  const _AddDialog({required this.deviceId, required this.caps});
  final String deviceId;
  final Capabilities caps;

  @override
  ConsumerState<_AddDialog> createState() => _AddDialogState();
}

class _AddDialogState extends ConsumerState<_AddDialog> {
  var _kind = _Kind.action;
  final _mods = <String>{'ControlLeft'};
  var _key = 'KeyC';
  String? _icon;
  final _name = TextEditingController();
  var _query = '';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    void done(Shortcut s) => Navigator.pop(context, s);
    final hasApps = widget.caps.of(Cap.appLaunch) == CapabilityState.available;
    final hasKeys = widget.caps.of(Cap.inputKeys) == CapabilityState.available;
    return AlertDialog(
      title: Text(l10n.shortcutAdd),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<_Kind>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: _Kind.action,
                  label: Text(l10n.shortcutKindAction),
                ),
                if (hasKeys)
                  ButtonSegment(
                    value: _Kind.keys,
                    label: Text(l10n.shortcutKindKeys),
                  ),
                if (hasApps)
                  ButtonSegment(
                    value: _Kind.app,
                    label: Text(l10n.shortcutKindApp),
                  ),
              ],
              selected: {_kind},
              onSelectionChanged: (s) => setState(() => _kind = s.first),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: switch (_kind) {
                _Kind.action => ListView(
                  children: [
                    for (final a in ShortcutAction.values)
                      if (ActionShortcut(a) case final s)
                        ListTile(
                          leading: ShortcutIcon(
                            deviceId: widget.deviceId,
                            shortcut: s,
                          ),
                          title: Text(shortcutLabel(l10n, s)),
                          onTap: () => done(s),
                        ),
                  ],
                ),
                _Kind.keys => _keys(l10n),
                _Kind.app => _apps(l10n, done),
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        if (_kind == _Kind.keys)
          FilledButton(
            // Üç değiştirici ve bir tuş: ajanın sınırı.
            onPressed: _mods.length >= kMaxShortcutKeys
                ? null
                : () => done(
                    KeyShortcut(
                      [
                        for (final m in comboModifiers.keys)
                          if (_mods.contains(m)) m,
                        _key,
                      ],
                      _name.text.trim(),
                      icon: _icon,
                    ),
                  ),
            child: Text(l10n.shortcutAdd),
          ),
      ],
    );
  }

  Widget _keys(RcLocalizations l10n) => ListView(
    children: [
      Wrap(
        spacing: 8,
        children: [
          for (final MapEntry(:key, :value) in comboModifiers.entries)
            FilterChip(
              label: Text(value),
              selected: _mods.contains(key),
              onSelected: (v) =>
                  setState(() => v ? _mods.add(key) : _mods.remove(key)),
            ),
        ],
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        initialValue: _key,
        isExpanded: true,
        decoration: InputDecoration(labelText: l10n.shortcutKey),
        items: [
          for (final k in comboKeys)
            DropdownMenuItem(value: k, child: Text(keyLabel(l10n, k))),
        ],
        onChanged: (v) => setState(() => _key = v!),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _name,
        maxLength: 40,
        decoration: InputDecoration(labelText: l10n.shortcutName),
      ),
      Wrap(
        children: [
          for (final MapEntry(:key, :value) in shortcutIcons.entries)
            IconButton(
              tooltip: l10n.shortcutIcon(
                shortcutIcons.keys.toList().indexOf(key) + 1,
              ),
              isSelected: (_icon ?? 'keyboard') == key,
              style: IconButton.styleFrom(
                backgroundColor: (_icon ?? 'keyboard') == key
                    ? RcColors.of(context).raised
                    : null,
              ),
              icon: Icon(value),
              onPressed: () =>
                  setState(() => _icon = key == 'keyboard' ? null : key),
            ),
        ],
      ),
      const SizedBox(height: 12),
      Text(l10n.shortcutKeysNote, style: Theme.of(context).textTheme.bodySmall),
    ],
  );

  Widget _apps(RcLocalizations l10n, void Function(Shortcut) done) {
    final apps = ref.watch(appsProvider(widget.deviceId));
    final list = apps.value?.apps;
    if (list == null) {
      return apps.hasError
          ? Center(child: Text(l10n.errTimeout))
          : const Center(child: CircularProgressIndicator());
    }
    final q = foldForSearch(_query.trim());
    final found = [
      for (final a in list)
        if (q.isEmpty || foldForSearch(a.name).contains(q)) a,
    ];
    return Column(
      children: [
        TextField(
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: l10n.searchApps,
            isDense: true,
          ),
          onChanged: (v) => setState(() => _query = v),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: found.length,
            itemBuilder: (_, i) => ListTile(
              leading: AppIcon(
                deviceId: widget.deviceId,
                appId: found[i].id,
                size: 28,
              ),
              title: Text(found[i].name),
              onTap: () => done(AppShortcut(found[i].id, found[i].name)),
            ),
          ),
        ),
      ],
    );
  }
}

/// PC'de Genel bakış kutusu: ilk kısayollar doğrudan çalışır.
class ShortcutsBox extends ConsumerWidget {
  const ShortcutsBox({super.key, required this.deviceId, required this.caps});
  final String deviceId;
  final Capabilities caps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final items = [
      for (final p in shortcutsOf(ref.watch(appPrefsProvider), deviceId))
        ...p.items,
    ];
    return RcBox(
      title: l10n.sectionShortcuts,
      trailing: TextButton(
        onPressed: () =>
            ref.read(navProvider.notifier).openSection(DeviceSection.shortcuts),
        child: Text(l10n.showAll),
      ),
      child: Wrap(
        children: [
          for (final s in items.take(8))
            IconButton(
              tooltip: shortcutLabel(l10n, s),
              icon: ShortcutIcon(deviceId: deviceId, shortcut: s),
              onPressed: caps.of(s.cap) == CapabilityState.available
                  ? () => runShortcut(context, ref, deviceId, s)
                  : null,
            ),
        ],
      ),
    );
  }
}
