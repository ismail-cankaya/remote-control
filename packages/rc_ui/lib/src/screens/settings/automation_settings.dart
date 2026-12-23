import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/settings_group.dart';
import '../panel/panel_common.dart';
import '../this_device/admin_gateway.dart';

/// Kuralın koşulu, okunur cümle olarak.
String automationTriggerText(
  RcLocalizations l10n,
  AutomationRule r,
  String device,
) => switch (r.trigger) {
  AutomationTrigger.left => l10n.automationLeft(device, r.minutes),
  AutomationTrigger.arrived => l10n.automationArrived(device),
};

String automationActionText(RcLocalizations l10n, AutomationAction a) =>
    switch (a) {
      AutomationAction.lock => l10n.automationLock,
      AutomationAction.sleep => l10n.automationSleep,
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
};

/// Ayarlar → Bu PC'ye erişim → **Otomasyonlar** (ADR-0055). Servis desteklemiyorsa boş.
class AutomationSettings extends ConsumerWidget {
  const AutomationSettings({super.key});

  Future<void> _change(
    BuildContext context,
    Future<void> Function(AutomationsNotifier n) change,
  ) {
    final n = ProviderScope.containerOf(context)
        .read(automationsProvider.notifier);
    return saveSetting(context, () => change(n));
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

  Future<void> _add(BuildContext context, List<PairedClient> clients) async {
    final rule = await showDialog<AutomationRule>(
      context: context,
      builder: (_) => _RuleDialog(clients: clients),
    );
    if (rule != null && context.mounted) {
      await _change(context, (n) => n.save(rule));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Dinlenmezse ekrandan çıkılana dek kaydeden bildirici düşebilir.
    final all = ref.watch(automationsProvider).value;
    if (all == null) return const SizedBox.shrink();
    final l10n = RcLocalizations.of(context);
    final clients = ref.watch(pairedClientsProvider).value ?? const [];
    String? name(String id) =>
        clients.where((c) => c.clientId == id).firstOrNull?.name;
    return SettingsGroup(
      title: l10n.automations,
      children: [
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
          disabledReason: clients.isEmpty ? l10n.automationNeedsDevice : null,
          onPressed: () => _add(context, clients),
        ),
      ],
    );
  }
}

class _RuleDialog extends StatefulWidget {
  const _RuleDialog({required this.clients});
  final List<PairedClient> clients;

  @override
  State<_RuleDialog> createState() => _RuleDialogState();
}

class _RuleDialogState extends State<_RuleDialog> {
  var _trigger = AutomationTrigger.left;
  late var _client =
      (widget.clients.where((c) => c.platform == 'android').firstOrNull ??
              widget.clients.first)
          .clientId;
  var _minutes = 5;
  var _action = AutomationAction.lock;

  AutomationRule get _rule => AutomationRule(
    trigger: _trigger,
    action: _action,
    clientId: _client,
    minutes: _trigger == AutomationTrigger.left ? _minutes : 0,
  );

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
                AutomationTrigger.left: l10n.automationWhenLeft,
                AutomationTrigger.arrived: l10n.automationWhenArrived,
              },
              (v) {
                _trigger = v;
                _action = automationActions[v]!.first;
              },
            ),
            _pick(l10n.automationDevice, _client, {
              for (final c in widget.clients) c.clientId: c.name,
            }, (v) => _client = v),
            if (_trigger == AutomationTrigger.left)
              _pick(l10n.automationWait, _minutes, {
                for (final m in const [2, 5, 10, 15, 30])
                  m: l10n.automationMinutes(m),
              }, (v) => _minutes = v),
            _pick(l10n.automationDo, _action, {
              for (final a in automationActions[_trigger]!)
                a: automationActionText(l10n, a),
            }, (v) => _action = v),
            const SizedBox(height: 12),
            Text(
              l10n.automationNetworkNote,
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
          onPressed: () => Navigator.of(context).pop(_rule),
          child: Text(l10n.automationAdd),
        ),
      ],
    );
  }
}
