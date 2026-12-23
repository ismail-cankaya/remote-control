import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../widgets/admin_mode.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/settings_group.dart';
import '../panel/panel_common.dart';
import '../this_device/admin_gateway.dart';
import 'controllers_settings.dart';

/// Kuralın koşulu, okunur cümle olarak.
String automationTriggerText(
  RcLocalizations l10n,
  AutomationRule r,
  String device,
) => switch (r.trigger) {
  AutomationTrigger.left => l10n.automationLeft(device, r.minutes),
  AutomationTrigger.arrived => l10n.automationArrived(device),
  AutomationTrigger.time => l10n.automationTime(
    automationDays(l10n, r.days),
    r.time,
  ),
  AutomationTrigger.battery => l10n.automationBattery(r.percent),
};

/// Tetik bir cihaza mı bağlı.
bool automationNeedsDevice(AutomationTrigger t) =>
    t == AutomationTrigger.left || t == AutomationTrigger.arrived;

/// "Her gün", "Hafta içi" ya da "Pzt, Çar".
String automationDays(RcLocalizations l10n, List<int> days) {
  if (days.length == 7) return l10n.automationEveryDay;
  if (days.length == 5 && days.every((d) => d <= 5)) {
    return l10n.automationWeekdays;
  }
  return [for (final d in days) _day(d)].join(', ');
}

/// 5 Ocak 2026 pazartesidir.
String _day(int d) => DateFormat.E('tr').format(DateTime(2026, 1, 4 + d));

String automationActionText(RcLocalizations l10n, AutomationAction a) =>
    switch (a) {
      AutomationAction.lock => l10n.automationLock,
      AutomationAction.sleep => l10n.automationSleep,
      AutomationAction.shutdown => l10n.automationShutdown,
      AutomationAction.mute => l10n.automationMute,
      AutomationAction.unmute => l10n.automationUnmute,
    };

/// Tetik başına seçilebilen eylemler (serviste de denetlenir).
const automationActions = {
  AutomationTrigger.left: [
    AutomationAction.lock,
    AutomationAction.sleep,
    AutomationAction.mute,
  ],
  AutomationTrigger.arrived: [AutomationAction.unmute, AutomationAction.mute],
  AutomationTrigger.time: [
    AutomationAction.shutdown,
    AutomationAction.sleep,
    AutomationAction.lock,
    AutomationAction.mute,
    AutomationAction.unmute,
  ],
  AutomationTrigger.battery: [
    AutomationAction.sleep,
    AutomationAction.shutdown,
  ],
};

/// Ayarlar → Bu PC'ye erişim → **Otomasyonlar** (ADR-0055). Servis desteklemiyorsa boş.
class AutomationSettings extends ConsumerWidget {
  const AutomationSettings({super.key, this.deviceId});

  /// null: bu bilgisayar.
  final String? deviceId;

  Future<void> _change(
    BuildContext context,
    Future<void> Function(AutomationsNotifier n) change,
  ) {
    final n = ProviderScope.containerOf(context)
        .read(automationsProvider(deviceId).notifier);
    return saveSetting(
      context,
      () => withAdminMode(context, deviceId, () => change(n)),
    );
  }

  Future<void> _remove(BuildContext context, AutomationRule r) async {
    final l10n = RcLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      title: l10n.automationRemoveConfirm,
      confirmLabel: l10n.automationRemove,
      cancelLabel: l10n.back,
    );
    if (ok && context.mounted) await _change(context, (n) => n.remove(r.id));
  }

  Future<void> _add(
    BuildContext context,
    List<PairedClient> clients,
    bool battery,
  ) async {
    final rule = await showDialog<AutomationRule>(
      context: context,
      builder: (_) => _RuleDialog(clients: clients, battery: battery),
    );
    if (rule != null && context.mounted) {
      await _change(context, (n) => n.save(rule));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Dinlenmezse ekrandan çıkılana dek kaydeden bildirici düşebilir.
    final all = ref.watch(automationsProvider(deviceId)).value;
    if (all == null) return const SizedBox.shrink();
    final l10n = RcLocalizations.of(context);
    final clients = ref.watch(pairedClientsOf(deviceId)).value ?? const [];
    String? name(String id) =>
        clients.where((c) => c.clientId == id).firstOrNull?.name;
    return SettingsGroup(
      title: l10n.automations,
      children: [
        if (all.shutdownAt case final at? when at.isAfter(DateTime.now()))
          ActionRow(
            title: l10n.pendingShutdown(
              DateFormat('HH:mm').format(at.toLocal()),
            ),
            label: l10n.cancelShutdown,
            onPressed: () => _change(context, (n) => n.cancelShutdown()),
          ),
        for (final r in all.rules)
          Builder(
            builder: (context) {
              final device = name(r.clientId);
              final title = automationTriggerText(
                l10n,
                r,
                device ?? l10n.automationNoDevice,
              );
              final waiting =
                  automationNeedsDevice(r.trigger) &&
                  device != null &&
                  r.enabled &&
                  (all.presence[r.clientId] ?? DevicePresence.unknown) ==
                      DevicePresence.unknown;
              return SettingRow(
                title: title,
                subtitle: [
                  automationActionText(l10n, r.action),
                  if (waiting) l10n.automationNotSeen,
                ].join('\n'),
                end: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: l10n.automationRemove,
                      onPressed: () => _remove(context, r),
                    ),
                    Semantics(
                      label: title,
                      child: Switch(
                        value: r.enabled,
                        onChanged: (v) => _change(
                          context,
                          (n) => n.save(r.copyWith(enabled: v)),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ActionRow(
          title: l10n.automationNew,
          subtitle: l10n.automationHint,
          label: l10n.automationAdd,
          onPressed: () => _add(context, clients, all.battery),
        ),
        NavRow(
          title: l10n.automationHistory,
          subtitle: l10n.automationHistoryHint,
          onTap: () => showDialog<void>(
            context: context,
            builder: (_) => _HistoryDialog(deviceId, clients: clients),
          ),
        ),
      ],
    );
  }
}

class _RuleDialog extends StatefulWidget {
  const _RuleDialog({required this.clients, required this.battery});
  final List<PairedClient> clients;
  final bool battery;

  @override
  State<_RuleDialog> createState() => _RuleDialogState();
}

class _RuleDialogState extends State<_RuleDialog> {
  /// Eşleşmiş cihaz yokken yalnız saat ve pil kuralı seçilir.
  late var _trigger = widget.clients.isEmpty
      ? AutomationTrigger.time
      : AutomationTrigger.left;
  late var _client =
      (widget.clients.where((c) => c.platform == 'android').firstOrNull ??
              widget.clients.firstOrNull)
          ?.clientId ??
      '';
  late var _action = automationActions[_trigger]!.first;
  var _minutes = 5;
  var _percent = 20;
  var _time = const TimeOfDay(hour: 23, minute: 30);
  final _days = {1, 2, 3, 4, 5, 6, 7};

  String get _clock =>
      '${_time.hour.toString().padLeft(2, '0')}:'
      '${_time.minute.toString().padLeft(2, '0')}';

  AutomationRule get _rule {
    final time = _trigger == AutomationTrigger.time;
    return AutomationRule(
      trigger: _trigger,
      action: _action,
      clientId: automationNeedsDevice(_trigger) ? _client : '',
      minutes: _trigger == AutomationTrigger.left ? _minutes : 0,
      time: time ? _clock : '',
      days: time ? (_days.toList()..sort()) : const [],
      percent: _trigger == AutomationTrigger.battery ? _percent : 0,
    );
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: _time,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (t != null && mounted) setState(() => _time = t);
  }

  Widget _pick<T>(
    String label,
    T value,
    Map<T, String> options,
    ValueChanged<T> onChanged,
  ) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: DropdownButtonFormField<T>(
      // Seçenekler değişince eski değer ekranda kalmasın.
      key: ValueKey((label, options.length, _trigger)),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final e in options.entries)
          DropdownMenuItem(
            value: e.key,
            child: Text(e.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) {
        if (v is T) setState(() => onChanged(v));
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.automationNew),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _pick(
              l10n.automationWhen,
              _trigger,
              {
                if (widget.clients.isNotEmpty) ...{
                  AutomationTrigger.left: l10n.automationWhenLeft,
                  AutomationTrigger.arrived: l10n.automationWhenArrived,
                },
                AutomationTrigger.time: l10n.automationWhenTime,
                if (widget.battery)
                  AutomationTrigger.battery: l10n.automationWhenBattery,
              },
              (v) {
                _trigger = v;
                _action = automationActions[v]!.first;
              },
            ),
            if (automationNeedsDevice(_trigger))
              _pick(l10n.automationDevice, _client, {
                for (final c in widget.clients) c.clientId: c.name,
              }, (v) => _client = v),
            if (_trigger == AutomationTrigger.left)
              _pick(l10n.automationWait, _minutes, {
                for (final m in const [2, 5, 10, 15, 30])
                  m: l10n.automationMinutes(m),
              }, (v) => _minutes = v),
            if (_trigger == AutomationTrigger.battery)
              _pick(l10n.automationLevel, _percent, {
                for (final p in const [10, 15, 20, 30, 50])
                  p: l10n.percentValue(p),
              }, (v) => _percent = v),
            if (_trigger == AutomationTrigger.time) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickTime,
                icon: const Icon(Icons.schedule),
                label: Text(l10n.automationClock(_clock)),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var d = 1; d <= 7; d++)
                    FilterChip(
                      label: Text(_day(d)),
                      selected: _days.contains(d),
                      onSelected: (on) =>
                          setState(() => on ? _days.add(d) : _days.remove(d)),
                    ),
                ],
              ),
            ],
            _pick(l10n.automationDo, _action, {
              for (final a in automationActions[_trigger]!)
                a: automationActionText(l10n, a),
            }, (v) => _action = v),
            const SizedBox(height: 12),
            Text(
              automationNeedsDevice(_trigger)
                  ? l10n.automationNetworkNote
                  : _trigger == AutomationTrigger.time
                  ? l10n.automationTimeNote
                  : l10n.automationBatteryNote,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: RcColors.of(context).muted),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.back),
        ),
        FilledButton(
          onPressed: _trigger == AutomationTrigger.time && _days.isEmpty
              ? null
              : () => Navigator.of(context).pop(_rule),
          child: Text(l10n.automationAdd),
        ),
      ],
    );
  }
}

class _HistoryDialog extends ConsumerWidget {
  const _HistoryDialog(this.deviceId, {required this.clients});
  final String? deviceId;
  final List<PairedClient> clients;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final history = ref.watch(automationHistoryProvider(deviceId));
    final time = DateFormat('d MMM HH:mm', 'tr');
    return AlertDialog(
      title: Text(l10n.automationHistory),
      contentPadding: const EdgeInsets.symmetric(vertical: 16),
      content: SizedBox(
        width: 460,
        child: switch (history) {
          AsyncData(:final value) when value.isNotEmpty => ListView(
            shrinkWrap: true,
            children: [
              for (final x in value)
                SettingRow(
                  title: automationActionText(l10n, x.rule.action),
                  subtitle: [
                    time.format(x.at.toLocal()),
                    automationTriggerText(
                      l10n,
                      x.rule,
                      clients
                              .where((c) => c.clientId == x.rule.clientId)
                              .firstOrNull
                              ?.name ??
                          l10n.automationNoDevice,
                    ),
                    if (x.error case final e?)
                      e == 'no_session'
                          ? l10n.automationNoSession
                          : l10n.automationFailed,
                  ].join('\n'),
                ),
            ],
          ),
          AsyncLoading() => const LinearProgressIndicator(),
          _ => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              history.hasError
                  ? l10n.automationHistoryError
                  : l10n.automationHistoryEmpty,
            ),
          ),
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.filesOk),
        ),
      ],
    );
  }
}
