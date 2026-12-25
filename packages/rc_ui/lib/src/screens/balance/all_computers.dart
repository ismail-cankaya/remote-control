import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../nav/device_sections.dart';
import '../../nav/nav_state.dart';
import '../../state/balance.dart';
import '../../state/panel_providers.dart';
import '../../state/providers.dart';
import '../../widgets/settings_group.dart';
import '../error_text.dart';
import 'balance_text.dart';

/// Eşleşmiş bilgisayarlar; türü bilinmeyen eski kayıt da bilgisayar olabilir.
List<PairedAgent> balanceComputers(List<PairedAgent> agents) => [
  for (final a in agents)
    if (a.platform != 'android') a,
];

/// Özette görünen hesaplar: çocuklar ve sınırı olanlar. Çocuk profilinin Windows hesabı
/// ayrıca yazılmaz, süre çocuğundur.
List<BalanceAccount> balanceSummaryAccounts(BalanceList list) => [
  for (final a in list)
    if (!a.private && !a.hasProfile && (a.kid || a.limited)) a,
];

/// Aynı adlı hesapların bugünkü toplamı; yalnız birden çok bilgisayarda görünenler.
Map<String, (Duration, int)> balanceTotals(Iterable<BalanceList> computers) {
  final names = <String, String>{};
  final out = <String, (Duration, int)>{};
  for (final list in computers) {
    final here = <String, Duration>{};
    for (final a in balanceSummaryAccounts(list)) {
      // Türkçe büyük/küçük I ayrımı yazım farkı sayılır.
      final key = a.shortName
          .trim()
          .replaceAll(RegExp('[Iİı]'), 'i')
          .toLowerCase();
      names.putIfAbsent(key, () => a.shortName);
      here[key] = (here[key] ?? Duration.zero) + a.used;
    }
    here.forEach((key, used) {
      final (sum, n) = out[key] ?? (Duration.zero, 0);
      out[key] = (sum + used, n + 1);
    });
  }
  return {
    for (final MapEntry(:key, value: (sum, n)) in out.entries)
      if (n > 1) names[key]!: (sum, n),
  };
}

/// Eşleşmiş bütün bilgisayarların bugünü tek yerde (5.6.15, ADR-0084).
class AllComputersPage extends ConsumerWidget {
  const AllComputersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final computers = balanceComputers(
      ownAgents(ref.watch(pairedAgentsProvider).value ?? const []),
    );
    final lists = [
      for (final a in computers) ?ref.watch(balanceProvider(a.deviceId)).value,
    ];
    final totals = balanceTotals(lists);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.allBalanceTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Align(
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(
              width: 760,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (totals.isNotEmpty)
                    SettingsGroup(
                      title: l10n.allBalanceTotal,
                      children: [
                        for (final MapEntry(key: name, value: (sum, n))
                            in totals.entries)
                          ValueRow(
                            title: name,
                            subtitle: l10n.allBalanceOn(n),
                            value: balanceTime(l10n, sum),
                          ),
                      ],
                    ),
                  if (totals.isNotEmpty && lists.length < computers.length)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 20),
                      child: Text(l10n.allBalanceMissing),
                    ),
                  for (final a in computers) _Computer(a),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(l10n.allBalanceSeparate),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Computer extends ConsumerWidget {
  const _Computer(this.agent);
  final PairedAgent agent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final id = agent.deviceId;
    final state = ref.watch(balanceProvider(id));
    final session = ref.watch(agentSessionProvider(id));
    final caps = ref.watch(capabilitiesProvider(id));
    final list = state.value;
    final accounts = list == null
        ? const <BalanceAccount>[]
        : balanceSummaryAccounts(list);
    final error = session.error ?? caps.error ?? state.error;
    void open() {
      Navigator.of(context).pop();
      ref
          .read(navProvider.notifier)
          .openDevice(id, section: DeviceSection.balance);
    }

    return SettingsGroup(
      title: agent.displayName,
      children: [
        if (list == null && error != null)
          ActionRow(
            title: l10n.allBalanceNoReach,
            subtitle: describeActionError(l10n, error),
            label: l10n.retry,
            onPressed: () => ref.invalidate(agentSessionProvider(id)),
          )
        else if (list == null)
          SettingRow(
            // Yetenek gelmeden sayaç da boştur: henüz bilinmiyor.
            title: caps.hasValue && !state.isLoading
                ? l10n.balanceUnsupported
                : l10n.allBalanceLoading,
          )
        else ...[
          for (final a in accounts)
            NavRow(
              title: a.shortName,
              subtitle: [
                if (a.current) l10n.balanceCurrent,
                if (a.now case final now?) balanceNowText(l10n, now, a.day),
              ].join(' · '),
              value: balanceTime(l10n, a.used),
              onTap: open,
            ),
          if (accounts.isEmpty)
            NavRow(
              title: l10n.allBalanceNone,
              subtitle: l10n.allBalanceNoneHint,
              onTap: open,
            ),
        ],
      ],
    );
  }
}
