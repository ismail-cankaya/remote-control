import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../nav/nav_state.dart';
import '../../widgets/page_frame.dart';
import '../panel/format.dart';
import '../panel/processes_tab.dart';
import 'apps_page.dart';

/// Uygulamalar bölümü: üstte Uygulamalar | İşlemler geçişi, altta seçilen görünüm.
/// Ajan yalnız birini destekliyorsa geçiş görünmez.
class AppsSection extends ConsumerWidget {
  const AppsSection({
    super.key,
    required this.deviceId,
    required this.caps,
    this.processes,
  });
  final String deviceId;
  final Capabilities caps;

  /// Verilirse İşlemler bunun çizdiğidir ve satırlar sıktır (PC'de tablo).
  final Widget Function(BuildContext, Capabilities)? processes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    final hasApps = supportsApps(caps);
    final hasProcesses =
        caps.of(Cap.processList) != CapabilityState.unsupported;
    final view = !hasProcesses
        ? AppsView.apps
        : !hasApps
        ? AppsView.processes
        : ref.watch(navProvider.select((n) => n.appsView));
    final state = switch (view) {
      AppsView.apps => appsState(caps),
      AppsView.processes => caps.of(Cap.processList),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasApps && hasProcesses)
          Padding(
            padding: EdgeInsets.fromLTRB(p, 0, p, 10),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: SegmentedButton<AppsView>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: AppsView.apps,
                    label: Text(l10n.sectionApps),
                  ),
                  ButtonSegment(
                    value: AppsView.processes,
                    label: Text(l10n.panelProcessesTab),
                  ),
                ],
                selected: {view},
                onSelectionChanged: (s) =>
                    ref.read(navProvider.notifier).setAppsView(s.first),
              ),
            ),
          ),
        Expanded(
          child: state != CapabilityState.available
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      capabilityReason(l10n, state),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : switch (view) {
                  AppsView.apps => AppsPage(
                    deviceId: deviceId,
                    caps: caps,
                    dense: processes != null,
                  ),
                  AppsView.processes =>
                    processes?.call(context, caps) ??
                        ProcessesTab(deviceId: deviceId, caps: caps),
                },
        ),
      ],
    );
  }
}

/// Uygulama açma ve pencere yönetiminin ortak durumu: biri kullanılabiliyorsa kullanılabilir.
CapabilityState appsState(Capabilities caps) {
  final all = [caps.of(Cap.appLaunch), caps.of(Cap.windowControl)];
  if (all.contains(CapabilityState.available)) return CapabilityState.available;
  return all.firstWhere(
    (s) => s != CapabilityState.unsupported,
    orElse: () => CapabilityState.unsupported,
  );
}

bool supportsApps(Capabilities caps) =>
    appsState(caps) != CapabilityState.unsupported;
