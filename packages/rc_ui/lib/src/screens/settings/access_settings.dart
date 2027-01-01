import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/balance.dart';
import '../../state/guard_installer.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/admin_mode.dart';
import '../../widgets/settings_group.dart';
import '../balance_page.dart';
import '../network_guard.dart';
import '../this_device/admin_gateway.dart';
import '../this_device/service_error.dart';
import 'admin_group.dart';
import 'automation_settings.dart';
import 'controllers_settings.dart';
import 'lock_page.dart';
import 'pad_driver_settings.dart';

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
            const LocalLockNote(),
            const AdminModeGroup(deviceId: null),
            const _Balance(),
            const _NetworkGuard(),
            const PairedControllers(),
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

/// Güvenlik ağının yöneticisi ve kurulumu; motor yoksa ve uygulamadan kurulamıyorsa boş.
class _NetworkGuard extends ConsumerWidget {
  const _NetworkGuard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final installed = ref.watch(localGuardProvider).value ?? false;
    final setup = ref.watch(guardSetupProvider).value;
    if (!installed && setup == null) return const SizedBox.shrink();
    final l10n = RcLocalizations.of(context);
    return SettingsGroup(
      children: [
        NavRow(
          icon: Icons.shield_outlined,
          title: l10n.sectionNetworkGuard,
          subtitle: localGuardHint(l10n, installed, setup),
          onTap: () async {
            await openLocalNetworkGuard(context);
            if (!context.mounted) return;
            ref.invalidate(localGuardProvider);
            ref.invalidate(guardSetupProvider);
          },
        ),
      ],
    );
  }
}

/// Bu bilgisayardaki süre sayacı ve sınırlar; hizmet desteklemiyorsa ve uygulamadan kurulamıyorsa boş.
class _Balance extends ConsumerWidget {
  const _Balance();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balance = ref.watch(balanceProvider(null)).value;
    if (balance == null && ref.watch(balanceInstallerProvider) == null) {
      return const SizedBox.shrink();
    }
    final l10n = RcLocalizations.of(context);
    return SettingsGroup(
      children: [
        NavRow(
          icon: Icons.hourglass_bottom_outlined,
          title: l10n.sectionBalance,
          subtitle: localBalanceHint(l10n, balance),
          onTap: () => openLocalBalance(context),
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
            if (s.strictMode case final on?)
              SwitchRow(
                title: l10n.strictMode,
                subtitle: l10n.strictModeHint,
                value: on,
                onChanged: _saving
                    ? null
                    : (v) => _save(
                        (gw) => (gw as ElevationGateway).setStrictMode(v),
                      ),
              ),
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
            if (s.allowDirectCall case final allow?)
              SwitchRow(
                title: l10n.allowDirectCall,
                subtitle: l10n.allowDirectCallHint,
                value: allow,
                onChanged: _saving
                    ? null
                    : (v) => _save((gw) => gw.setAllowDirectCall(v)),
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
