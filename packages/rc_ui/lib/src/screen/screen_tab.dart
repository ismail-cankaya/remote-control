import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../help/help_here.dart';
import '../l10n/rc_localizations.dart';
import '../nav/device_sections.dart';
import '../nav/nav_state.dart';
import '../state/app_prefs.dart';
import '../state/device_admin.dart';
import '../state/elevation.dart';
import '../state/panel_providers.dart';
import '../state/providers.dart';
import '../widgets/admin_mode.dart';
import 'screen_session.dart';
import 'screen_top_bar.dart';
import 'screen_view_screen.dart';

/// Panelin Ekran sekmesi: monitör ve kalite seçimi, yayını başlatma; yayın bitince nedeni.
class ScreenTab extends ConsumerStatefulWidget {
  const ScreenTab({super.key, required this.deviceId});
  final String deviceId;

  @override
  ConsumerState<ScreenTab> createState() => _ScreenTabState();
}

class _ScreenTabState extends ConsumerState<ScreenTab> {
  int _monitor = 0;

  /// Yalnız bu yayının kalitesi; seçilmediyse cihazın ya da genel varsayılan.
  ScreenQuality? _picked;
  ScreenQuality get _quality =>
      _picked ?? qualityFor(ref.read(appPrefsProvider), widget.deviceId);

  /// "Yönetici olarak bağlan" (ADR-0029); null: kullanıcı dokunmadı.
  bool? _adminPick;

  /// Bilgisayar göstergeyi gizlemeye izin veriyor mu; null: bilinmiyor (eski sürüm).
  bool? get _hideAllowed => _isAndroid
      ? null
      : ref
            .read(deviceSettingsProvider(widget.deviceId))
            .value
            ?.allowHiddenIndicator;

  /// İzin varken Yönetici Modu açıksa seçili gelir. İzin yoksa seçilemez: bilgisayar yayını
  /// baştan reddeder.
  bool get _admin => switch (_hideAllowed) {
    false => false,
    final allowed =>
      _adminPick ??
          (allowed == true &&
              ref.read(elevationProvider(widget.deviceId))?.active == true),
  };
  String? _lastStop;

  bool get _isAndroid =>
      ref.read(agentSessionProvider(widget.deviceId)).value?.info.platform ==
      'android';

  /// "Yönetici olarak bağlan": parola yayından önce sorulur. Eski sürüm yayında sorar.
  Future<bool> _elevate() async {
    if (!_admin || _isAndroid) return true;
    final caps = ref.read(capabilitiesProvider(widget.deviceId)).value;
    if (caps?.of(Cap.adminElevation) != CapabilityState.available) return true;
    final s = ref.read(agentSessionProvider(widget.deviceId)).value;
    return s != null &&
        await openElevation(context, s.elevation, deviceId: widget.deviceId);
  }

  Future<void> _start(List<MonitorInfo> monitors) async {
    if (!await _elevate() || !mounted) return;
    final reason = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ScreenViewScreen(
          deviceId: widget.deviceId,
          monitor: _monitor,
          quality: _quality,
          monitors: monitors,
          hideIndicator: _admin && !_isAndroid,
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _lastStop = reason ?? 'client');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    ref.watch(appPrefsProvider); // varsayılan kalite değişince
    final mons = ref.watch(screenMonitorsProvider(widget.deviceId));
    final monitors = mons.value ?? const <MonitorInfo>[];
    if (!_isAndroid) {
      ref.watch(deviceSettingsProvider(widget.deviceId));
      ref.watch(
        elevationProvider(widget.deviceId).select((s) => s?.active == true),
      );
    }
    // Android: tek ekran, gösterge gizlenemez (ADR-0030 §6).
    final android =
        ref.watch(agentSessionProvider(widget.deviceId)).value?.info.platform ==
        'android';
    // Kendi ekranını kontrol sonsuz ayna ve klavye döngüsü olur (ADR-0035).
    // Misafir göstergeyi gizleyemez (ADR-0097).
    final guest =
        ref.watch(capabilitiesProvider(widget.deviceId)).value?.guest == true;
    final self = ref.watch(localDeviceIdProvider).value == widget.deviceId;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!guest) ...[Text(l10n.screenTabHint), const SizedBox(height: 16)],
        if (!android && monitors.length > 1) ...[
          Text(
            l10n.screenMonitor,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          RadioGroup<int>(
            groupValue: _monitor,
            onChanged: (v) => setState(() => _monitor = v ?? 0),
            child: Column(
              children: [
                for (final m in monitors)
                  RadioListTile<int>(
                    value: m.index,
                    title: Text(
                      l10n.screenMonitorLabel(m.index + 1, m.width, m.height),
                    ),
                    subtitle: m.primary ? Text(l10n.screenPrimary) : null,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        Text(l10n.screenQuality, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        SegmentedButton<ScreenQuality>(
          segments: [
            for (final q in ScreenQuality.values)
              ButtonSegment(value: q, label: Text(qualityLabel(l10n, q))),
          ],
          selected: {_quality},
          onSelectionChanged: (s) => setState(() => _picked = s.first),
        ),
        const SizedBox(height: 8),
        if (!android && !guest)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _admin,
            onChanged: _hideAllowed == false
                ? null
                : (v) => setState(() => _adminPick = v),
            title: Text(l10n.screenAdminConnect),
            subtitle: Text(
              _hideAllowed == false
                  ? l10n.screenAdminConnectOff
                  : l10n.screenAdminConnectHint,
            ),
          ),
        const SizedBox(height: 16),
        FilledButton.icon(
          icon: const Icon(Icons.cast),
          label: Text(l10n.screenStart),
          onPressed: self ? null : () => _start(monitors),
        ),
        if (ref
                .watch(capabilitiesProvider(widget.deviceId))
                .value
                ?.of(Cap.messageChat) ==
            CapabilityState.available) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.chat_outlined),
            label: Text(l10n.messagesFirst),
            onPressed: () => ref
                .read(navProvider.notifier)
                .openSection(DeviceSection.messages),
          ),
        ],
        if (self) ...[
          const SizedBox(height: 8),
          Text(l10n.screenSelf, textAlign: TextAlign.center),
        ],
        if (_lastStop != null) ...[
          const SizedBox(height: 16),
          Text(
            describeStopReason(l10n, _lastStop),
            key: const Key('screenStopReason'),
            textAlign: TextAlign.center,
          ),
          HelpLinkButton(helpForStop(_lastStop, android: android)),
        ],
      ],
    );
  }
}
