import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/panel_providers.dart';
import '../error_text.dart';
import 'format.dart';
import 'panel_common.dart';

/// İşlemci, bellek, diskler, ağ, açık kalma süresi, pil ve etkin pencere.
class SystemCards extends ConsumerWidget {
  const SystemCards({super.key, required this.deviceId});
  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final async = ref.watch(systemInfoProvider(deviceId));
    final s = async.value;
    if (s == null) {
      return PanelSection(
        title: l10n.systemSection,
        children: [
          if (async.hasError)
            ListTile(title: Text(describeError(l10n, async.error!)))
          else
            const Padding(
              padding: EdgeInsets.all(16),
              child: LinearProgressIndicator(),
            ),
        ],
      );
    }
    final mem = s.memory;
    return PanelSection(
      title: l10n.systemSection,
      children: [
        ListTile(
          leading: const Icon(Icons.memory),
          title: Text(l10n.cpuLabel),
          // Android'de kullanım yüzdesi yok (null): "—", çubuk gösterilmez; model boş olabilir.
          subtitle: Text(
            [
              if (s.cpu.percent case final p?) '%${p.round()}' else '—',
              if (s.cpu.model.isNotEmpty) s.cpu.model,
              l10n.cpuCores(s.cpu.cores),
            ].join(' · '),
          ),
        ),
        if (s.cpu.percent case final p?)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LinearProgressIndicator(value: p / 100),
          ),
        ListTile(
          leading: const Icon(Icons.storage),
          title: Text(l10n.memoryLabel),
          subtitle: Text(
            l10n.usedOfTotal(
              formatBytes(mem.usedBytes),
              formatBytes(mem.totalBytes),
            ),
          ),
        ),
        for (final d in s.disks)
          ListTile(
            leading: const Icon(Icons.save_outlined),
            title: Text('${d.mount} ${d.label}'.trim()),
            subtitle: Text(
              l10n.freeOfTotal(
                formatBytes(d.freeBytes),
                formatBytes(d.totalBytes),
              ),
            ),
          ),
        for (final n in s.network)
          ListTile(
            leading: const Icon(Icons.lan_outlined),
            title: Text(n.name),
            subtitle: Text(
              l10n.networkRates(
                formatBytes(n.rxBytesPerSec),
                formatBytes(n.txBytesPerSec),
              ),
            ),
            trailing: Text(n.ipv4.join(', ')),
          ),
        ListTile(
          leading: const Icon(Icons.timer_outlined),
          title: Text(l10n.uptimeLabel),
          subtitle: Text(formatUptime(l10n, s.uptime)),
        ),
        if (s.battery case final b?)
          ListTile(
            leading: Icon(
              b.charging ? Icons.battery_charging_full : Icons.battery_std,
            ),
            title: Text(l10n.batteryLabel),
            subtitle: Text(
              [
                if (b.charging)
                  l10n.batteryCharging(b.percent)
                else
                  l10n.batteryLevel(b.percent),
                // Yalnız Android: sıcaklık ve sağlık.
                if (b.temperatureC case final c?)
                  '${NumberFormat('0.0', l10n.localeName).format(c)} °C',
                if (b.health case final h?) batteryHealthLabel(l10n, h),
              ].join(' · '),
            ),
          ),
        if (s.model case final m?)
          ListTile(
            leading: const Icon(Icons.smartphone),
            title: Text(l10n.modelLabel),
            subtitle: Text(m),
          ),
        if (s.activeWindow case final w?)
          ListTile(
            leading: const Icon(Icons.web_asset),
            title: Text(l10n.activeWindowLabel),
            subtitle: Text(w),
          ),
      ],
    );
  }
}
