import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/app_prefs.dart';
import '../../state/apps_providers.dart';
import '../../theme.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/page_frame.dart';
import '../error_text.dart';
import '../panel/processes_tab.dart' show foldForSearch;
import 'app_actions.dart';

/// Uygulamalar: üstte açık pencereler (dokununca geçiş), altta yüklü uygulama ve oyunlar
/// (dokununca açma), arama, sabitleme ve kapatma. [dense]: PC'de sık satırlar. Canlı ekranın
/// yanındaki panel de bunu kullanır.
class AppsPage extends ConsumerStatefulWidget {
  const AppsPage({
    super.key,
    required this.deviceId,
    required this.caps,
    required this.dense,
    this.padding,
    this.offerScreen = true,
    this.onOpened,
  });
  final String deviceId;
  final Capabilities caps;
  final bool dense;

  /// Yan boşluk; null: sayfa boşluğu.
  final double? padding;

  /// Bildirimde "Ekranı aç" düğmesi (telefonda).
  final bool offerScreen;

  /// Uygulama açıldı ya da pencere öne geldi.
  final VoidCallback? onOpened;

  @override
  ConsumerState<AppsPage> createState() => _AppsPageState();
}

class _AppsPageState extends ConsumerState<AppsPage> {
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final id = widget.deviceId;
    final p = widget.padding ?? pagePadding(context);
    bool can(String cap) => widget.caps.of(cap) == CapabilityState.available;
    final windows = can(Cap.windowControl)
        ? ref.watch(windowsProvider(id))
        : null;
    final apps = can(Cap.appLaunch) ? ref.watch(appsProvider(id)) : null;
    final prefs = ref.watch(appPrefsProvider);
    final act = AppActions(
      context,
      ref,
      id,
      offerScreen: widget.offerScreen && !widget.dense,
    );
    Future<void> opened(Future<bool> ok) async {
      if (await ok) widget.onOpened?.call();
    }

    final q = foldForSearch(_query.trim());
    bool match(String s) => q.isEmpty || foldForSearch(s).contains(q);
    final openList = [
      for (final w in windows?.value ?? const <WindowInfo>[])
        if (match('${w.title} ${w.app}')) w,
    ];
    final all = apps?.value?.apps ?? const <AppInfo>[];
    final found = [
      for (final a in all)
        if (match(a.name)) a,
    ];
    final pinned = q.isEmpty ? pinnedOf(prefs, id, all) : const <AppInfo>[];
    final pinnedIds = {...?prefs.pinnedApps[id]};
    final failed = apps != null && apps.hasError && all.isEmpty;
    final scanning = apps?.value?.ready == false && !failed;
    final settled =
        (windows == null || windows.hasValue) &&
        (apps == null || apps.value?.ready == true);

    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 3.0);
    final grid = SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 380 * scale,
      mainAxisExtent: (widget.dense ? 44 : 60) * scale,
      crossAxisSpacing: 8,
      mainAxisSpacing: widget.dense ? 0 : 4,
    );
    Widget section(int count, Widget Function(int) item) => SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: p),
      sliver: SliverGrid.builder(
        gridDelegate: grid,
        itemCount: count,
        itemBuilder: (_, i) => item(i),
      ),
    );
    Widget header(String text) => SliverPadding(
      padding: EdgeInsets.fromLTRB(p, 16, p, 6),
      sliver: SliverToBoxAdapter(
        child: Semantics(
          header: true,
          child: Text(text, style: Theme.of(context).textTheme.titleMedium),
        ),
      ),
    );
    Widget note(Widget child) => SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: p, vertical: 8),
      sliver: SliverToBoxAdapter(child: child),
    );
    Widget appRow(AppInfo a) => _AppRow(
      key: ValueKey(a.id),
      deviceId: id,
      app: a,
      pinned: pinnedIds.contains(a.id),
      dense: widget.dense,
      onOpen: () => opened(act.launch(a)),
      onPin: () => act.togglePin(a),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(p, 0, p, 4),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: widget.dense ? 360 : double.infinity,
                    ),
                    child: TextField(
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: l10n.searchApps,
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SquareButton(
                icon: Icons.refresh,
                tooltip: l10n.refresh,
                onPressed: scanning
                    ? null
                    : () {
                        ref.invalidate(windowsProvider(id));
                        ref.read(appIconsProvider(id).notifier).retry();
                        if (apps != null) {
                          ref.read(appsProvider(id).notifier).refresh();
                        }
                      },
              ),
            ],
          ),
        ),
        Expanded(
          child: CustomScrollView(
            slivers: [
              if (q.isNotEmpty && settled && openList.isEmpty && found.isEmpty)
                note(Text(l10n.noMatchingApp)),
              if (windows != null && (q.isEmpty || openList.isNotEmpty)) ...[
                header(l10n.openWindowsHeader),
                if (windows.hasError && !windows.hasValue)
                  note(Text(describeError(l10n, windows.error!)))
                else if (!windows.hasValue)
                  note(const LinearProgressIndicator())
                else if (openList.isEmpty)
                  note(Text(l10n.noOpenWindows))
                else
                  section(openList.length, (i) {
                    final w = openList[i];
                    return _WindowRow(
                      key: ValueKey(w.id),
                      deviceId: id,
                      window: w,
                      dense: widget.dense,
                      onOpen: () => opened(act.activate(w)),
                      onClose: () => act.close(w),
                    );
                  }),
              ],
              if (pinned.isNotEmpty) ...[
                header(l10n.pinnedAppsHeader),
                section(pinned.length, (i) => appRow(pinned[i])),
              ],
              if (apps != null) ...[
                if (q.isEmpty || found.isNotEmpty) header(l10n.allAppsHeader),
                if (scanning)
                  note(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(l10n.appsScanning),
                        const SizedBox(height: 8),
                        const LinearProgressIndicator(),
                      ],
                    ),
                  ),
                if (failed)
                  note(Text(describeError(l10n, apps.error!)))
                else if (!apps.hasValue)
                  note(const LinearProgressIndicator())
                else if (all.isEmpty && !scanning)
                  note(Text(l10n.noApps)),
                section(found.length, (i) => appRow(found[i])),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        ),
      ],
    );
  }
}

class _AppRow extends StatelessWidget {
  const _AppRow({
    super.key,
    required this.deviceId,
    required this.app,
    required this.pinned,
    required this.dense,
    required this.onOpen,
    required this.onPin,
  });
  final String deviceId;
  final AppInfo app;
  final bool pinned;
  final bool dense;
  final VoidCallback onOpen;
  final VoidCallback onPin;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return _Row(
      deviceId: deviceId,
      appId: app.id,
      title: app.name,
      detail: switch (app.source) {
        AppSource.steam => 'Steam',
        AppSource.epic => 'Epic Games',
        AppSource.start || AppSource.other => null,
      },
      tooltip: l10n.launchApp(app.name),
      onTap: onOpen,
      dense: dense,
      trailing: _RowButton(
        icon: pinned ? Icons.star : Icons.star_border,
        tooltip: pinned ? l10n.unpinApp(app.name) : l10n.pinApp(app.name),
        onPressed: onPin,
        dense: dense,
        highlighted: pinned,
      ),
    );
  }
}

class _WindowRow extends StatefulWidget {
  const _WindowRow({
    super.key,
    required this.deviceId,
    required this.window,
    required this.dense,
    required this.onOpen,
    required this.onClose,
  });
  final String deviceId;
  final WindowInfo window;
  final bool dense;
  final VoidCallback onOpen;
  final Future<void> Function() onClose;

  @override
  State<_WindowRow> createState() => _WindowRowState();
}

class _WindowRowState extends State<_WindowRow> {
  /// Kapatma istendi, sonuç bekleniyor.
  var _closing = false;

  Future<void> _close() async {
    setState(() => _closing = true);
    await widget.onClose();
    if (mounted) setState(() => _closing = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final w = widget.window;
    final detail = [
      if (w.app.isNotEmpty && w.app != w.title) w.app,
      if (w.active) l10n.windowActive,
      if (w.minimized) l10n.windowMinimized,
    ].join(' · ');
    return _Row(
      deviceId: widget.deviceId,
      appId: w.appId,
      title: w.title,
      detail: detail.isEmpty ? null : detail,
      tooltip: l10n.switchToWindow(w.title),
      onTap: widget.onOpen,
      dense: widget.dense,
      trailing: _RowButton(
        icon: Icons.close,
        tooltip: l10n.closeWindow(w.title),
        onPressed: _closing ? null : _close,
        dense: widget.dense,
      ),
    );
  }
}

/// Simge, ad, ayrıntı ve sağda düğme. Sık kipte ayrıntı adın yanındadır.
class _Row extends StatelessWidget {
  const _Row({
    required this.deviceId,
    required this.appId,
    required this.title,
    required this.detail,
    required this.tooltip,
    required this.onTap,
    required this.dense,
    required this.trailing,
  });
  final String deviceId;
  final String? appId;
  final String title;
  final String? detail;
  final String tooltip;
  final VoidCallback onTap;
  final bool dense;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final text = Theme.of(context).textTheme;
    final name = Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: text.bodyMedium?.copyWith(color: c.ink),
    );
    final sub = detail == null
        ? null
        : Text(
            detail!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.bodySmall?.copyWith(color: c.muted),
          );
    return Row(
      children: [
        Expanded(
          child: Semantics(
            button: true,
            hint: tooltip,
            child: InkWell(
              borderRadius: BorderRadius.circular(kButtonRadius),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    AppIcon(
                      deviceId: deviceId,
                      appId: appId,
                      size: dense ? 24 : 36,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [name, ?sub],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        trailing,
      ],
    );
  }
}

class _RowButton extends StatelessWidget {
  const _RowButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    required this.dense,
    this.highlighted = false,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool dense;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final size = Size.square(dense ? kDenseRow : kTouchTarget);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: dense ? 18 : 22),
      style: IconButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: size,
        fixedSize: size,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: highlighted ? c.onSelected : c.muted,
      ),
    );
  }
}

/// Genel bakış kutusundaki tek satır (32 px).
class CompactAppRow extends StatelessWidget {
  const CompactAppRow({
    super.key,
    required this.deviceId,
    required this.appId,
    required this.label,
    required this.tooltip,
    required this.onTap,
  });
  final String deviceId;
  final String? appId;
  final String label;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    hint: tooltip,
    child: InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kDenseRow),
        child: Row(
          children: [
            AppIcon(deviceId: deviceId, appId: appId, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Uygulama simgesi; ekrana gelince istenir, gelene kadar ya da yoksa genel simge.
class AppIcon extends ConsumerStatefulWidget {
  const AppIcon({
    super.key,
    required this.deviceId,
    required this.appId,
    required this.size,
  });
  final String deviceId;
  final String? appId;
  final double size;

  @override
  ConsumerState<AppIcon> createState() => _AppIconState();
}

class _AppIconState extends ConsumerState<AppIcon> {
  late final AppIconsNotifier _icons;

  @override
  void initState() {
    super.initState();
    _icons = ref.read(appIconsProvider(widget.deviceId).notifier);
    if (widget.appId case final id?) _icons.request(id);
  }

  @override
  void didUpdateWidget(AppIcon old) {
    super.didUpdateWidget(old);
    if (old.appId == widget.appId) return;
    if (old.appId case final id?) _icons.cancel(id);
    if (widget.appId case final id?) _icons.request(id);
  }

  @override
  void dispose() {
    if (widget.appId case final id?) _icons.cancel(id);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.appId;
    final png = ref.watch(
      appIconsProvider(widget.deviceId)
          .select((m) => id == null ? null : m[id]),
    );
    final fallback = Icon(
      Icons.web_asset,
      size: widget.size * 0.75,
      color: RcColors.of(context).muted,
    );
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: widget.size,
        child: png == null
            ? fallback
            : Image.memory(
                png,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}
