import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/elevation.dart';
import '../../widgets/admin_mode.dart';
import '../../nav/nav_state.dart';
import '../../shell/pairing_host.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/settings_group.dart';
import '../audit/audit_page.dart';
import '../error_text.dart';
import '../panel/panel_common.dart';
import '../this_device/admin_gateway.dart';
import '../this_device/service_error.dart';
import '../this_device/this_device_screen.dart';
import 'automation_settings.dart';
import 'pad_driver_settings.dart';

String _time(DateTime t) {
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(l.day)}.${two(l.month)}.${l.year} ${two(l.hour)}:${two(l.minute)}';
}

/// Ayarlar → Bu PC'ye / telefona erişim: eşleşmiş kumandalar; PC'de yönetici onayı yöntemi ve
/// gelişmiş izinler. [header] uygulamanın kendi satırlarıdır (telefonda uzaktan kontrol
/// anahtarı, izinler ve ekran paylaşımı).
class AccessSettings extends ConsumerWidget {
  const AccessSettings({super.key, this.header});
  final Widget? header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gateway = ref.watch(adminGatewayProvider);
    return AdminModeActivity(
      deviceId: null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?header,
          // Hizmet sonradan durduysa eski değer de durur: önce hataya bakılır.
          if (gateway.hasError)
            const ServiceError()
          else if (gateway.hasValue) ...[
            const _AdminMode(),
            const _Controllers(),
            const AutomationSettings(),
            const _AgentPermissions(),
          ] else
            const Center(child: CircularProgressIndicator()),
          const PadDriverSettings(),
        ],
      ),
    );
  }
}

/// Bu bilgisayarın Yönetici Modu ve boşta kalma süresi.
class _AdminMode extends ConsumerWidget {
  const _AdminMode();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(elevationProvider(null).select((s) => s == null))) {
      return const SizedBox.shrink();
    }
    return SettingsGroup(
      title: RcLocalizations.of(context).adminMode,
      children: [
        const AdminModeRow(deviceId: null),
        NavRow(
          icon: Icons.history,
          title: RcLocalizations.of(context).auditTitle,
          onTap: () => openAuditPage(context, null),
        ),
      ],
    );
  }
}

class _Controllers extends ConsumerWidget {
  const _Controllers();

  Future<void> _revoke(
    BuildContext context,
    WidgetRef ref,
    PairedClient c,
  ) async {
    final l10n = RcLocalizations.of(context);
    final container = ProviderScope.containerOf(context);
    final ok = await confirmDialog(
      context,
      title: l10n.revokeConfirm(c.name),
      confirmLabel: l10n.revokeAccess,
      cancelLabel: l10n.back,
    );
    if (!ok || !context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final gw = await container.read(adminGatewayProvider.future);
      if (!context.mounted) return;
      await withLocalElevation(context, () => gw.revoke(c.clientId));
    } catch (e) {
      messenger?.showSnackBar(
        SnackBar(content: Text(describeActionError(l10n, e))),
      );
    }
    container.invalidate(pairedClientsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final muted = TextStyle(color: RcColors.of(context).muted);
    final clients = ref.watch(pairedClientsProvider);
    return SettingsGroup(
      title: l10n.pairedControllers,
      children: [
        if (clients.value case final list?)
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(l10n.noPairedClients, style: muted),
            )
          else
            for (final c in list)
              SettingRow(
                title: c.name,
                subtitle: l10n.lastSeen(_time(c.lastSeenAt)),
                end: SoftButton(
                  label: l10n.revokeAccess,
                  semanticLabel: l10n.revokeFor(c.name),
                  onPressed: () => _revoke(context, ref, c),
                ),
              )
        else if (clients.error case final e?)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(describeError(l10n, e)),
          )
        else
          const LinearProgressIndicator(),
        ActionRow(
          title: l10n.newController,
          subtitle: l10n.newControllerHint,
          label: l10n.pairAction,
          onPressed: () {
            ref.read(navProvider.notifier).openPage(RcPage.thisDevice);
            // Açık oturum varsa kodu değişmesin; sayfa onu gösterir.
            if (ref.read(pairingOfferProvider) == null) {
              startPairing(context, ref);
            }
          },
        ),
      ],
    );
  }
}

/// Yalnız ayarları destekleyen ajanda (Windows). Değer kaydedildikten sonra değişir.
class _AgentPermissions extends ConsumerStatefulWidget {
  const _AgentPermissions();

  @override
  ConsumerState<_AgentPermissions> createState() => _AgentPermissionsState();
}

class _AgentPermissionsState extends ConsumerState<_AgentPermissions> {
  bool _saving = false;

  Future<void> _save(
    Future<AgentSettings> Function(AdminGateway gw) change,
  ) async {
    if (_saving) return;
    setState(() => _saving = true);
    final settings = ref.read(agentSettingsProvider.notifier);
    await saveSetting(
      context,
      () => withLocalElevation(context, () => settings.save(change)),
    );
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(agentSettingsProvider).value;
    if (s == null) return const SizedBox.shrink();
    final l10n = RcLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          title: l10n.elevationMethodSection,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Text(
                l10n.elevationMethodHint,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: RcColors.of(context).muted),
              ),
            ),
            RadioGroup<ElevationMethod>(
              groupValue: s.elevationMethod,
              onChanged: (m) {
                if (m != null && m != s.elevationMethod) {
                  _save((gw) => gw.setElevationMethod(m));
                }
              },
              child: Column(
                children: [
                  for (final (m, title, hint) in [
                    (
                      ElevationMethod.password,
                      l10n.elevationMethodPassword,
                      l10n.elevationMethodPasswordHint,
                    ),
                    (
                      ElevationMethod.prompt,
                      l10n.elevationMethodPrompt,
                      l10n.elevationMethodPromptHint,
                    ),
                  ])
                    RadioListTile<ElevationMethod>(
                      value: m,
                      enabled: !_saving,
                      controlAffinity: ListTileControlAffinity.trailing,
                      title: Text(title),
                      subtitle: Text(hint),
                    ),
                ],
              ),
            ),
          ],
        ),
        if (s.elevationIdleMinutes case final idle?)
          SettingsGroup(
            children: [
              ChoiceRow<int>(
                title: l10n.elevationIdle,
                subtitle: l10n.elevationIdleHint,
                options: {
                  for (final m in {5, 10, 15, 30, 60, idle})
                    m: l10n.elevationIdleMinutes(m),
                },
                value: idle,
                onChanged: (m) {
                  if (_saving || m == idle) return;
                  _save((gw) => (gw as ElevationGateway).setElevationIdle(m));
                },
              ),
            ],
          ),
        SettingsGroup(
          title: l10n.advancedPermissions,
          children: [
            if (s.allowClipboard case final allow?)
              SwitchRow(
                title: l10n.allowClipboard,
                subtitle: l10n.allowClipboardHint,
                value: allow,
                onChanged: _saving
                    ? null
                    : (v) => _save((gw) => gw.setAllowClipboard(v)),
              ),
            if (s.allowBluetooth case final allow?)
              SwitchRow(
                title: l10n.allowBluetooth,
                subtitle: l10n.allowBluetoothHint,
                value: allow,
                onChanged: _saving
                    ? null
                    : (v) => _save((gw) => gw.setAllowBluetooth(v)),
              ),
            if (s.allowAudio case final allow?)
              SwitchRow(
                title: l10n.allowAudio,
                subtitle: l10n.allowAudioHint,
                value: allow,
                onChanged: _saving
                    ? null
                    : (v) => _save((gw) => gw.setAllowAudio(v)),
              ),
            SwitchRow(
              title: l10n.allowSas,
              subtitle: l10n.allowSasHint,
              value: s.allowSas,
              onChanged: _saving
                  ? null
                  : (v) => _save((gw) => gw.setAllowSas(v)),
            ),
            SwitchRow(
              title: l10n.allowHiddenIndicator,
              subtitle: l10n.allowHiddenIndicatorHint,
              value: s.allowHiddenIndicator,
              onChanged: _saving
                  ? null
                  : (v) => _save((gw) => gw.setAllowHiddenIndicator(v)),
            ),
          ],
        ),
      ],
    );
  }
}
