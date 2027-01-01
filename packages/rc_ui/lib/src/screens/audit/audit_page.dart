import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../help/help_here.dart';
import '../../state/app_prefs.dart';
import '../../state/panel_providers.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/admin_mode.dart';
import '../../widgets/page_frame.dart';
import '../../widgets/rc_box.dart';
import '../../widgets/settings_group.dart';
import '../error_text.dart';
import '../this_device/admin_gateway.dart';
import 'audit_text.dart';

/// Denetim günlüğünü açar; [deviceId] null: bu bilgisayar.
Future<void> openAuditPage(BuildContext context, String? deviceId) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => AuditLogPage(deviceId: deviceId)),
    );

/// Denetim günlüğü: açılınca doğrulanır, en yeniden eskiye sayfa sayfa okunur.
class AuditLogPage extends ConsumerStatefulWidget {
  const AuditLogPage({super.key, required this.deviceId});
  final String? deviceId;

  @override
  ConsumerState<AuditLogPage> createState() => _AuditLogPageState();
}

class _AuditLogPageState extends ConsumerState<AuditLogPage> {
  AuditFilter _filter = const AuditFilter();
  Map<String, String> _clients = const {};
  final _entries = <AuditEntry>[];
  bool _more = false;
  bool _busy = false;
  String? _error;
  AuditReport? _report;
  int _run = 0; // süzgeç değişince önceki yanıt yok sayılır

  String get _markKey => widget.deviceId ?? 'local';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(verify: true));
  }

  Future<(AuditApi, ElevationApi)> _apis() async {
    if (widget.deviceId case final id?) {
      final s = await ref.read(agentSessionProvider(id).future);
      return (s.audit, s.elevation);
    }
    final gw = await ref.read(adminGatewayProvider.future) as ElevationGateway;
    return (gw.audit, gw.elevation);
  }

  Future<void> _load({bool verify = false, bool next = false}) async {
    final run = next ? _run : ++_run;
    final l10n = RcLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
      if (!next) _entries.clear();
      if (verify) _report = null;
    });
    AuditReport? report;
    AuditPage? page;
    String? error;
    try {
      final (audit, elevation) = await _apis();
      if (!mounted) return;
      if (verify) {
        report = await withElevation(
          context,
          () => elevation,
          () => audit.verify(
            known: ref.read(appPrefsProvider).auditMarks[_markKey],
          ),
          deviceId: widget.deviceId,
        );
        if (report!.ok) await _keep(report.last);
        if (!mounted) return;
      }
      page = await withElevation(
        context,
        () => elevation,
        () => audit.list(_filter, before: next ? _entries.last.id : null),
        deviceId: widget.deviceId,
      );
    } catch (e) {
      error = describeActionError(l10n, e);
    }
    if (!mounted || run != _run) return;
    setState(() {
      _busy = false;
      _error = error;
      if (report != null) _report = report;
      if (page != null) {
        _entries.addAll(page.entries);
        _more = page.more;
        if (!next) _clients = page.clients;
      }
    });
  }

  /// Son özet yalnız günlük sağlamken yenilenir; yoksa uyarı bir sonraki açılışta kaybolurdu.
  Future<void> _keep(AuditMark? mark) async {
    if (mark == null || !mounted) return;
    try {
      await ref
          .read(appPrefsProvider.notifier)
          .change(
            (p) => p.copyWith(auditMarks: {...p.auditMarks, _markKey: mark}),
          );
    } catch (_) {} // tercih yazılamadı: sonraki açılışta yeniden denenir
  }

  void _setFilter(AuditFilter f) {
    _filter = f;
    _load();
  }

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final from = _filter.from;
    final to = _filter.to;
    final r = await showDateRangePicker(
      context: context,
      firstDate: now.subtract(const Duration(days: 181)),
      lastDate: now,
      initialDateRange: from == null || to == null
          ? null
          : DateTimeRange(
              start: from,
              end: DateTime(to.year, to.month, to.day - 1),
            ),
    );
    if (r == null || !mounted) return;
    _setFilter(
      AuditFilter(
        from: r.start,
        to: DateTime(r.end.year, r.end.month, r.end.day + 1),
        clientId: _filter.clientId,
        result: _filter.result,
      ),
    );
  }

  Future<void> _accept() async {
    await _keep(_report?.last);
    if (mounted) await _load(verify: true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    final muted = TextStyle(color: RcColors.of(context).muted);
    return Scaffold(
      appBar: AppBar(
        title: HelpTitle(l10n.auditTitle, topic: 'audit-log'),
        actions: [
          IconButton(
            tooltip: l10n.auditRefresh,
            icon: const Icon(Icons.refresh),
            onPressed: _busy ? null : () => _load(verify: true),
          ),
        ],
      ),
      body: AdminModeActivity(
        deviceId: widget.deviceId,
        child: SafeArea(
          child: ListView.builder(
            padding: EdgeInsets.fromLTRB(p, 8, p, 24),
            itemCount: _entries.length + 2,
            itemBuilder: (_, i) {
              if (i == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_report case final r?)
                      _ReportBox(report: r, onAccept: _busy ? null : _accept),
                    const SizedBox(height: 12),
                    _filters(l10n),
                    const SizedBox(height: 8),
                  ],
                );
              }
              if (i <= _entries.length) return _EntryRow(_entries[i - 1]);
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: _busy
                      ? const CircularProgressIndicator()
                      : _error != null
                      ? Column(
                          children: [
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: () => _load(
                                verify: _report == null,
                                next: _entries.isNotEmpty,
                              ),
                              child: Text(l10n.retry),
                            ),
                          ],
                        )
                      : _more
                      ? OutlinedButton(
                          onPressed: () => _load(next: true),
                          child: Text(l10n.auditOlder),
                        )
                      : Text(
                          _entries.isEmpty ? l10n.auditEmpty : l10n.auditEnd,
                          style: muted,
                        ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _filters(RcLocalizations l10n) {
    final day = DateFormat('dd.MM.yyyy');
    final f = _filter;
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _Pick<String?>(
          label: l10n.auditDevice,
          value: f.clientId,
          options: {null: l10n.auditAllDevices, ..._clients},
          onChanged: (v) => _setFilter(
            AuditFilter(from: f.from, to: f.to, clientId: v, result: f.result),
          ),
        ),
        _Pick<AuditResult?>(
          label: l10n.auditResult,
          value: f.result,
          options: {
            null: l10n.auditAllResults,
            for (final r in AuditResult.values) r: auditResultText(l10n, r),
          },
          onChanged: (v) => _setFilter(
            AuditFilter(
              from: f.from,
              to: f.to,
              clientId: f.clientId,
              result: v,
            ),
          ),
        ),
        OutlinedButton.icon(
          icon: const Icon(Icons.date_range),
          label: Text(switch ((f.from, f.to)) {
            (final a?, final b?) =>
              '${day.format(a)} – ${day.format(DateTime(b.year, b.month, b.day - 1))}',
            _ => l10n.auditAllDates,
          }),
          onPressed: _pickDates,
        ),
        if (f.from != null)
          IconButton(
            tooltip: l10n.auditClearDates,
            icon: const Icon(Icons.close),
            onPressed: () =>
                _setFilter(AuditFilter(clientId: f.clientId, result: f.result)),
          ),
      ],
    );
  }
}

class _Pick<T> extends StatelessWidget {
  const _Pick({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });
  final String label;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 220,
    child: DropdownButtonFormField<T>(
      key: ValueKey((label, options.length, value)),
      initialValue: options.containsKey(value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final e in options.entries)
          DropdownMenuItem(
            value: e.key,
            child: Text(e.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => onChanged(v as T),
    ),
  );
}

/// Doğrulamanın sonucu.
class _ReportBox extends StatelessWidget {
  const _ReportBox({required this.report, required this.onAccept});
  final AuditReport report;
  final VoidCallback? onAccept;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    if (report.ok) {
      return RcBox(
        icon: Icons.verified_user_outlined,
        title: l10n.auditIntact,
        subtitle: l10n.auditIntactHint(report.checked),
      );
    }
    // Günlük bilerek sıfırlandıysa uyarı kabul edilebilir; bozuk satırlar kabul edilemez.
    final onlyRewritten = report.problems.every(
      (p) => p.kind == AuditProblemKind.rewritten,
    );
    return RcBox(
      icon: Icons.gpp_maybe_outlined,
      title: l10n.auditTampered,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          for (final p in report.problems)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(auditProblemText(l10n, p)),
            ),
          if (onlyRewritten && report.last != null) ...[
            const SizedBox(height: 8),
            OutlinedButton(onPressed: onAccept, child: Text(l10n.auditAccept)),
          ],
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow(this.e);
  final AuditEntry e;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final detail = auditDetailText(l10n, e);
    return SettingRow(
      leading: Icon(
        switch (e.result) {
          AuditResult.allowed => Icons.check_circle_outline,
          AuditResult.denied => Icons.block,
          AuditResult.failed => Icons.error_outline,
          null => Icons.help_outline,
        },
        semanticLabel: e.result == null
            ? null
            : auditResultText(l10n, e.result!),
        color: e.result == AuditResult.allowed
            ? RcColors.of(context).muted
            : RcColors.of(context).danger,
      ),
      title: auditActionText(l10n, e.action),
      subtitle: [
        e.clientName,
        DateFormat('dd.MM.yyyy HH:mm:ss').format(e.at.toLocal()),
        ?detail,
      ].join(' · '),
    );
  }
}
