import 'dart:async';

import 'package:digital_balance_ui/digital_balance_ui.dart' as ui;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../help/help_here.dart';
import '../nav/device_sections.dart';
import '../nav/nav_state.dart';
import '../state/balance.dart';
import '../state/panel_providers.dart';
import '../state/pc_alerts.dart';
import '../state/providers.dart';
import '../theme/rc_colors.dart';
import '../widgets/admin_mode.dart';
import '../widgets/device_chips.dart';
import '../widgets/managed_device_bar.dart';
import '../widgets/page_frame.dart';
import '../widgets/rc_box.dart';
import '../widgets/settings_group.dart';
import '../widgets/status_dot.dart';
import 'settings/pc_alert_settings.dart';

/// Bu bilgisayarın dijital denge sayfasını açar (Ayarlar → Bu PC'ye erişim).
Future<void> openLocalBalance(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const LocalBalancePage()));

class LocalBalancePage extends StatelessWidget {
  const LocalBalancePage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: HelpTitle(
        RcLocalizations.of(context).sectionBalance,
        topic: 'add-person',
      ),
    ),
    body: const AdminModeActivity(
      deviceId: null,
      child: BalanceView(deviceId: null),
    ),
  );
}

/// Dijital denge (ADR-0099). Ekranlar `digital_balance_ui`'dedir; burada yalnız bağlantı, onay,
/// bildirim ve cihaz seçimi vardır. Kendi kayar; sınırlı yükseklik ister. [deviceId] null: bu
/// bilgisayar.
class BalanceView extends ConsumerWidget {
  const BalanceView({super.key, required this.deviceId});
  final String? deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (deviceId case final id? when ref.watch(phoneTimeProvider(id))) {
      return ui.PhoneLimitView(
        key: ValueKey(id),
        host: RcBalanceHost(id),
        top: BalanceDevices(deviceId: id),
        padding: EdgeInsets.symmetric(horizontal: pagePadding(context)),
      );
    }
    return _computer(context, ref);
  }

  Widget _computer(BuildContext context, WidgetRef ref) => ui.BalanceView(
    host: RcBalanceHost(deviceId),
    installer: deviceId == null ? ref.watch(balanceInstallerProvider) : null,
    padding: EdgeInsets.symmetric(horizontal: pagePadding(context)),
    bar: (_, person) => ManagedDeviceBar(deviceId: deviceId, person: person),
    top: BalanceDevices(deviceId: deviceId),
    absent: deviceId == null ? null : _absent,
  );

  static Widget _absent(BuildContext context, ui.BalanceEngine engine) {
    final l10n = RcLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: RcBox(
        icon: Icons.hourglass_bottom_outlined,
        title: l10n.balanceAbsent,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            [
              if (engine.limits) l10n.balanceAbsentLimits,
              l10n.balanceAbsentHow,
            ].join('\n\n'),
          ),
        ),
      ),
    );
  }
}

/// Denge'nin üstündeki cihazlar: dokununca o bilgisayarın kişileri ya da telefonun süresi gelir. Kapalı olan ya da
/// eklentisi kurulu olmayan da seçilir, sayfası nedenini yazar. [deviceId] null: bu bilgisayar.
class BalanceDevices extends ConsumerWidget {
  const BalanceDevices({super.key, required this.deviceId});
  final String? deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final own = ownAgents(ref.watch(pairedAgentsProvider).value ?? const []);
    final here =
        deviceId == null || ref.watch(balanceInstallerProvider) != null;
    final p = pagePadding(context);
    final presence = deviceId == null
        ? null
        : ref.watch(presenceProvider(deviceId!));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DeviceChips(
          agents: own,
          selected: deviceId,
          onHere: here ? () => _open(context, ref, null) : null,
          onPick: (id) => _open(context, ref, id),
          allLabel: l10n.allBalanceTitle,
          onAll: balanceComputers(own).length > 1
              ? () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AllComputersPage(),
                  ),
                )
              : null,
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(p + 4, 0, p + 4, 12),
          child: presence == null
              ? Text(
                  l10n.managedHere,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: RcColors.of(context).muted),
                )
              : StatusDot(
                  presence,
                  detail:
                      presence == Presence.connected ||
                          presence == Presence.bluetoothConnected
                      ? l10n.managedNow
                      : null,
                ),
        ),
      ],
    );
  }

  void _open(BuildContext context, WidgetRef ref, String? id) {
    if (id == deviceId) return;
    final navigator = Navigator.of(context);
    final nav = ref.read(navProvider.notifier);
    if (id == null) {
      unawaited(openLocalBalance(context));
      return;
    }
    navigator.popUntil((r) => r.isFirst); // bu bilgisayarın sayfası üsttedir
    nav.openDevice(id, section: DeviceSection.balance);
  }
}

/// Cihazlar sayfasındaki satır: bilgisayarda kendi sayfasını (kurma da orada), telefonda eşli tek
/// bilgisayarın bölümünü açar. Birden çok bilgisayarın satırı [AllComputersPage]'dir.
class BalanceDevicesRow extends ConsumerWidget {
  const BalanceDevicesRow({super.key});

  /// Satırın açacağı bir yer var.
  static bool shows(WidgetRef ref, List<PairedAgent> paired) =>
      ref.watch(balanceInstallerProvider) != null ||
      balanceComputers(ownAgents(paired)).length == 1;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final local = ref.watch(balanceInstallerProvider) != null;
    return NavRow(
      icon: Icons.hourglass_bottom_outlined,
      title: l10n.sectionBalance,
      subtitle: local
          ? localBalanceHint(l10n, ref.watch(balanceProvider(null)).value)
          : l10n.overviewBalance,
      onTap: () {
        if (local) {
          openLocalBalance(context);
          return;
        }
        final own = balanceComputers(
          ownAgents(ref.read(pairedAgentsProvider).value ?? const []),
        );
        if (own.isEmpty) return;
        ref
            .read(navProvider.notifier)
            .openDevice(own.first.deviceId, section: DeviceSection.balance);
      },
    );
  }
}

/// Bu bilgisayarın kendi sayfası (kurma da orada).
class LocalBalanceRow extends ConsumerWidget {
  const LocalBalanceRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    return NavRow(
      icon: Icons.computer,
      title: l10n.thisDeviceTitle,
      subtitle: localBalanceHint(l10n, ref.watch(balanceProvider(null)).value),
      onTap: () => openLocalBalance(context),
    );
  }
}

/// Bütün bilgisayarların bugünü ([AllComputersPage]).
class AllComputersRow extends StatelessWidget {
  const AllComputersRow({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return NavRow(
      icon: Icons.child_care,
      title: l10n.allBalanceTitle,
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const AllComputersPage())),
    );
  }
}

/// Bu bilgisayarın satırındaki kısa durum; [list] null: henüz okunmadı ya da okunamadı.
String localBalanceHint(RcLocalizations l10n, ui.BalanceList? list) =>
    switch (list?.engine?.state) {
      null => l10n.overviewBalance,
      'absent' => l10n.balanceAbsent,
      _ => l10n.balanceNotRunning,
    };

/// Bu bilgisayarda ekrandaki kişinin sayfası.
class ChildPage extends StatelessWidget {
  const ChildPage({super.key});

  @override
  Widget build(BuildContext context) =>
      const ui.ChildPage(host: RcBalanceHost(null));
}

/// Eşleşmiş bilgisayarlar; türü bilinmeyen eski kayıt da bilgisayar olabilir.
List<PairedAgent> balanceComputers(List<PairedAgent> agents) => [
  for (final a in agents)
    if (a.platform != 'android') a,
];

/// Eşleşmiş bütün bilgisayarların bugünü tek yerde (ADR-0084).
class AllComputersPage extends StatelessWidget {
  const AllComputersPage({super.key});

  @override
  Widget build(BuildContext context) =>
      const ui.AllComputersPage(computers: _computers);

  static List<ui.BalanceComputer> _computers(
    BuildContext context,
    WidgetRef ref,
  ) => [
    for (final a in balanceComputers(
      ownAgents(ref.watch(pairedAgentsProvider).value ?? const []),
    ))
      _computer(context, ref, a),
  ];

  static ui.BalanceComputer _computer(
    BuildContext context,
    WidgetRef ref,
    PairedAgent a,
  ) {
    final id = a.deviceId;
    final session = ref.watch(agentSessionProvider(id));
    final caps = ref.watch(capabilitiesProvider(id));
    return ui.BalanceComputer(
      host: RcBalanceHost(id),
      name: a.displayName,
      error: session.error ?? caps.error,
      known: caps.hasValue,
      retry: () => ref.invalidate(agentSessionProvider(id)),
      open: () {
        Navigator.of(context).pop();
        ref
            .read(navProvider.notifier)
            .openDevice(id, section: DeviceSection.balance);
      },
    );
  }
}

/// Telefonda ek süre isteklerinin bildirimi kapalıysa açmayı önerir.
class BalanceAskOffer extends ConsumerWidget {
  const BalanceAskOffer(this.deviceId, this.text, {super.key});
  final String deviceId;
  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(pcAlertStateProvider(deviceId)).value;
    final agent = ref.watch(pairedAgentProvider(deviceId));
    if (state == null ||
        agent == null ||
        state.kinds.contains(PcAlertKind.ask) ||
        ref.watch(capabilitiesProvider(deviceId)).value?.of(Cap.balanceExtra) !=
            CapabilityState.available) {
      return const SizedBox.shrink();
    }
    return Row(
      children: [
        Expanded(child: Text(text)),
        TextButton(
          onPressed: () =>
              setPcAlert(context, ref, agent, PcAlertKind.ask, true),
          child: Text(RcLocalizations.of(context).messagesNotifyOn),
        ),
      ],
    );
  }
}
