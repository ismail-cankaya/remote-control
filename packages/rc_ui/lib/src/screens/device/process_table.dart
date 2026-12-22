import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/panel_providers.dart';
import '../../theme.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/page_frame.dart';
import '../error_text.dart';
import '../panel/format.dart';
import '../panel/processes_tab.dart';

/// PC'de İşlemler: sütun başlığına tıklayınca sıralanan sık tablo; arama ve onaylı sonlandırma
/// telefondaki listeyle aynıdır.
class ProcessTable extends ConsumerStatefulWidget {
  const ProcessTable({super.key, required this.deviceId, required this.caps});
  final String deviceId;
  final Capabilities caps;

  @override
  ConsumerState<ProcessTable> createState() => _ProcessTableState();
}

class _ProcessTableState extends ConsumerState<ProcessTable> {
  var _sort = ProcessSort.cpu;
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    final async = ref.watch(processesProvider(widget.deviceId));
    return Padding(
      padding: EdgeInsets.fromLTRB(p, 0, p, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: TextField(
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: l10n.searchProcesses,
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
                onPressed: () =>
                    ref.invalidate(processesProvider(widget.deviceId)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Card(
              margin: EdgeInsets.zero,
              child: switch (async) {
                AsyncValue(:final value?) => _table(l10n, value),
                AsyncError(:final error) => Center(
                  child: Text(describeError(l10n, error)),
                ),
                _ => const Center(child: CircularProgressIndicator()),
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _table(RcLocalizations l10n, List<ProcessInfo> all) {
    final items = filterProcesses(all, _query, _sort);
    final canKill =
        widget.caps.of(Cap.processKill) == CapabilityState.available;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 3.0);
    final row = kDenseRow * scale;
    return LayoutBuilder(
      builder: (context, box) {
        final showPid = box.maxWidth >= 560 * scale;
        Widget cells(List<Widget> c) => Padding(
          padding: const EdgeInsets.only(left: 16, right: 4),
          child: Row(
            children: [
              Expanded(child: c[0]),
              if (showPid) SizedBox(width: 90 * scale, child: c[1]),
              SizedBox(width: 92 * scale, child: c[2]),
              SizedBox(width: 100 * scale, child: c[3]),
              SizedBox(width: 40, child: c[4]),
            ],
          ),
        );
        return Column(
          children: [
            SizedBox(
              height: kTouchTarget * scale,
              child: cells([
                _header(l10n, l10n.columnName, ProcessSort.name),
                Text(
                  l10n.columnPid,
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: RcColors.of(context).muted),
                ),
                _header(l10n, l10n.sortByCpu, ProcessSort.cpu),
                _header(l10n, l10n.sortByMemory, ProcessSort.memory),
                const SizedBox.shrink(),
              ]),
            ),
            const Divider(),
            Expanded(
              child: items.isEmpty
                  ? Center(child: Text(l10n.noMatchingProcess))
                  : ListView.builder(
                      itemCount: items.length,
                      itemExtent: row,
                      itemBuilder: (_, i) {
                        final x = items[i];
                        final muted = TextStyle(
                          color: RcColors.of(context).muted,
                        );
                        return _HoverRow(
                          key: ValueKey(x.pid),
                          child: cells([
                            Text(
                              x.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text('${x.pid}', style: muted),
                            Text('%${cpuText(x.cpuPercent)}'),
                            Text(formatBytes(x.memoryBytes)),
                            if (canKill)
                              KillButton(
                                name: x.name,
                                onPressed: () => killProcessWithConfirm(
                                  context,
                                  ref,
                                  widget.deviceId,
                                  x,
                                ),
                              )
                            else
                              const SizedBox.shrink(),
                          ]),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _header(RcLocalizations l10n, String label, ProcessSort sort) {
    final on = _sort == sort;
    final c = RcColors.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Semantics(
        button: true,
        selected: on,
        child: Tooltip(
          message: l10n.sortBy(label),
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => setState(() => _sort = sort),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(color: on ? c.onSelected : c.muted),
                    ),
                  ),
                  if (on)
                    Icon(
                      sort == ProcessSort.name
                          ? Icons.arrow_upward
                          : Icons.arrow_downward,
                      size: 14,
                      color: c.onSelected,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Üzerine gelinen satır belirginleşir.
class _HoverRow extends StatefulWidget {
  const _HoverRow({super.key, required this.child});
  final Widget child;

  @override
  State<_HoverRow> createState() => _HoverRowState();
}

class _HoverRowState extends State<_HoverRow> {
  var _over = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _over = true),
    onExit: (_) => setState(() => _over = false),
    child: ColoredBox(
      color: RcColors.of(context).selected.withValues(alpha: _over ? 1 : 0),
      child: widget.child,
    ),
  );
}

/// Sık listedeki "Sonlandır" düğmesi (32 px).
class KillButton extends StatelessWidget {
  const KillButton({super.key, required this.name, required this.onPressed});
  final String name;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: RcLocalizations.of(context).killNamed(name),
    onPressed: onPressed,
    icon: const Icon(Icons.close, size: 16),
    style: IconButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: const Size.square(kDenseRow),
      fixedSize: const Size.square(kDenseRow),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
  );
}
