import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../nav/device_sections.dart';
import '../../nav/nav_state.dart';
import '../../state/app_prefs.dart';
import '../../state/apps_providers.dart';
import '../../state/chat.dart';
import '../../state/files_providers.dart';
import '../../state/panel_providers.dart';
import '../../theme.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/page_frame.dart';
import '../../widgets/rc_box.dart';
import '../../widgets/unread_badge.dart';
import '../error_text.dart';
import '../panel/android_controls_section.dart';
import '../panel/audio_section.dart';
import '../panel/format.dart';
import '../panel/power_section.dart';
import '../panel/processes_tab.dart';
import '../panel/root_label.dart';
import 'app_actions.dart';
import 'apps_page.dart';
import 'apps_section.dart';
import 'camera_page.dart';
import 'clipboard_box.dart';
import 'device_info_card.dart';
import 'find_phone_box.dart';
import 'phone_overview.dart' show MeterBar;
import 'process_table.dart' show KillButton;
import 'screen_hero.dart';
import 'shortcuts_page.dart';

/// PC'de Genel bakış: kutular canlıdır; ses, güç ve işlem sonlandırma doğrudan kutudan yapılır.
class PcOverview extends ConsumerWidget {
  const PcOverview({super.key, required this.deviceId, required this.caps});
  final String deviceId;
  final Capabilities? caps;

  /// Uygulamalar bölümünün iki görünümü burada ayrı kutudur; her birinin durumu kendisinindir.
  List<Widget> _appsBoxes(BuildContext context, Capabilities c) {
    final l10n = RcLocalizations.of(context);
    Widget? box(String title, CapabilityState s, Widget Function() enabled) =>
        switch (s) {
          CapabilityState.unsupported => null,
          CapabilityState.available => enabled(),
          _ => RcBox(title: title, disabledReason: capabilityReason(l10n, s)),
        };
    return [
      ?box(
        l10n.sectionApps,
        appsState(c),
        () => _AppsBox(deviceId: deviceId, caps: c),
      ),
      ?box(
        l10n.panelProcessesTab,
        c.of(Cap.processList),
        () => _ProcessesBox(deviceId: deviceId, caps: c),
      ),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(agentSessionProvider(deviceId)).value?.info;
    final android = info?.platform == 'android';
    final p = pagePadding(context);
    final sections = visibleSections(caps, info?.platform);
    final screen = sections
        .where((s) => s.def.id == DeviceSection.screen)
        .firstOrNull;
    final c = caps;
    final boxes = [
      if (c != null)
        for (final s in sections) ...[
          if (s.def.id == DeviceSection.apps) ..._appsBoxes(context, c),
          ?switch (s.def.id) {
            DeviceSection.overview ||
            DeviceSection.screen ||
            DeviceSection.input ||
            DeviceSection.gamepad ||
            DeviceSection.presentation ||
            DeviceSection.photoBackup ||
            DeviceSection.folderSync ||
            DeviceSection.apps => null,
            _ when s.locked => RcBox(
              icon: s.def.icon,
              title: s.def.label(RcLocalizations.of(context)),
              subtitle: RcLocalizations.of(context).capLocked,
              onTap: () => ref.read(navProvider.notifier).openSection(s.def.id),
            ),
            DeviceSection.camera => CameraBox(deviceId: deviceId, caps: c),
            _ when !s.enabled && s.def.id != DeviceSection.keys => RcBox(
              icon: s.def.icon,
              title: s.def.label(RcLocalizations.of(context)),
              disabledReason: capabilityReason(
                RcLocalizations.of(context),
                s.state,
              ),
            ),
            DeviceSection.shortcuts => ShortcutsBox(
              deviceId: deviceId,
              caps: c,
            ),
            DeviceSection.files => _FilesBox(deviceId: deviceId),
            DeviceSection.notifications ||
            DeviceSection.call ||
            DeviceSection.balance ||
            DeviceSection.networkGuard ||
            DeviceSection.messages => RcBox(
              icon: s.def.icon,
              title: s.def.label(RcLocalizations.of(context)),
              subtitle: switch (s.def.id) {
                DeviceSection.messages => RcLocalizations.of(
                  context,
                ).overviewMessages,
                DeviceSection.call => RcLocalizations.of(context).overviewCall,
                DeviceSection.balance => RcLocalizations.of(
                  context,
                ).overviewBalance,
                DeviceSection.networkGuard => RcLocalizations.of(
                  context,
                ).overviewNetworkGuard,
                _ => RcLocalizations.of(context).overviewNotifications,
              },
              trailing: s.def.id == DeviceSection.messages
                  ? UnreadBadge(ref.watch(unreadProvider(deviceId)))
                  : null,
              onTap: () => ref.read(navProvider.notifier).openSection(s.def.id),
            ),
            DeviceSection.audio => AudioSection(deviceId: deviceId, caps: c),
            DeviceSection.power => _PowerBox(deviceId: deviceId, caps: c),
            DeviceSection.keys => AndroidKeysSection(
              deviceId: deviceId,
              caps: c,
            ),
          },
        ],
      if (c != null && hasFindPhone(c))
        FindPhoneBox(deviceId: deviceId, caps: c, showIcon: false),
      if (c != null && hasClipboard(c))
        ClipboardBox(deviceId: deviceId, caps: c, showIcon: false),
      if (android && c?.of(Cap.audioStreams) != CapabilityState.locked)
        AndroidAudioSection(deviceId: deviceId, caps: caps),
      DeviceInfoCard(deviceId: deviceId),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 3.0);
        final w = (box.maxWidth - 2 * p) / scale;
        final hero = screen == null
            ? null
            : ScreenHero(
                deviceId: deviceId,
                state: screen.state,
                android: android,
                artHeight: w >= 760 ? 260 : 180,
              );
        final system = _SystemBox(deviceId: deviceId);
        final columns = w >= 1080
            ? 4
            : w >= 820
            ? 3
            : w >= 540
            ? 2
            : 1;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(p, 0, p, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!android) PendingPowerBanner(deviceId: deviceId),
              if (hero != null && w >= 760)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 2, child: hero),
                    const SizedBox(width: 16),
                    Expanded(child: system),
                  ],
                )
              else ...[
                if (hero != null) ...[hero, const SizedBox(height: 16)],
                system,
              ],
              const SizedBox(height: 16),
              _Columns(count: columns, children: boxes),
            ],
          ),
        );
      },
    );
  }
}

/// Kutuları sırayla sütunlara dağıtır; yükseklikleri farklı olabilir.
class _Columns extends StatelessWidget {
  const _Columns({required this.count, required this.children});
  final int count;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var k = 0; k < count; k++) ...[
        if (k > 0) const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = k; i < children.length; i += count)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: children[i],
                ),
            ],
          ),
        ),
      ],
    ],
  );
}

/// İşlemci, bellek ve diskler ölçerle; etkin pencere, ağ, pil ve açık kalma süresi yazıyla.
class _SystemBox extends ConsumerWidget {
  const _SystemBox({required this.deviceId});
  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final async = ref.watch(systemInfoProvider(deviceId));
    final s = async.value;
    final text = Theme.of(context).textTheme;
    Widget fact(String label, String value) => MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: text.bodySmall?.copyWith(color: RcColors.of(context).muted),
          ),
          Text(value, style: text.labelLarge),
        ],
      ),
    );
    return RcBox(
      title: l10n.systemSection,
      child: Padding(
        padding: const EdgeInsets.only(top: 14),
        child: s == null
            ? async.hasError
                  ? Text(describeError(l10n, async.error!))
                  : const LinearProgressIndicator()
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final w in [
                    if (s.cpu.percent case final v?)
                      MeterBar(
                        label: l10n.cpuLabel,
                        value: l10n.percentValue(v.round()),
                        fraction: v / 100,
                      ),
                    if (s.memory.totalBytes > 0)
                      MeterBar(
                        label: l10n.memoryLabel,
                        value: l10n.usedOfTotal(
                          formatBytes(s.memory.usedBytes),
                          formatBytes(s.memory.totalBytes),
                        ),
                        fraction: s.memory.usedBytes / s.memory.totalBytes,
                      ),
                    for (final d in s.disks)
                      if (d.totalBytes > 0)
                        MeterBar(
                          label: '${d.mount} ${d.label}'.trim(),
                          value: l10n.diskFree(formatBytes(d.freeBytes)),
                          fraction: 1 - d.freeBytes / d.totalBytes,
                        ),
                    if (s.battery case final b?)
                      fact(
                        l10n.batteryLabel,
                        b.charging
                            ? l10n.batteryCharging(b.percent)
                            : l10n.batteryLevel(b.percent),
                      ),
                    if (s.activeWindow case final v?)
                      fact(l10n.activeWindowLabel, v),
                    for (final n in s.network)
                      fact(
                        n.name,
                        l10n.networkRates(
                          formatBytes(n.rxBytesPerSec),
                          formatBytes(n.txBytesPerSec),
                        ),
                      ),
                    fact(l10n.uptimeLabel, formatUptime(l10n, s.uptime)),
                  ]) ...[w, const SizedBox(height: 14)],
                ],
              ),
      ),
    );
  }
}

/// Sabitlenen uygulamalar ve açık pencereler; dokununca açar ya da geçer.
class _AppsBox extends ConsumerWidget {
  const _AppsBox({required this.deviceId, required this.caps});
  final String deviceId;
  final Capabilities caps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final act = AppActions(context, ref, deviceId, offerScreen: false);
    final windows = caps.of(Cap.windowControl) == CapabilityState.available
        ? ref.watch(windowsProvider(deviceId))
        : null;
    // Sabitlenen yoksa liste istenmez.
    final hasPins = ref.watch(
      appPrefsProvider.select(
        (p) => p.pinnedApps[deviceId]?.isNotEmpty == true,
      ),
    );
    final pinned =
        hasPins && caps.of(Cap.appLaunch) == CapabilityState.available
        ? pinnedOf(
            ref.watch(appPrefsProvider),
            deviceId,
            ref.watch(appsProvider(deviceId)).value?.apps ?? const [],
          )
        : const <AppInfo>[];
    return RcBox(
      title: l10n.sectionApps,
      trailing: TextButton(
        onPressed: () =>
            ref.read(navProvider.notifier).openSection(DeviceSection.apps),
        child: Text(l10n.showAll),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final a in pinned.take(6))
            CompactAppRow(
              key: ValueKey('app ${a.id}'),
              deviceId: deviceId,
              appId: a.id,
              label: a.name,
              tooltip: l10n.launchApp(a.name),
              onTap: () => act.launch(a),
            ),
          if (pinned.isNotEmpty) const Divider(),
          ...switch (windows) {
            null => const <Widget>[],
            AsyncValue(value: []) => [Text(l10n.noOpenWindows)],
            AsyncValue(:final value?) => [
              for (final w in value.take(4))
                CompactAppRow(
                  key: ValueKey('window ${w.id}'),
                  deviceId: deviceId,
                  appId: w.appId,
                  label: w.title,
                  tooltip: l10n.switchToWindow(w.title),
                  onTap: () => act.activate(w),
                ),
            ],
            AsyncError(:final error) => [Text(describeError(l10n, error))],
            _ => const [LinearProgressIndicator()],
          },
        ],
      ),
    );
  }
}

/// En çok işlemci kullanan birkaç işlem; "Tümü" tabloyu açar.
class _ProcessesBox extends ConsumerWidget {
  const _ProcessesBox({required this.deviceId, required this.caps});
  final String deviceId;
  final Capabilities caps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final async = ref.watch(processesProvider(deviceId));
    // Kutu canlıdır: sistem bilgisi her yenilendiğinde (yalnız sayfa görünürken) liste de yenilenir.
    ref.listen(systemInfoProvider(deviceId), (prev, next) {
      if (prev?.value != null && next is AsyncData && !async.isLoading) {
        ref.invalidate(processesProvider(deviceId));
      }
    });
    final canKill = caps.of(Cap.processKill) == CapabilityState.available;
    return RcBox(
      title: l10n.panelProcessesTab,
      trailing: TextButton(
        onPressed: () => ref
            .read(navProvider.notifier)
            .openSection(DeviceSection.apps, appsView: AppsView.processes),
        child: Text(l10n.showAll),
      ),
      child: switch (async) {
        AsyncValue(:final value?) => Column(
          children: [
            for (final x in filterProcesses(value, '', ProcessSort.cpu).take(4))
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: kDenseRow),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        x.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text('%${cpuText(x.cpuPercent)}'),
                    if (canKill)
                      KillButton(
                        name: x.name,
                        onPressed: () =>
                            killProcessWithConfirm(context, ref, deviceId, x),
                      ),
                  ],
                ),
              ),
          ],
        ),
        AsyncError(:final error) => Text(describeError(l10n, error)),
        _ => const LinearProgressIndicator(),
      },
    );
  }
}

/// Kök klasörler; dokununca Dosyalar o klasörden açılır.
class _FilesBox extends ConsumerWidget {
  const _FilesBox({required this.deviceId});
  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    void open([String? path]) {
      if (path != null) ref.read(filesOpenAtProvider).set(deviceId, path);
      ref.read(navProvider.notifier).openSection(DeviceSection.files);
    }

    return RcBox(
      title: l10n.panelFilesTab,
      trailing: TextButton(onPressed: open, child: Text(l10n.showAll)),
      child: switch (ref.watch(fsRootsProvider(deviceId))) {
        AsyncValue(:final value?) => Column(
          children: [
            for (final r in value.roots.take(5))
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => open(r.path),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: kDenseRow),
                  child: Row(
                    children: [
                      Icon(
                        Icons.folder_outlined,
                        size: 18,
                        color: RcColors.of(context).onSelected,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          rootLabel(l10n, r),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        AsyncError(:final error) => Text(describeError(l10n, error)),
        _ => const LinearProgressIndicator(),
      },
    );
  }
}

/// Güç düğmeleri; onaylar bölüm sayfasıyla aynıdır. Kullanılamayanın nedeni ipucundadır.
class _PowerBox extends ConsumerWidget {
  const _PowerBox({required this.deviceId, required this.caps});
  final String deviceId;
  final Capabilities caps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    return RcBox(
      title: l10n.powerSection,
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final i in powerItems(context, ref, deviceId))
              if (caps.of(i.cap) case final state)
                Tooltip(
                  message: state == CapabilityState.available
                      ? ''
                      : capabilityReason(l10n, state),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: i.cap == Cap.powerShutdown
                          ? c.dangerSurface
                          : c.raised,
                      foregroundColor: i.cap == Cap.powerShutdown
                          ? c.danger
                          : c.ink,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: state == CapabilityState.available
                        ? i.run
                        : null,
                    icon: Icon(i.icon, size: 18),
                    label: Text(i.label),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
