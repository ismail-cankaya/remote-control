import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'agent_channel_gateway.dart';
import 'notification_settings.dart';
import 'permissions_screen.dart';
import 'screen_share_settings.dart';

/// Telefondaki ajanın durumu; değişince kendini ve eşleşmiş kumandaları yeniler.
/// Kanal yoksa (ör. Android dışı test ortamı) değer gelmez; satırlar pasif kalır.
final agentStatusProvider = FutureProvider.autoDispose<AgentStatus>((ref) {
  final a = ref.watch(agentControlProvider);
  final sub = a.statusChanged.listen((_) {
    ref.invalidateSelf();
    ref.invalidate(pairedClientsProvider);
  });
  ref.onDispose(sub.cancel);
  return a.status();
}, retry: (_, _) => null);

/// Ajanın izinleri (ad → verildi mi); izin ekranından dönünce yenilenir.
final agentPermissionsProvider = FutureProvider.autoDispose<Map<String, bool>>((
  ref,
) {
  final a = ref.watch(agentControlProvider);
  final sub = a.permissionsChanged.listen((_) => ref.invalidateSelf());
  ref.onDispose(sub.cancel);
  return a.permissions();
}, retry: (_, _) => null);

/// Rehberin "Kodu göster" adımı için (ADR-0118).
final mobileRemoteControl = remoteControlSwitchProvider.overrideWith(
  (ref) => _RemoteControl(ref.watch(agentControlProvider)),
);

class _RemoteControl implements RemoteControlSwitch {
  const _RemoteControl(this._agent);
  final AgentControl _agent;

  @override
  Future<bool> isOn() async => (await _agent.status()).running;

  /// Hizmet çalışana kadar bekler; kod hemen ardından istenir.
  @override
  Future<void> turnOn() async {
    await _agent.setEnabled(true);
    for (var i = 0; i < 25 && !await isOn(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }
}

/// "Pano paylaşımı" anahtarı (ADR-0038).
final clipboardAllowedProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(agentControlProvider).clipboardAllowed(),
  retry: (_, _) => null,
);

/// "Telefonumu bul" anahtarı (ADR-0054).
final findAllowedProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(agentControlProvider).findAllowed(),
  retry: (_, _) => null,
);

String _statusText(RcLocalizations l10n, AgentStatus s) =>
    s.running ? l10n.agentRunning(s.connections) : l10n.agentStopped;

/// "Bu cihaz" sayfasındaki durum satırı: uzaktan kontrol açık mı, kaç kumanda bağlı.
class AgentStatusRow extends ConsumerWidget {
  const AgentStatusRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final s = ref.watch(agentStatusProvider).value;
    return SettingRow(
      leading: IconTileBox(
        s?.running ?? false ? Icons.check : Icons.power_settings_new,
        active: s?.running ?? false,
      ),
      title: l10n.remoteControlSection,
      subtitle: s == null ? null : _statusText(l10n, s),
    );
  }
}

/// Ayarlar → Bu telefona erişim'in telefona özgü satırları: uzaktan kontrol, pano ve
/// bildirim anahtarları, izinler ve ekran paylaşımı.
class AgentAccessRows extends ConsumerWidget {
  const AgentAccessRows({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final s = ref.watch(agentStatusProvider).value;
    final perms = ref.watch(agentPermissionsProvider).value;
    final clipboard = ref.watch(clipboardAllowedProvider).value;
    final find = ref.watch(findAllowedProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          title: l10n.remoteControlSection,
          children: [
            SwitchRow(
              title: l10n.agentSwitchTitle,
              subtitle: s == null ? null : _statusText(l10n, s),
              value: s?.running ?? false,
              onChanged: s == null
                  ? null
                  : (v) async {
                      final container = ProviderScope.containerOf(context);
                      await saveSetting(
                        context,
                        () =>
                            container.read(agentControlProvider).setEnabled(v),
                      );
                      container.invalidate(agentStatusProvider);
                    },
            ),
            SwitchRow(
              title: l10n.allowClipboard,
              subtitle: l10n.allowClipboardPhoneHint,
              value: clipboard ?? false,
              onChanged: clipboard == null
                  ? null
                  : (v) async {
                      final container = ProviderScope.containerOf(context);
                      await saveSetting(
                        context,
                        () => container
                            .read(agentControlProvider)
                            .setClipboardAllowed(v),
                      );
                      container.invalidate(clipboardAllowedProvider);
                    },
            ),
            SwitchRow(
              title: l10n.findPhone,
              subtitle: l10n.findPhoneAllowHint,
              value: find ?? false,
              onChanged: find == null
                  ? null
                  : (v) async {
                      final container = ProviderScope.containerOf(context);
                      await saveSetting(
                        context,
                        () => container
                            .read(agentControlProvider)
                            .setFindAllowed(v),
                      );
                      container.invalidate(findAllowedProvider);
                    },
            ),
            NavRow(
              title: l10n.permissionsTitle,
              subtitle: perms == null
                  ? null
                  : l10n.permissionsEntrySubtitle(
                      perms.values.where((g) => g).length,
                      perms.length,
                    ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const PermissionsScreen(),
                ),
              ),
            ),
          ],
        ),
        const NotificationShareRows(),
        ScreenShareSettingsGroup(
          accessibility: perms?['accessibility'] ?? false,
        ),
      ],
    );
  }
}
