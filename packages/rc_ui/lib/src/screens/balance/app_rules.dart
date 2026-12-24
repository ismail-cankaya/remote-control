import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/balance.dart';
import '../../widgets/admin_mode.dart';
import '../../widgets/settings_group.dart';
import 'app_picker.dart';
import 'balance_text.dart';

/// Hesapta hangi uygulamaların açılabildiğinin tek satırlık özeti.
String balanceGateText(RcLocalizations l10n, BalanceGate g) => [
  if (g.allowOnly) l10n.gateOnlyAllowed(g.allowed.length),
  if (g.blocked.isNotEmpty) l10n.gateBlockedCount(g.blocked.length),
  if (g.mode == BalanceGateMode.approve) l10n.gateNewAsks,
  if (g.mode == BalanceGateMode.open && g.blocked.isEmpty) l10n.gateAllOpen,
].join(' · ');

/// İzinli ve engelli uygulamalar (5.6.8, ADR-0077).
class AppRulesPage extends ConsumerStatefulWidget {
  const AppRulesPage({super.key, required this.deviceId, required this.sid});
  final String? deviceId;
  final String sid;

  @override
  ConsumerState<AppRulesPage> createState() => _AppRulesPageState();
}

class _AppRulesPageState extends ConsumerState<AppRulesPage> {
  bool _busy = false;

  Future<void> _change(Future<BalanceList> Function(BalanceApi api) f) async {
    if (_busy) return;
    setState(() => _busy = true);
    final n = ref.read(balanceProvider(widget.deviceId).notifier);
    await saveSetting(
      context,
      () => withAdminMode(context, widget.deviceId, () => n.change(f)),
    );
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _set(BalanceApp app, BalanceAppRule? rule) =>
      _change((api) => api.gateApp(widget.sid, app.id, rule));

  Future<void> _add(BalanceAppRule rule) async {
    final app = await pickBalanceApp(context, ref, widget.deviceId);
    if (app != null && mounted) await _set(app, rule);
  }

  static BalanceGateMode? _suggested(String age) => switch (age) {
    '2-4' || '5-7' => BalanceGateMode.allow,
    '8-12' => BalanceGateMode.approve,
    '13-17' => BalanceGateMode.open,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final a = ref
        .watch(balanceProvider(widget.deviceId))
        .value
        ?.where((a) => a.sid == widget.sid)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.gateTitle)),
      body: switch (a?.gate) {
        final g? => AdminModeActivity(
          deviceId: widget.deviceId,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Align(
                alignment: AlignmentDirectional.topStart,
                child: SizedBox(width: 760, child: _body(l10n, a!, g)),
              ),
            ],
          ),
        ),
        null => const SizedBox.shrink(),
      },
    );
  }

  Widget _body(RcLocalizations l10n, BalanceAccount a, BalanceGate g) {
    VoidCallback? when(VoidCallback f) => _busy ? null : f;
    final listed = {for (final x in g.apps) x.app.id};
    final others = [
      for (final x in a.apps ?? const <BalanceApp>[])
        if (!listed.contains(x.id)) x,
    ];
    Widget group(BalanceAppRule rule, List<BalanceApp> apps) => SettingsGroup(
      title: rule == BalanceAppRule.allow ? l10n.gateAllowed : l10n.gateBlocked,
      children: [
        for (final x in apps)
          ActionRow(
            title: x.name,
            label: l10n.balanceRemove,
            onPressed: when(() => _set(x, null)),
          ),
        ActionRow(
          title: rule == BalanceAppRule.allow
              ? l10n.gateAddAllowed
              : l10n.gateAddBlocked,
          subtitle: rule == BalanceAppRule.allow
              ? l10n.gateAddAllowedHint
              : l10n.gateAddBlockedHint,
          label: l10n.balancePick,
          onPressed: when(() => _add(rule)),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text(l10n.gateHint(a.shortName)),
        ),
        SettingsGroup(
          children: [
            for (final (mode, title, hint) in [
              (BalanceGateMode.open, l10n.gateOpen, l10n.gateOpenHint),
              if (g.requests != null)
                (BalanceGateMode.approve, l10n.gateNew, l10n.gateNewHint),
              (
                BalanceGateMode.allow,
                l10n.gateAllowOnly,
                l10n.gateAllowOnlyHint,
              ),
            ])
              _GateMode(
                title: title,
                subtitle: [
                  hint,
                  if (mode == _suggested(a.age)) l10n.gateSuggested,
                ].join('\n'),
                selected: g.mode == mode,
                onTap: _busy || g.mode == mode
                    ? null
                    : () => _change((api) => api.gate(a.sid, mode)),
              ),
          ],
        ),
        if (g.allowOnly || g.allowed.isNotEmpty)
          group(BalanceAppRule.allow, g.allowed),
        group(BalanceAppRule.block, g.blocked),
        if (others.isNotEmpty)
          SettingsGroup(
            title: l10n.gateToday,
            children: [
              for (final x in others.take(10))
                ActionRow(
                  title: x.name,
                  subtitle: balanceTime(l10n, x.used),
                  label: g.allowOnly ? l10n.gateAllow : l10n.gateBlock,
                  onPressed: when(
                    () => _set(
                      x,
                      g.allowOnly ? BalanceAppRule.allow : BalanceAppRule.block,
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _GateMode extends StatelessWidget {
  const _GateMode({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });
  final String title, subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    checked: selected,
    inMutuallyExclusiveGroup: true,
    child: InkWell(
      onTap: onTap,
      child: SettingRow(
        leading: Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_off,
        ),
        title: title,
        subtitle: subtitle,
      ),
    ),
  );
}
