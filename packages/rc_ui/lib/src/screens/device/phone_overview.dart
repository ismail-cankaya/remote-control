import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../nav/device_sections.dart';
import '../../nav/nav_state.dart';
import '../../state/app_prefs.dart';
import '../../state/apps_providers.dart';
import '../../state/last_value.dart';
import '../../state/panel_providers.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/page_frame.dart';
import '../../widgets/rc_box.dart';
import '../../widgets/settings_group.dart';
import '../panel/format.dart';
import '../panel/now_playing_card.dart';
import '../panel/power_section.dart';
import '../panel/system_cards.dart';
import 'clipboard_box.dart';
import 'device_info_card.dart';
import 'find_phone_box.dart';
import 'pc_audio_box.dart';
import 'quick_keys_page.dart';
import 'screen_hero.dart';

/// Telefonda Genel bakış: büyük Ekran kutusu, iki ölçer, hızlı tuşlar ve menüye giden satır.
class PhoneOverview extends ConsumerWidget {
  const PhoneOverview({super.key, required this.deviceId, required this.caps});
  final String deviceId;
  final Capabilities? caps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final info = ref.watch(agentSessionProvider(deviceId)).value?.info;
    final android = info?.platform == 'android';
    final p = pagePadding(context);
    final sections = visibleSections(caps, info?.platform, pc: false);
    final screen = sections
        .where((s) => s.def.id == DeviceSection.screen)
        .firstOrNull;
    final keys = ref.watch(appPrefsProvider.select((p) => p.quickKeys));
    final boxes = [
      for (final id in keys.order)
        for (final s in sections)
          if (s.def.id == id) s,
    ].take(keys.count).toList();
    final audioPage = sections.any(
      (s) => s.def.id == DeviceSection.audio && s.enabled,
    );
    final audio = caps?.of(Cap.audioVolume) == CapabilityState.available
        ? watchLast(ref, audioProvider(deviceId))
        : null;

    final playing = watchNowPlaying(ref, deviceId, caps);
    final windows = caps?.of(Cap.windowControl) == CapabilityState.available
        ? watchLast(ref, windowsProvider(deviceId))
        : null;

    String hint(DeviceSection s) => switch (s) {
      DeviceSection.apps when windows != null => l10n.overviewWindows(
        windows.length,
      ),
      DeviceSection.audio when audio != null =>
        audio.muted ? l10n.ringerSilent : l10n.percentValue(audio.volume),
      _ => quickKeyHint(l10n, s),
    };

    return ListView(
      padding: EdgeInsets.fromLTRB(p, 0, p, 24),
      children: [
        if (!android) PendingPowerBanner(deviceId: deviceId),
        if (screen != null) ...[
          ScreenHero(deviceId: deviceId, state: screen.state, android: android),
          const SizedBox(height: 16),
        ],
        OverviewMeters(deviceId: deviceId, android: android),
        if (boxes.isNotEmpty)
          Row(
            children: [
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  l10n.quickKeys,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TextButton.icon(
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text(l10n.quickKeysEdit),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const QuickKeysPage(),
                  ),
                ),
              ),
            ],
          ),
        LayoutBuilder(
          builder: (context, box) {
            final scale = MediaQuery.textScalerOf(context).scale(1);
            final n = scale >= 1.6
                ? 1
                : (box.maxWidth / 280).ceil().clamp(2, 4);
            return _Grid(
              columns: n,
              children: [
                for (final s in boxes)
                  RcBox(
                    icon: s.def.icon,
                    title: s.def.label(l10n),
                    subtitle: hint(s.def.id),
                    disabledReason: s.enabled
                        ? null
                        : capabilityReason(l10n, s.state),
                    onTap: () =>
                        ref.read(navProvider.notifier).openSection(s.def.id),
                  ),
              ],
            );
          },
        ),
        SettingsGroup(
          children: [
            NavRow(
              icon: Icons.menu,
              title: l10n.overviewAll,
              onTap: () => ref.read(navProvider.notifier).setMenu(true),
            ),
          ],
        ),
        if (playing != null) ...[
          RcBox(
            padding: EdgeInsets.zero,
            child: NowPlayingCard(deviceId: deviceId, media: playing),
          ),
          const SizedBox(height: 12),
        ],
        // Ses ve medya sayfasında da vardır.
        if (!audioPage && hasPcAudio(ref, caps)) ...[
          PcAudioBox(deviceId: deviceId, caps: caps!),
          const SizedBox(height: 12),
        ],
        if (hasFindPhone(caps)) ...[
          FindPhoneBox(deviceId: deviceId, caps: caps!),
          const SizedBox(height: 12),
        ],
        if (hasClipboard(caps)) ClipboardBox(deviceId: deviceId, caps: caps!),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            leading: const Icon(Icons.info_outline),
            title: Text(l10n.overviewDetails),
            shape: const Border(),
            childrenPadding: const EdgeInsets.all(12),
            children: [
              SystemCards(deviceId: deviceId),
              DeviceInfoCard(deviceId: deviceId),
            ],
          ),
        ),
      ],
    );
  }
}

/// Satırdaki kutular aynı yükseklikte.
class _Grid extends StatelessWidget {
  const _Grid({required this.columns, required this.children});
  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < children.length; i += columns)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var k = i; k < i + columns; k++) ...[
                  if (k > i) const SizedBox(width: 12),
                  Expanded(
                    child: k < children.length
                        ? children[k]
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        ),
    ],
  );
}

/// İki küçük ölçer: PC'de işlemci ve bellek, telefonda pil ve bellek. Bilgi beklenirken – yazar, bilinmeyen çizilmez.
class OverviewMeters extends ConsumerWidget {
  const OverviewMeters({
    super.key,
    required this.deviceId,
    required this.android,
  });
  final String deviceId;
  final bool android;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    if (ref.watch(systemInfoProvider(deviceId)).hasError) {
      return const SizedBox.shrink();
    }
    final s = watchLast(ref, systemInfoProvider(deviceId));
    // Bilgi gelmeden de yeri ayrılır: altındaki kutular kaymaz.
    final meters = s == null
        ? [
            (android ? l10n.batteryLabel : l10n.cpuLabel, null),
            (l10n.memoryLabel, null),
          ]
        : [
            if (android)
              if (s.battery case final b?) (l10n.batteryLabel, b.percent),
            if (!android)
              if (s.cpu.percent case final v?) (l10n.cpuLabel, v.round()),
            if (s.memory.totalBytes > 0)
              (
                l10n.memoryLabel,
                (s.memory.usedBytes * 100 / s.memory.totalBytes).round(),
              ),
          ];
    if (meters.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
      child: Row(
        children: [
          for (final (i, (label, value)) in meters.indexed) ...[
            if (i > 0) const SizedBox(width: 24),
            Expanded(
              child: MeterBar(
                label: label,
                value: value == null ? '–' : l10n.percentValue(value),
                fraction: (value ?? 0) / 100,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Etiket, değer ve ince çubuk.
class MeterBar extends StatelessWidget {
  const MeterBar({
    super.key,
    required this.label,
    required this.value,
    required this.fraction,
  });
  final String label;
  final String value;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Sığmazsa değer alt satıra iner.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                label,
                style: text.bodySmall?.copyWith(
                  color: RcColors.of(context).muted,
                ),
              ),
              Text(value, style: text.labelLarge),
            ],
          ),
          const SizedBox(height: 6),
          ExcludeSemantics(
            child: LinearProgressIndicator(
              value: fraction.clamp(0, 1).toDouble(),
              minHeight: 5,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ],
      ),
    );
  }
}
