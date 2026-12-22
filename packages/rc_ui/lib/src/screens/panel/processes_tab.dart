import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/panel_providers.dart';
import '../error_text.dart';
import 'format.dart';
import 'panel_common.dart';

enum ProcessSort { cpu, memory, name }

/// Sonlandırılınca masaüstü/görev çubuğu kapanan Windows kabuk süreçleri.
const _shellProcesses = {'explorer.exe', 'dwm.exe'};

bool isShellProcess(String name) =>
    _shellProcesses.contains(name.toLowerCase());

/// Arama için katlama: büyük/küçük harf ve Türkçe `İ/I/ı/i` duyarsız.
String foldForSearch(String s) => s
    .replaceAll('İ', 'i')
    .replaceAll('I', 'i')
    .toLowerCase()
    .replaceAll('ı', 'i');

/// [all] içinden [query] ile eşleşenler; işlemci ve bellek azalan, ad A'dan Z'ye.
List<ProcessInfo> filterProcesses(
  List<ProcessInfo> all,
  String query,
  ProcessSort sort,
) {
  final q = foldForSearch(query.trim());
  final out = [
    for (final p in all)
      if (q.isEmpty || foldForSearch(p.name).contains(q)) p,
  ];
  out.sort(
    (a, b) => switch (sort) {
      ProcessSort.cpu => b.cpuPercent.compareTo(a.cpuPercent),
      ProcessSort.memory => b.memoryBytes.compareTo(a.memoryBytes),
      ProcessSort.name => foldForSearch(
        a.name,
      ).compareTo(foldForSearch(b.name)),
    },
  );
  return out;
}

/// `12,3`
String cpuText(double percent) =>
    percent.toStringAsFixed(1).replaceAll('.', ',');

/// Onay ister, sonlandırır ve listeyi yeniler.
Future<void> killProcessWithConfirm(
  BuildContext context,
  WidgetRef ref,
  String deviceId,
  ProcessInfo p,
) async {
  final l10n = RcLocalizations.of(context);
  final ok = await confirmDialog(
    context,
    title: l10n.confirmKillTitle(p.name),
    body: isShellProcess(p.name)
        ? l10n.confirmKillShellBody
        : l10n.confirmKillBody,
    confirmLabel: l10n.killProcess,
  );
  if (!ok || !context.mounted) return;
  final session = ref.read(agentSessionProvider(deviceId)).requireValue;
  await runAction(
    context,
    () => session.killProcess(p.pid, name: p.name),
    success: l10n.processKilled,
  );
  if (context.mounted) ref.invalidate(processesProvider(deviceId));
}

/// İşlemler sekmesi: sıralama, arama, onaylı sonlandırma.
class ProcessesTab extends ConsumerStatefulWidget {
  const ProcessesTab({super.key, required this.deviceId, required this.caps});
  final String deviceId;
  final Capabilities? caps;

  @override
  ConsumerState<ProcessesTab> createState() => _ProcessesTabState();
}

class _ProcessesTabState extends ConsumerState<ProcessesTab> {
  var _sort = ProcessSort.cpu;
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final async = ref.watch(processesProvider(widget.deviceId));
    final canKill =
        widget.caps?.of(Cap.processKill) == CapabilityState.available;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: l10n.searchProcesses,
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              IconButton(
                tooltip: l10n.refresh,
                icon: const Icon(Icons.refresh),
                onPressed: () =>
                    ref.invalidate(processesProvider(widget.deviceId)),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SegmentedButton<ProcessSort>(
            segments: [
              ButtonSegment(
                value: ProcessSort.cpu,
                label: Text(l10n.sortByCpu),
              ),
              ButtonSegment(
                value: ProcessSort.memory,
                label: Text(l10n.sortByMemory),
              ),
            ],
            selected: {_sort},
            onSelectionChanged: (s) => setState(() => _sort = s.first),
          ),
        ),
        Expanded(
          child: switch (async) {
            AsyncValue(:final value?) => _list(l10n, value, canKill),
            AsyncError(:final error) => Center(
              child: Text(describeError(l10n, error)),
            ),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      ],
    );
  }

  Widget _list(RcLocalizations l10n, List<ProcessInfo> all, bool canKill) {
    final items = filterProcesses(all, _query, _sort);
    if (items.isEmpty) return Center(child: Text(l10n.noMatchingProcess));
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (_, i) {
        final p = items[i];
        final cpu = cpuText(p.cpuPercent);
        return ListTile(
          dense: true,
          title: Text(p.name),
          subtitle: Text(
            l10n.processDetail(p.pid, cpu, formatBytes(p.memoryBytes)),
          ),
          trailing: canKill
              ? IconButton(
                  tooltip: l10n.killProcess,
                  icon: const Icon(Icons.close),
                  onPressed: () =>
                      killProcessWithConfirm(context, ref, widget.deviceId, p),
                )
              : null,
        );
      },
    );
  }
}
