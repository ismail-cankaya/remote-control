import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'agent_channel_gateway.dart';

/// "Bildirim paylaşımı" anahtarı ve Android erişimi (ADR-0039); izin ekranından dönünce
/// yenilenir.
final notificationSettingsProvider =
    FutureProvider.autoDispose<NotificationShareSettings>((ref) {
      final a = ref.watch(agentControlProvider);
      final sub = a.permissionsChanged.listen((_) => ref.invalidateSelf());
      ref.onDispose(sub.cancel);
      return a.notificationSettings();
    }, retry: (_, _) => null);

/// Uygulama listesi, ada göre sıralı.
final notificationAppsProvider =
    FutureProvider.autoDispose<List<NotificationApp>>((ref) async {
      final apps = await ref.watch(agentControlProvider).notificationApps();
      return [...apps]..sort((a, b) => compareTurkish(a.label, b.label));
    }, retry: (_, _) => null);

/// Erişim ayarlarındaki bildirim satırları: bildirim ve gelen arama anahtarları; açıksa eksik Android izni ve uygulama
/// başına seçim.
class NotificationShareRows extends ConsumerWidget {
  const NotificationShareRows({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final s = ref.watch(notificationSettingsProvider).value;
    final on = s?.enabled ?? false;
    return SettingsGroup(
      title: l10n.notificationSettings,
      children: [
        SwitchRow(
          title: l10n.allowNotifications,
          subtitle: l10n.allowNotificationsHint,
          value: on,
          onChanged: s == null
              ? null
              : (v) async {
                  final container = ProviderScope.containerOf(context);
                  await saveSetting(
                    context,
                    () => container
                        .read(agentControlProvider)
                        .setNotificationSharing(v),
                  );
                  container.invalidate(notificationSettingsProvider);
                },
        ),
        SwitchRow(
          title: l10n.callShare,
          subtitle: l10n.callShareHint,
          value: s?.calls ?? false,
          onChanged: s == null
              ? null
              : (v) async {
                  final container = ProviderScope.containerOf(context);
                  await saveSetting(
                    context,
                    () =>
                        container.read(agentControlProvider).setCallSharing(v),
                  );
                  container.invalidate(notificationSettingsProvider);
                },
        ),
        if (s != null && s.calls)
          SwitchRow(
            title: l10n.callActionsAllow,
            subtitle: l10n.callActionsAllowHint,
            value: s.callActions,
            onChanged: (v) async {
              final container = ProviderScope.containerOf(context);
              await saveSetting(
                context,
                () => container.read(agentControlProvider).setCallActions(v),
              );
              container.invalidate(notificationSettingsProvider);
            },
          ),
        if (s != null && (on || s.calls) && !s.access)
          SettingRow(
            leading: const IconTileBox(Icons.warning_amber, active: false),
            title: l10n.notificationAccessNeeded,
            subtitle: l10n.notificationAccessNeededHint,
            end: SoftButton(
              label: l10n.permissionGrant,
              semanticLabel:
                  '${l10n.notificationAccessNeeded}: ${l10n.permissionGrant}',
              onPressed: () => ref
                  .read(agentControlProvider)
                  .openPermission('notificationAccess'),
            ),
          ),
        if (on)
          SwitchRow(
            title: l10n.allowReply,
            subtitle: l10n.allowReplyHint,
            value: s!.actions,
            onChanged: (v) async {
              final container = ProviderScope.containerOf(context);
              await saveSetting(
                context,
                () => container
                    .read(agentControlProvider)
                    .setNotificationActions(v),
              );
              container.invalidate(notificationSettingsProvider);
            },
          ),
        if (on)
          NavRow(
            title: l10n.notificationAppsTitle,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const NotificationAppsScreen(),
              ),
            ),
          ),
      ],
    );
  }
}

/// Uygulama başına anahtar: kapatılan uygulamanın bildirimi hiçbir kumandaya gitmez.
class NotificationAppsScreen extends ConsumerStatefulWidget {
  const NotificationAppsScreen({super.key});
  @override
  ConsumerState<NotificationAppsScreen> createState() =>
      _NotificationAppsScreenState();
}

class _NotificationAppsScreenState
    extends ConsumerState<NotificationAppsScreen> {
  var _query = '';

  Future<void> _set(NotificationApp app, bool muted) async {
    final container = ProviderScope.containerOf(context);
    await saveSetting(
      context,
      () => container
          .read(agentControlProvider)
          .setNotificationMuted(app.package, muted),
    );
    container.invalidate(notificationAppsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    final apps = ref.watch(notificationAppsProvider);
    final q = foldForSearch(_query.trim());
    final shown = [
      for (final a in apps.value ?? const <NotificationApp>[])
        if (foldForSearch(a.label).contains(q)) a,
    ];
    return Scaffold(
      body: PageFrame(
        title: l10n.notificationAppsTitle,
        leading: SquareButton(
          icon: Icons.arrow_back,
          tooltip: l10n.goBack,
          onPressed: () => Navigator.of(context).pop(),
        ),
        child: switch (apps) {
          AsyncValue(hasValue: true) => Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(p, 0, p, 12),
                child: TextField(
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: l10n.searchApps,
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: EdgeInsets.fromLTRB(p, 0, p, 24),
                  itemCount: shown.length,
                  itemBuilder: (_, i) => SwitchRow(
                    key: ValueKey(shown[i].package),
                    title: shown[i].label,
                    value: !shown[i].muted,
                    onChanged: (v) => _set(shown[i], !v),
                  ),
                ),
              ),
            ],
          ),
          AsyncError(:final error) => Center(
            child: Text(describeActionError(l10n, error)),
          ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}
